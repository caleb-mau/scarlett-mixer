"use strict";
const $ = (id) => document.getElementById(id);
const COLORS = ["#ff6d75","#65c8e3","#f4b56d","#88d5ae","#a4a2f6","#e6a7cf"];
const OUTPUTS = [
  {id:"system",name:"System default",detail:"Operating system output"},
  {id:"scarlett",name:"Physical Scarlett",detail:"Native hardware outputs"},
  {id:"bus",name:"Virtual audio bus",detail:"Installed virtual endpoint"}
];
const VIEWS = {
  workspace:"hero",mixer:"mixer-section",routing:"routing-section",
  devices:"devices-section",scenes:"scenes-section",effects:"effects-section",
  network:"network-section"
};
let model=null,connected=false,loading=false;
let channelSignature="";
let matrixSignature="";
let lastSceneSignature="";
let lastPadSignature="";
let pendingErrorTimeout;

function create(type,className,text) {
  const node=document.createElement(type);
  if (className) node.className=className;
  if (text!==undefined)node.textContent=String(text);
  return node;
}
function applyClass(element,on,name="online") {element?.classList.toggle(name,Boolean(on));}
function showError(error) {
  const el=$("error-message");
  el.textContent=error instanceof Error?error.message:String(error);
  el.hidden=false;
  clearTimeout(pendingErrorTimeout);
  pendingErrorTimeout=setTimeout(()=>{el.hidden=true;},6000);
}
async function control(payload) {
  try {
    await window.mixspan.command(payload);
    await refresh();
  } catch(error) {
    showError(error);
  }
}
function buildFaders(groups,mode="legacy") {
  const parent=$("mixer-channels");
  parent.replaceChildren();
  if(groups.length===0){
    parent.appendChild(create("p","empty","Connect an audio backend to populate your mixer channels."));
    return;
  }
  groups.forEach((group,index)=>{
    const strip=create("div","fader");
    strip.dataset.group=group;
    strip.style.setProperty("--channel",COLORS[index%COLORS.length]);
    const head=create("div","fader-head");
    head.append(create("span","fader-dot"),create("span","fader-name",group.toUpperCase()));
    const percent=create("div","fader-percent","0%");
    const controls=create("div","fader-controls");
    const track=create("div","fader-track");
    const slider=create("input","fader-input");
    slider.type="range";slider.min="0";slider.max="100";slider.step="1";
    slider.value="100";slider.setAttribute("aria-label",group+" volume");
    slider.addEventListener("input",()=>{percent.textContent=slider.value+"%";});
    slider.addEventListener("change",()=> mode==="native" ?
      controlNative({type:"sourceGain",source:group,value:Number(slider.value)/100}) :
      control({type:"volume",group,value:Number(slider.value)/100}));
    track.appendChild(slider);
    const meter=create("div","fader-meter");meter.appendChild(create("span"));
    controls.append(track,meter);
    const route=create("div","fader-route","CURRENT ROUTE");
    const mute=create("button","fader-mute","MUTE");
    mute.type="button";
    mute.setAttribute("aria-label","Mute "+group);
    mute.addEventListener("click",()=>mode==="native" ?
      controlNative({type:"sourceMute",source:group,value:
        nativeState?.graph?.sources.find((x)=>x.name===group)?.muted?0:1}) :
      control({type:"mute",group,muted:!model?.muted.includes(group)}));
    strip.append(head,percent,controls,route,mute);
    parent.appendChild(strip);
  });
  $("fader-count-label").textContent=groups.length+" CHANNEL"+(groups.length===1?"":"S");
}
function updateFaders(data,mode="legacy") {
  const sig=JSON.stringify([mode,data.groups]);
  if(sig!==channelSignature){channelSignature=sig;buildFaders(data.groups,mode);}
  for(const strip of $("mixer-channels").querySelectorAll(".fader")){
    const group=strip.dataset.group;
    const level=Math.max(0,Math.min(1,Number(data.levels[group]??1)));
    const slider=strip.querySelector(".fader-input");
    if(document.activeElement!==slider){
      slider.value=String(Math.round(level*100));
      strip.querySelector(".fader-percent").textContent=Math.round(level*100)+"%";
    }
    // This legacy backend does not expose true RMS/peak levels.
    // Leave the meters unlit rather than simulating sound.
    const muted=data.muted.includes(group);
    strip.querySelector(".fader-mute").textContent=muted?"UNMUTE":"MUTE";
    strip.querySelector(".fader-mute").classList.toggle("is-muted",muted);
    strip.querySelector(".fader-route").textContent=mode==="native" ?
      (group==="Mic"?"MONITOR · OPT-IN":"GRAPH ONLY · NO PCM") :
      ({system:"MAC OUTPUT",scarlett:"SCARLETT HARDWARE",bus:"VIRTUAL AUDIO"}[data.routes[group]]||"LOGICAL CHANNEL");
  }
}
function buildMatrix(data) {
  const groups=Object.keys(data.routes).filter((name)=>data.groups.includes(name));
  const sig=JSON.stringify(groups)+"|"+String(data.scarlettConnected);
  if(sig!==matrixSignature){
    matrixSignature=sig;
    const head=$("routing-table").querySelector("thead tr");
    const tbody=$("routing-table").querySelector("tbody");
    head.replaceChildren(create("th",null,"DESTINATION / SOURCE"));
    tbody.replaceChildren();
    for(const group of groups) head.appendChild(create("th",null,group.toUpperCase()));
    for(const output of OUTPUTS) {
      const row=create("tr");
      row.dataset.destination=output.id;
      const label=create("td");
      label.append(create("span",null,output.name),create("small",null,output.detail));
      row.appendChild(label);
      for(const group of groups){
        const td=create("td"),button=create("button","matrix-radio");
        button.dataset.group=group;
        button.dataset.destination=output.id;
        button.type="button";button.appendChild(create("span"));
        button.setAttribute("aria-label","Route "+group+" to "+output.name);
        button.addEventListener("click",()=>control({type:"route",group,destination:output.id}));
        td.appendChild(button);row.appendChild(td);
      }
      tbody.appendChild(row);
    }
  }
  for(const button of $("routing-table").querySelectorAll("button[data-group]")){
    const {group,destination}=button.dataset;
    const selected=data.routes[group]===destination;
    applyClass(button,selected,"selected");
    button.setAttribute("aria-pressed",String(selected));
    button.disabled=destination==="scarlett"&&!data.scarlettConnected;
    button.title=button.disabled?"No Scarlett hardware detected":
      "Route "+group+" to "+destination;
  }
}
function buildScenes(data){
  const sig=JSON.stringify(data.scenes);
  if(sig===lastSceneSignature)return;
  lastSceneSignature=sig;
  const node=$("scene-list");
  node.replaceChildren();
  if(data.scenes.length===0){
    node.appendChild(create("p","empty compact-empty","No scenes saved in your backend."));
    return;
  }
  data.scenes.slice(0,7).forEach((scene)=>{
    const btn=create("button","scene-button");
    btn.type="button";
    btn.append(create("span","scene-symbol","▧"),create("span",null,scene.name),
      create("span","scene-play","RECALL ↗"));
    btn.addEventListener("click",()=>control({type:"scene",name:scene.name}));
    node.appendChild(btn);
  });
}
function buildPads(data) {
  const sig=JSON.stringify(data.pads);
  if(sig===lastPadSignature)return;
  lastPadSignature=sig;
  const node=$("pad-list");node.replaceChildren();
  if(data.pads.length===0){
    node.appendChild(create("p","empty compact-empty","No sound pads configured."));
    return;
  }
  data.pads.slice(0,8).forEach((pad)=>{
    const button=create("button","pad-button");
    button.type="button";
    button.append(create("span","pad-symbol","◉"),
      create("span",null,pad.name||("Pad "+(pad.index+1))));
    button.addEventListener("click",()=>control({type:"pad",index:pad.index}));
    node.appendChild(button);
  });
}
function render(online,state,error) {
  connected=online;model=online?state:null;
  const connection=$("connection");
  applyClass(connection,online);
  applyClass(connection.querySelector(".led"),online);
  connection.querySelector("span:last-child").textContent=online?"AUDIO BACKEND CONNECTED":"BACKEND OFFLINE";
  $("offline-message").hidden=online;
  if(!online) {
    $("source-count").textContent="0";
    $("hardware-state").textContent="OFFLINE";
    $("sidebar-device").textContent="No device data";
    $("sidebar-device-status").textContent=error||"Audio backend unavailable";
    $("physical-text").textContent="Not connected";
    $("physical-device-name").textContent="USB / Core Audio";
    $("scarlett-adapter-status").textContent="OFFLINE";
    applyClass($("sidebar-led"),false);
    applyClass($("physical-led"),false);
    updateFaders({groups:[],levels:{},muted:[],routes:{}});
    buildMatrix({groups:[],routes:{},scarlettConnected:false});
    buildScenes({scenes:[]});buildPads({pads:[]});
    return;
  }
  $("source-count").textContent=String(state.groups.length);
  $("hardware-state").textContent=state.scarlettConnected?"CONNECTED":"NO SCARLETT";
  $("sidebar-device").textContent=state.scarlettConnected?"Scarlett interface":"System audio backend";
  $("sidebar-device-status").textContent=state.scarlettConnected?"Hardware present":"Scarlett not detected";
  applyClass($("sidebar-led"),state.scarlettConnected);
  applyClass($("physical-led"),state.scarlettConnected);
  $("physical-text").textContent=state.scarlettConnected?"Scarlett USB detected":"No Scarlett USB device";
  $("physical-device-name").textContent=state.scarlettConnected?"Scarlett USB interface":"USB / Core Audio";
  $("scarlett-adapter-status").textContent=state.scarlettConnected?"USB DEVICE DETECTED":"NO DEVICE ATTACHED";
  applyClass($("scarlett-adapter-status"),state.scarlettConnected,"verified");
  updateFaders(state);buildMatrix(state);buildScenes(state);buildPads(state);
}
let nativeGraphSignature="";
let nativeDeviceSignature="";
let nativeState=null;

