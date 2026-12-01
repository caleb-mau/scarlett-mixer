"use strict";
const {test}=require("node:test");
const assert=require("node:assert/strict");
const {SystemInventory}=require("../dist/main/system/inventory.js");
function sample(){
  return {online:true,devices:[{
    id:"real-os-uid",name:"Scarlett Solo 4th Gen",backend:"coreaudio",
    inputChannels:2,outputChannels:2,sampleRate:48000,
    defaultInput:true,defaultOutput:true
  }],graph:{sources:[],buses:[],sends:[]},
  streams:{capture:[],playback:[],error:""}};
}
test("OS audio discovery does not claim monitored audio or healthy clock",()=>{
  const inv=new SystemInventory();
  inv.ingestNative(sample(),1000);
  const status=inv.snapshot(1100);
  assert.equal(status.devices.length,1);
  assert.equal(status.devices[0].evidence,"detected");
  assert.equal(status.devices[0].health,"unknown");
  assert.equal(status.devices[0].clock,"unknown");
  assert.equal(status.knownClocksVerified,false);
  assert.deepEqual(status.devices[0].capabilities,
    ["audio.capture.discovered","audio.playback.discovered"]);
});
test("expected installation differentiates missing, stale and insufficient capabilities",()=>{
  const inv=new SystemInventory(1000);
  inv.setExpectedTopology([
    {id:"os:coreaudio:real-os-uid",label:"Scarlett",required:true,requiredCapabilities:["audio.capture.discovered"]},
    {id:"shure:pastor",label:"Pastor RF",required:true,requiredCapabilities:["rf.battery.read"]}
  ]);
  inv.ingestNative(sample(),1000);
  assert.deepEqual(inv.snapshot(1100).preflight.map(x=>x.state),["detected","missing"]);
  assert.deepEqual(inv.snapshot(3000).preflight.map(x=>x.state),["stale","missing"]);
  inv.setExpectedTopology([
    {id:"os:coreaudio:real-os-uid",label:"Scarlett",required:true,requiredCapabilities:["hardware.preamp.write"]}
  ]);
  assert.equal(inv.snapshot(1100).preflight[0].state,"capability-missing");
});
test("topology rejects duplicate IDs and never invents network hardware",()=>{
  const inv=new SystemInventory();
  assert.throws(()=>inv.setExpectedTopology([
    {id:"x",label:"A",required:true,requiredCapabilities:[]},
    {id:"x",label:"B",required:true,requiredCapabilities:[]}
  ]),TypeError);
  assert.equal(inv.snapshot().devices.length,0);
  assert.equal(inv.snapshot().knownClocksVerified,false);
});
