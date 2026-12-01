import fs from "node:fs";
import path from "node:path";
import {randomUUID} from "node:crypto";
import {SOURCE_NAMES, BUS_NAMES, type GraphChannel, type MixGraph} from "../../contracts/audio";

export {SOURCE_NAMES, BUS_NAMES};
const VERSION=1;
const MAX_FILE_BYTES=64*1024;
type SavedGraph=Pick<MixGraph,"sources"|"buses"|"sends">;

function isLevel(v:unknown):v is number{
  return typeof v==="number"&&Number.isFinite(v)&&v>=0&&v<=1;
}
function isChannel(v:unknown,name:string):v is GraphChannel{
  return !!v&&typeof v==="object"&&
    (v as GraphChannel).name===name&&
    isLevel((v as GraphChannel).gain)&&
    typeof (v as GraphChannel).muted==="boolean";
}
export function sanitizeGraph(raw:unknown):SavedGraph{
  if(!raw||typeof raw!=="object")throw new TypeError("Invalid software graph");
  const graph=raw as Partial<SavedGraph>;
  if(!Array.isArray(graph.sources)||!Array.isArray(graph.buses)||
     !Array.isArray(graph.sends)||
     graph.sources.length!==SOURCE_NAMES.length||
     graph.buses.length!==BUS_NAMES.length||graph.sends.length!==SOURCE_NAMES.length)
    throw new TypeError("Invalid software graph");
  const sources=graph.sources.map((channel,i)=>{
    if(!isChannel(channel,SOURCE_NAMES[i]!))throw new TypeError("Invalid graph source");
    return {name:channel.name,gain:channel.gain,muted:channel.muted};
  });
  const buses=graph.buses.map((channel,i)=>{
    if(!isChannel(channel,BUS_NAMES[i]!))throw new TypeError("Invalid graph bus");
    return {name:channel.name,gain:channel.gain,muted:channel.muted};
  });
  const sends=graph.sends.map((row,i)=>{
    if(!Array.isArray(row)||row.length!==BUS_NAMES.length||!row.every(isLevel))
      throw new TypeError("Invalid graph send row");
    if(i===2&&row[2]!==0)throw new TypeError("Cannot return Chat playback into Chat Mic");
    if(i===0&&row[0]!>0.15)
      throw new TypeError("Persisted microphone monitor gain is above safe starting value");
    return [...row] as number[];
  });
  return {sources,buses,sends};
}
export function nativeGraphCommands(raw:unknown):string[]{
  const graph=sanitizeGraph(raw);
  const commands:string[]=[];
  for(const channel of graph.sources){
    commands.push("SOURCE_GAIN "+channel.name+" - "+channel.gain);
    commands.push("SOURCE_MUTE "+channel.name+" - "+(channel.muted?1:0));
  }
  for(const channel of graph.buses){
    commands.push("BUS_GAIN - "+channel.name+" "+channel.gain);
    commands.push("BUS_MUTE - "+channel.name+" "+(channel.muted?1:0));
  }
  for(let s=0;s<SOURCE_NAMES.length;s++){
    for(let b=0;b<BUS_NAMES.length;b++){
      commands.push("SEND "+SOURCE_NAMES[s]+" "+BUS_NAMES[b]+" "+graph.sends[s]![b]);
    }
  }
  return commands;
}

/** Atomic local user settings. This module cannot initiate OS capture or USB writes. */
export class GraphStore{
  readonly file:string;
  constructor(private readonly dir:string){
    if(typeof dir!=="string"||!path.isAbsolute(dir))
      throw new TypeError("Graph settings directory must be absolute");
    this.file=path.join(dir,"mixspan-graph-v1.json");
  }
  load():SavedGraph|null{
    try{
      const stat=fs.lstatSync(this.file);
      if(!stat.isFile()||stat.isSymbolicLink()||stat.size>MAX_FILE_BYTES)return null;
      const parsed=JSON.parse(fs.readFileSync(this.file,"utf8")) as {version?:number;graph?:unknown};
      if(parsed?.version!==VERSION)return null;
      return sanitizeGraph(parsed.graph);
    }catch{return null;}
  }
  save(raw:unknown):SavedGraph{
    const validated=sanitizeGraph(raw);
    fs.mkdirSync(this.dir,{recursive:true,mode:0o700});
    const tempfile=path.join(this.dir,".mixspan-graph-"+randomUUID()+".tmp");
    try{
      fs.writeFileSync(tempfile,JSON.stringify({version:VERSION,graph:validated})+"\n",
        {encoding:"utf8",flag:"wx",mode:0o600});
      fs.renameSync(tempfile,this.file);
    }finally{
      try{fs.unlinkSync(tempfile);}catch{}
    }
    return validated;
  }
  async restore(host:{request(line:string):Promise<unknown>}):Promise<boolean>{
    const graph=this.load();
    if(!graph)return false;
    // Only gain/mute/send. NEVER MONITOR_START, USB write or firmware command.
    for(const command of nativeGraphCommands(graph))await host.request(command);
    return true;
  }
}
