"use strict";
const {test}=require("node:test");
const assert=require("node:assert/strict");
const fs=require("node:fs");
const path=require("node:path");
const {nativeCommand}=require("../dist/main/audio/commands.js");
const {SOURCE_NAMES,BUS_NAMES}=require("../dist/contracts/audio.js");

test("sandbox preload is a single compiled require-electron script",()=>{
  const preload=fs.readFileSync(path.join(__dirname,"../dist/preload/index.js"),"utf8");
  assert.match(preload,/require\("electron"\)/);
  assert.doesNotMatch(preload,/Object\.defineProperty\(exports,/);
  assert.doesNotMatch(preload,/require\("node:fs"\)/);
});
test("typed control protocol preserves fixed native topology",()=>{
  assert.equal(SOURCE_NAMES.length,8);
  assert.equal(BUS_NAMES.length,4);
  assert.equal(nativeCommand({type:"sourceGain",source:"Mic",value:0.4}),
    "SOURCE_GAIN Mic - 0.4");
  assert.equal(nativeCommand({type:"busMute",bus:"Recorder",value:1}),
    "BUS_MUTE - Recorder 1");
});
test("typed IPC rejects string gains, fractional mute and chat feedback",()=>{
  assert.throws(()=>nativeCommand({type:"send",source:"Game",bus:"Monitor",value:"1"}),RangeError);
  assert.throws(()=>nativeCommand({type:"sourceMute",source:"Mic",value:0.7}),RangeError);
  assert.throws(()=>nativeCommand({type:"busMute",bus:"Monitor",value:-1}),RangeError);
  assert.throws(()=>nativeCommand({type:"send",source:"Chat",bus:"ChatMic",value:1}),RangeError);
});
test("official Framer brand tokens and original mark are bundled",()=>{
  const tokens=require("../assets/brand/tokens.json");
  assert.deepEqual(tokens.colors,{
    graphite:"#111518",panel:"#1B2226",signal:"#A6F45C",
    paper:"#F3F5EF",muted:"#A9B4B9",line:"#303A3F"
  });
  assert.equal(tokens.fonts.display,"Space Grotesk");
  assert.equal(tokens.fonts.body,"Inter");
  const svg=fs.readFileSync(path.join(__dirname,"../assets/brand/mixspan-mark-signal.svg"),"utf8");
  assert.match(svg,/M8 47V24L20 12l12 12 12-12 12 12v23/);
  assert.match(svg,/stroke="#A6F45C"/);
});