function drawNativeMatrix(graph) {
  const table=$("native-routing-table");
  const sources=graph.sources.map((s)=>s.name);
  const buses=graph.buses.map((b)=>b.name);
  const signature=JSON.stringify([sources,buses]);
  if(signature!==nativeGraphSignature){
    nativeGraphSignature=signature;
    const head=table.querySelector("thead tr");
    const body=table.querySelector("tbody");
    head.replaceChildren(create("th",null,"DESTINATION / SOURCE"));
    body.replaceChildren();
    for(const source of sources)head.appendChild(create("th",null,source.toUpperCase()));
    for(const bus of buses){
      const row=create("tr");
      const label=create("td");
      label.append(create("span",null,bus),
        create("small",null,"Independent software mix bus"));
      row.appendChild(label);
      for(const source of sources){
        const td=create("td");
        const button=create("button","matrix-radio native-cell-btn");
        button.type="button";
        button.dataset.bus=bus;
        button.dataset.source=source;
        button.appendChild(create("span"));
        button.setAttribute("aria-label","Software send "+source+" to "+bus);
        button.addEventListener("click",()=>{
          const state=nativeState;
          if(!state)return;
          const srcIndex=state.graph.sources.findIndex((item)=>item.name===source);
          const busIndex=state.graph.buses.findIndex((item)=>item.name===bus);
          if(srcIndex<0||busIndex<0)return;
          const level=state.graph.sends[srcIndex][busIndex];
          const safeGain=source==="Mic"&&bus==="Monitor"?0.15:1;
          controlNative({type:"send",source,bus,value:level>0?0:safeGain});
        });
        td.appendChild(button);row.appendChild(td);
      }
      body.appendChild(row);
    }
  }
  for(const button of table.querySelectorAll("button[data-source]")){
    const srcIndex=graph.sources.findIndex((x)=>x.name===button.dataset.source);
    const busIndex=graph.buses.findIndex((x)=>x.name===button.dataset.bus);
    const gain=graph.sends[srcIndex]?.[busIndex]||0;
    const enabled=gain>0;
    applyClass(button,enabled,"selected");
    button.setAttribute("aria-pressed",String(enabled));
    button.title=button.dataset.source+" → "+button.dataset.bus+" ("+
      Math.round(gain*100)+"% software send, not yet rendering PCM)";
    button.disabled=button.dataset.source==="Chat"&&button.dataset.bus==="ChatMic";
  }
}

