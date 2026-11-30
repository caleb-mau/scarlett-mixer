const {test}=require("node:test"), assert=require("node:assert/strict");
const {state,command,channel}=require("../bridge.cjs");
test("channel validation",()=>{
  assert.equal(channel("My Game"),"my game");
  assert.throws(()=>channel("../bad"),TypeError);
});
test("whitelisted local control commands",async()=>{
  const original=globalThis.fetch;
  const visited=[];
  globalThis.fetch=async(url,opts)=>{
    visited.push([new URL(url),opts.method]);
    return new Response("OK",{status:200});
  };
  try{
    await command({type:"volume",group:"Game",value:.5});
    await command({type:"mute",group:"Chat",muted:true});
    await command({type:"route",group:"Music",destination:"scarlett"});
    await command({type:"scene",name:"Sunday Service"});
    await command({type:"pad",index:1});
    assert.equal(visited.length,5);
    assert(visited.every(([url,method])=>url.host==="127.0.0.1:17861"&&method==="POST"));
    assert.equal(visited[0][0].pathname,"/channel/game/volume");
  }finally{globalThis.fetch=original;}
});
test("deny unsupported operations",async()=>{
  await assert.rejects(()=>command({type:"write-firmware"}),TypeError);
  await assert.rejects(()=>command({type:"route",group:"Game",destination:"network"}),TypeError);
  await assert.rejects(()=>command({type:"volume",group:"Game",value:999}),RangeError);
});
test("read and validate backend status",async()=>{
  const orig=globalThis.fetch;
  globalThis.fetch=async()=>new Response(JSON.stringify({
    groups:["Game"],levels:{Game:.6},muted:[],routes:{Game:"system"},
    scenes:[],pads:[],scarlettConnected:true
  }),{status:200});
  try{assert.equal((await state()).groups[0],"Game");}
  finally{globalThis.fetch=orig;}
});
