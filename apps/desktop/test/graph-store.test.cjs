"use strict";
const {test}=require("node:test");
const assert=require("node:assert/strict");
const fs=require("node:fs");
const os=require("node:os");
const path=require("node:path");
const {GraphStore,sanitizeGraph,nativeGraphCommands,SOURCE_NAMES,BUS_NAMES}=
  require("../graph-store.cjs");

function fixture(){
  return {
    sources:SOURCE_NAMES.map((name)=>({name,gain:.8,muted:false})),
    buses:BUS_NAMES.map((name)=>({name,gain:1,muted:false})),
    sends:SOURCE_NAMES.map((name,i)=>BUS_NAMES.map((bus,j)=>
      (name==="Mic"&&(bus==="Broadcast"||bus==="ChatMic"))?1:
      (i>=1&&j===0)?1:0))
  };
}
test("persist a validated, software-only graph",()=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),"mixspan-graph-test-"));
  try {
    const store=new GraphStore(dir);
    assert.equal(store.load(),null);
    const graph=fixture();
    graph.sources[1].gain=.42;
    graph.sends[1][1]=.25;
    store.save({...graph,firmware:"private",deviceId:"private"});
    const stored=store.load();
    assert.equal(stored.sources[1].gain,.42);
    assert.equal(stored.sends[1][1],.25);
    const json=fs.readFileSync(store.file,"utf8");
    assert(!json.includes("firmware")&&!json.includes("deviceId"));
    // Node's POSIX mode bits are not a Windows NTFS ACL. On Windows,
    // app.getPath("userData") uses the user's profile directory ACL.
    if (process.platform !== "win32") {
      assert.equal(fs.statSync(store.file).mode&0o777,0o600);
    }
  } finally {fs.rmSync(dir,{recursive:true,force:true});}
});
test("reject untrusted and feedback-prone persisted graphs",()=>{
  const invalid=fixture();
  invalid.sends[2][2]=1;
  assert.throws(()=>sanitizeGraph(invalid),TypeError);
  invalid.sends[2][2]=0;
  invalid.sends[0][0]=1;
  assert.throws(()=>sanitizeGraph(invalid),TypeError);
  invalid.sends[0][0]=.15;
  invalid.sources[0].gain=NaN;
  assert.throws(()=>sanitizeGraph(invalid),TypeError);
  invalid.sources[0].gain=.75;
  assert.equal(sanitizeGraph(invalid).sources[0].gain,.75);
});
test("corrupt files never apply hardware audio commands",async()=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),"mixspan-graph-bad-"));
  try {
    const store=new GraphStore(dir);
    fs.writeFileSync(store.file,'{"version":1,"graph":{"bad":"data"}}');
    assert.equal(store.load(),null);
    let called=0;
    assert.equal(await store.restore({request:async()=>called++}),false);
    assert.equal(called,0);
  } finally {fs.rmSync(dir,{recursive:true,force:true});}
});
test("restoration replays only MixSpan graph commands",async()=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),"mixspan-graph-replay-"));
  try {
    const store=new GraphStore(dir);
    const graph=fixture();
    graph.sends[0][0]=.15;
    store.save(graph);
    const received=[];
    assert.equal(await store.restore({request:async(line)=>{received.push(line);return {ok:true};}}),true);
    assert.deepEqual(received,nativeGraphCommands(graph));
    assert(received.every(x=>/^(SOURCE_GAIN|SOURCE_MUTE|BUS_GAIN|BUS_MUTE|SEND) /.test(x)));
    assert(!received.some(x=>/MONITOR_START|firmware|WRITE/i.test(x)));
  } finally {fs.rmSync(dir,{recursive:true,force:true});}
});
