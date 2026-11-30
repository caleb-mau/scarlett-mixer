"use strict";
/** Transition adapter for the existing Scarlett Mixer localhost service.
 * Control plane only, never handles PCM audio data.
 */
const BASE = "http://127.0.0.1:17861";
const NAME = /^[\p{L}\p{N}][\p{L}\p{N} _.-]{0,79}$/u;
function channel(value) {
  if (typeof value !== "string" || !NAME.test(value)) throw new TypeError("Invalid channel");
  return value.toLowerCase();
}
async function request(path, params) {
  const url = new URL(path, BASE);
  for (const [k,v] of Object.entries(params || {})) url.searchParams.set(k, String(v));
  let res;
  try {
    res = await fetch(url, {method:params?"POST":"GET",cache:"no-store",
      signal:AbortSignal.timeout(1800)});
  } catch {throw new Error("MixSpan audio backend offline");}
  if (!res.ok) throw new Error("Audio backend rejected command (HTTP " + res.status + ")");
  return res;
}
async function state() {
  const data = await (await request("/state")).json();
  if (!data || !Array.isArray(data.groups) || !data.levels ||
      !Array.isArray(data.muted) || !data.routes ||
      !Array.isArray(data.scenes) || !Array.isArray(data.pads)) {
    throw new Error("Incompatible audio backend state");
  }
  return data;
}
async function command(payload) {
  if (!payload || typeof payload !== "object") throw new TypeError("Invalid command");
  const kind=payload.type;
  if (kind==="volume") {
    const level=Number(payload.value);
    if (!Number.isFinite(level)||level<0||level>1) throw new RangeError("Volume out of range");
    await request("/channel/"+encodeURIComponent(channel(payload.group))+"/volume",{value:level});
  } else if (kind==="mute") {
    if (typeof payload.muted!=="boolean") throw new TypeError("Invalid mute");
    await request("/channel/"+encodeURIComponent(channel(payload.group))+"/mute",
      {value:payload.muted?1:0});
  } else if (kind==="route") {
    if (!["system","scarlett","bus"].includes(payload.destination)) {
      throw new TypeError("Invalid route destination");
    }
    await request("/route/"+encodeURIComponent(channel(payload.group)),
      {destination:payload.destination});
  } else if (kind==="scene") {
    if (typeof payload.name!=="string"||!payload.name.trim()||payload.name.length>120)
      throw new TypeError("Invalid scene");
    await request("/scene/name",{name:payload.name});
  } else if (kind==="pad") {
    if (!Number.isInteger(payload.index)||payload.index<0||payload.index>63)
      throw new RangeError("Invalid pad");
    await request("/pad/"+payload.index,{});
  } else {
    throw new TypeError("Unsupported control operation");
  }
  return {ok:true};
}
module.exports={state,command,channel};
