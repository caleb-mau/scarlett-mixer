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
function buildFaders(groups) {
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
    slider.addEventListener("change",()=>control({type:"volume",group,value:Number(slider.value)/100}));
    track.appendChild(slider);
    const meter=create("div","fader-meter");meter.appendChild(create("span"));
    controls.append(track,meter);
    const route=create("div","fader-route","CURRENT ROUTE");
    const mute=create("button","fader-mute","MUTE");
    mute.type="button";
    mute.setAttribute("aria-label","Mute "+group);
    mute.addEventListener("click",()=>control({type:"mute",group,muted:!model?.muted.includes(group)}));
    strip.append(head,percent,controls,route,mute);
    parent.appendChild(strip);
  });
  $("fader-count-label").textContent=groups.length+" CHANNEL"+(groups.length===1?"":"S");
}
function updateFaders(data) {
  const sig=JSON.stringify(data.groups);
  if(sig!==channelSignature){channelSignature=sig;buildFaders(data.groups);}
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
    strip.querySelector(".fader-route").textContent={
      system:"MAC OUTPUT",scarlett:"SCARLETT HARDWARE",bus:"VIRTUAL AUDIO"
    }[data.routes[group]]||"LOGICAL CHANNEL";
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
async function refresh(){
  if(loading)return;
  loading=true;
  try {
    const result=await window.mixspan.state();
    render(result.online,result.state||null,result.error||"");
  } catch(e){render(false,null,e.message||"Connection failed");}
  finally{loading=false;}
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
$("docs-link").addEventListener("click",()=>window.mixspan.docs());
refresh();
setInterval(refresh,1600);