function drawDevices(devices) {
  const signature=JSON.stringify(devices);
  if(signature===nativeDeviceSignature)return;
  nativeDeviceSignature=signature;
  const list=$("native-device-list");
  list.replaceChildren();
  $("native-count").textContent=devices.length+" ENDPOINT"+(devices.length===1?"":"S");
  if(devices.length===0){
    list.appendChild(create("p","empty compact-empty","No host audio endpoints detected."));
    return;
  }
  const sorted=[...devices].sort((a,b)=>{
    const score=(d)=>(d.defaultInput||d.defaultOutput?3:0)+
      (/scarlett|focusrite/i.test(d.name)?2:0);
    return score(b)-score(a)||a.name.localeCompare(b.name);
  });
  for(const device of sorted){
    const card=create("div","native-device");
    const head=create("div","native-device-header");
    head.appendChild(create("div","native-device-icon",device.backend==="coreaudio"?"CA":
      device.backend==="wasapi"?"WA":"AL"));
    head.appendChild(create("div","native-device-title",device.name));
    if(device.defaultInput||device.defaultOutput){
      head.appendChild(create("span","native-device-default","DEFAULT"));
    }
    const meta=create("div","native-device-meta");
    meta.append(create("span",null,"IN "+(device.inputChannels||"?")+
      " · OUT "+(device.outputChannels||"?")));
    meta.append(create("span",null,device.sampleRate?
      Math.round(device.sampleRate)+" Hz":"Rate unknown"));
    card.append(head,meta);
    list.appendChild(card);
  }
}

