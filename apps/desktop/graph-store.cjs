"use strict";
// Persist software mixing state only. No OS audio device IDs, USB firmware,
// network credentials, serial numbers, capture recordings or active-monitor
// permissions are ever stored here.
const fs = require("node:fs");
const path = require("node:path");
const {randomUUID} = require("node:crypto");

const SOURCE_NAMES = Object.freeze(["Mic","Game","Chat","Music","Browser","System","Sampler","Line"]);
const BUS_NAMES = Object.freeze(["Monitor","Broadcast","ChatMic","Recorder"]);
const VERSION = 1;
const LIMIT_BYTES = 64 * 1024;

function allowedLevel(x) {
  return typeof x === "number" && Number.isFinite(x) && x >= 0 && x <= 1;
}

function sanitizeGraph(graph) {
  if (!graph || typeof graph !== "object" || !Array.isArray(graph.sources)
      || !Array.isArray(graph.buses) || !Array.isArray(graph.sends)
      || graph.sources.length !== SOURCE_NAMES.length
      || graph.buses.length !== BUS_NAMES.length
      || graph.sends.length !== SOURCE_NAMES.length) {
    throw new TypeError("Invalid software graph");
  }
  const source = graph.sources.map((item,i) => {
    if (!item || item.name !== SOURCE_NAMES[i]
        || !allowedLevel(item.gain) || typeof item.muted !== "boolean") {
      throw new TypeError("Invalid graph source");
    }
    return {name:item.name,gain:item.gain,muted:item.muted};
  });
  const buses = graph.buses.map((item,i) => {
    if (!item || item.name !== BUS_NAMES[i]
        || !allowedLevel(item.gain) || typeof item.muted !== "boolean") {
      throw new TypeError("Invalid graph bus");
    }
    return {name:item.name,gain:item.gain,muted:item.muted};
  });
  const sends = graph.sends.map((row,i) => {
    if (!Array.isArray(row) || row.length !== BUS_NAMES.length ||
        !row.every(allowedLevel)) {
      throw new TypeError("Invalid graph send row");
    }
    if (i === 2 && row[2] !== 0) {
      throw new TypeError("Cannot return Chat playback into Chat Mic");
    }
    if (i === 0 && row[0] > 0.15) {
      throw new TypeError("Persisted microphone monitor gain is above safe starting value");
    }
    return [...row];
  });
  return {sources:source,buses,sends};
}

function nativeGraphCommands(graph) {
  const validated = sanitizeGraph(graph);
  const commands=[];
  for (let i=0;i<SOURCE_NAMES.length;i++) {
    const item=validated.sources[i];
    commands.push("SOURCE_GAIN "+item.name+" - "+item.gain);
    commands.push("SOURCE_MUTE "+item.name+" - "+(item.muted?1:0));
  }
  for (let i=0;i<BUS_NAMES.length;i++) {
    const item=validated.buses[i];
    commands.push("BUS_GAIN - "+item.name+" "+item.gain);
    commands.push("BUS_MUTE - "+item.name+" "+(item.muted?1:0));
  }
  for (let s=0;s<SOURCE_NAMES.length;s++) {
    for (let b=0;b<BUS_NAMES.length;b++) {
      commands.push("SEND "+SOURCE_NAMES[s]+" "+BUS_NAMES[b]+" "+validated.sends[s][b]);
    }
  }
  return commands;
}

class GraphStore {
  constructor(dir) {
    if (typeof dir !== "string" || !path.isAbsolute(dir)) {
      throw new TypeError("Graph settings directory must be absolute");
    }
    this.dir=dir;
    this.file=path.join(dir,"mixspan-graph-v1.json");
  }
  load() {
    try {
      const stat=fs.lstatSync(this.file);
      if (!stat.isFile() || stat.isSymbolicLink() || stat.size > LIMIT_BYTES) return null;
      const parsed=JSON.parse(fs.readFileSync(this.file,"utf8"));
      if (parsed?.version !== VERSION) return null;
      return sanitizeGraph(parsed.graph);
    } catch {
      return null; // Corrupt or incompatible files cannot mutate the audio graph.
    }
  }
  save(graph) {
    const validated=sanitizeGraph(graph);
    fs.mkdirSync(this.dir,{recursive:true,mode:0o700});
    const tempfile=path.join(this.dir,".mixspan-graph-"+randomUUID()+".tmp");
    try {
      fs.writeFileSync(tempfile, JSON.stringify({version:VERSION,graph:validated})+"\n",
        {encoding:"utf8",flag:"wx",mode:0o600});
      fs.renameSync(tempfile,this.file);
    } finally {
      try {fs.unlinkSync(tempfile);}catch{}
    }
    return validated;
  }
  async restore(host) {
    const graph=this.load();
    if (!graph) return false;
    // No MONITOR_START, hardware control, USB or system configuration commands.
    // In particular an old session cannot start microphone capture on relaunch.
    for (const command of nativeGraphCommands(graph)) await host.request(command);
    return true;
  }
}
module.exports={GraphStore,sanitizeGraph,nativeGraphCommands,SOURCE_NAMES,BUS_NAMES};