let monitorStreamsSignature="";

function refreshMonitorChannelOptions() {
  const select=$("monitor-capture");
  const channel=$("monitor-input-channel");
  const chosen=nativeState?.streams?.capture?.find(
    (x)=>String(x.index)===select.value);
  const local=nativeState?.devices?.find((x)=>
    x.name===chosen?.name&&x.inputChannels>0);
  const count=Math.min(32,Math.max(1,chosen?.channels||local?.inputChannels||2));
  const preferred=/^Scarlett Solo 4th Gen$/i.test(chosen?.name||"")?1:0;
  const previous=Number(channel.value);
  channel.replaceChildren();
  for(let i=0;i<count;i++){
    const option=create("option",null,"Channel "+(i+1));
    option.value=String(i);
    channel.appendChild(option);
  }
  channel.value=String(Number.isInteger(previous)&&previous>=0&&previous<count?
    previous:Math.min(preferred,count-1));
}

function renderMonitor(response) {
  const streams=response?.streams||{capture:[],playback:[]};
  const graph=response?.graph;
  const active=Boolean(graph?.monitoring?.active);
  const source=$("monitor-capture");
  const output=$("monitor-playback");
  const channel=$("monitor-input-channel");
  const toggle=$("monitor-toggle");
  const signature=JSON.stringify([streams.capture,streams.playback]);
  if(signature!==monitorStreamsSignature){
    monitorStreamsSignature=signature;
    const oldCapture=source.value,oldOutput=output.value;
    source.replaceChildren();output.replaceChildren();
    const addOption=(select,entry)=>{
      const option=create("option",null,entry.name+
        (entry.default?" (system default)":""));
      option.value=String(entry.index);
      select.appendChild(option);
    };
    for(const entry of streams.capture)addOption(source,entry);
    for(const entry of streams.playback)addOption(output,entry);
    const best=(items,prior)=>
      items.some((x)=>String(x.index)===prior)?prior:
      String((items.find((x)=>/^Scarlett Solo 4th Gen$/i.test(x.name))||
        items.find((x)=>x.default)||items[0])?.index??"");
    source.value=best(streams.capture,oldCapture);
    output.value=best(streams.playback,oldOutput);
    refreshMonitorChannelOptions();
  }
  const available=Boolean(response?.online&&streams.capture?.length&&
    streams.playback?.length&&!streams.error);
  source.disabled=!available||active;
  output.disabled=!available||active;
  channel.disabled=!available||active;
  toggle.disabled=!available;
  toggle.textContent=active?"STOP MONITOR":"START MONITOR";
  applyClass(toggle,active,"monitor-running");
  $("monitor-status").textContent=active?"LIVE HARDWARE MONITOR":"OFF BY DEFAULT";
  applyClass($("monitor-status"),active,"monitor-live-status");
  $("monitor-advice-text").textContent=active?
    "Real microphone capture is active. A software input is being processed to your selected physical output. Stop monitoring to prevent feedback.":
    "Software monitoring is off. Use headphones. You must confirm before capturing a microphone and routing it to a physical output.";
  if(streams.error&&!active){
    $("monitor-advice-text").textContent="Native device discovery: "+streams.error;
  }
}

function renderNative(response) {
  const ok=Boolean(response?.online);
  applyClass($("native-led"),ok);
  $("native-health-label").textContent=ok ?
    "Native host connected: real OS devices discovered" :
    "Native audio host offline: "+(response?.error||"not available");
  $("native-engine-status").textContent=ok ?
    (response.graph?.monitoring?.active?
      "MIC MONITOR ACTIVE · VIRTUAL OUTPUTS NOT LIVE":
      "GRAPH READY · PCM MONITOR OFF") : "NATIVE ENGINE OFFLINE";
  if(!ok){
    nativeState=null;
    nativeGraphSignature="";
    nativeDeviceSignature="";
    $("native-routing-table").querySelector("tbody").replaceChildren();
    $("native-device-list").replaceChildren(
      create("p","empty compact-empty","Native service unavailable."));
    $("native-count").textContent="OFFLINE";
    renderMonitor({online:false,streams:{capture:[],playback:[]}});
    if(!connected)updateFaders({groups:[],levels:{},muted:[],routes:{}},"native");
    return;
  }
  nativeState=response;
  if(!connected){
    // The original Scarlett control service is optional. The primary mixer
    // still exposes the independently running native graph with accurate
    // capture status. Never pretend these controls modify uncaptured app PCM.
    const sources=response.graph.sources;
    updateFaders({
      groups:sources.map((x)=>x.name),
      levels:Object.fromEntries(sources.map((x)=>[x.name,x.gain])),
      muted:sources.filter((x)=>x.muted).map((x)=>x.name),
      routes:{}
    },"native");
    $("source-count").textContent=String(sources.length);
    $("offline-message").hidden=true;
    const badge=$("connection");
    applyClass(badge,true);
    applyClass(badge.querySelector(".led"),true);
    badge.querySelector("span:last-child").textContent="NATIVE MIXER SERVICE CONNECTED";
  }
  drawNativeMatrix(response.graph);
  drawDevices(response.devices);
  renderMonitor(response);
  const scarlett=response.devices.find((d)=>
    /scarlett|focusrite/i.test(d.name)&&d.inputChannels>0);
  if(scarlett && !connected){
    $("hardware-state").textContent="OS DEVICE FOUND";
    $("sidebar-device").textContent=scarlett.name;
    $("sidebar-device-status").textContent="Native Core Audio endpoint";
    $("physical-device-name").textContent=scarlett.name;
    $("physical-text").textContent="OS audio device present. USB controls offline.";
    applyClass($("sidebar-led"),true);
    applyClass($("physical-led"),true);
    $("scarlett-adapter-status").textContent="OS DEVICE DETECTED · CONTROLS NOT ACTIVE";
    applyClass($("scarlett-adapter-status"),false,"verified");
  }
}
async function controlNative(command) {
  try{
    await window.mixspan.nativeCommand(command);
    await refresh();
  }catch(error){showError(error);}
}
async function refresh(){
  if(loading)return;
  loading=true;
  try{
    const [legacy,native]=await Promise.allSettled([
      window.mixspan.state(),
      window.mixspan.nativeState()
    ]);
    const legacyOnline=legacy.status==="fulfilled"&&legacy.value.online;
    if(legacyOnline){
      render(true,legacy.value.state||null,"");
    }else if(connected || !(nativeState?.online)) {
      // Do not tear down and recreate working native faders on every poll
      // just because the old Scarlett-compatible backend is absent.
      render(false,null,
        legacy.status==="fulfilled"?legacy.value.error:
          legacy.reason?.message||"Legacy backend unavailable");
    }else{
      connected=false;
      model=null;
    }
    if(native.status==="fulfilled")renderNative(native.value);
    else renderNative({online:false,error:native.reason?.message});
  }catch(error){
    showError(error);
  }finally{loading=false;}
}
for(const button of document.querySelectorAll(".nav-item[data-view]")){
  button.addEventListener("click",()=>{
    for(const node of document.querySelectorAll(".nav-item"))node.classList.remove("active");
    button.classList.add("active");
    const view=button.dataset.view;
    $("breadcrumb").textContent=button.textContent.trim().replace(/\d{2}|PLANNED/g,"").trim();
    $(VIEWS[view])?.scrollIntoView({behavior:"smooth",block:"start"});
  });
}
$("retry-connection").addEventListener("click",()=>refresh());
$("refresh-devices").addEventListener("click",async()=>{
  try{
    const response=await window.mixspan.refreshDevices();
    renderNative(response);
  }catch(error){showError(error);}
});
$("monitor-capture").addEventListener("change",()=>refreshMonitorChannelOptions());
$("monitor-toggle").addEventListener("click",async()=>{
  if(!nativeState?.online)return;
  if(nativeState.graph?.monitoring?.active){
    await controlNative({type:"monitorStop"});
    return;
  }
  const captureIndex=Number($("monitor-capture").value);
  const playbackIndex=Number($("monitor-playback").value);
  const inputChannel=Number($("monitor-input-channel").value);
  const confirmed=window.confirm(
    "Start LIVE software microphone monitoring?\\n\\n"+
    "Your selected physical input will be captured and played into the selected "+
    "physical output. This can cause loud feedback if speakers are nearby. "+
    "Use headphones and turn hardware direct-monitoring off to avoid echo. "+
    "If the Mic to Monitor send is off, MixSpan will enable it at a conservative 15% level.");
  if(!confirmed)return;
  try{
    const micIndex=nativeState.graph.sources.findIndex((x)=>x.name==="Mic");
    const monitorIndex=nativeState.graph.buses.findIndex((x)=>x.name==="Monitor");
    const previous=nativeState.graph.sends[micIndex]?.[monitorIndex]||0;
    if(previous===0){
      await window.mixspan.nativeCommand({type:"send",source:"Mic",bus:"Monitor",value:.15});
    }
    await window.mixspan.nativeCommand({
      type:"monitorStart",captureIndex,playbackIndex,inputChannel
    });
    await refresh();
  }catch(error){showError(error);await refresh();}
});
$("docs-link").addEventListener("click",()=>window.mixspan.docs());
refresh();
setInterval(refresh,1600);
