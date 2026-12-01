/**
 * One-file TypeScript preload compiled to plain CommonJS script.
 * Deliberately avoid top-level import/export: Electron sandbox supports a
 * limited require shim, not a general Node module loader in preloads.
 */
const electron:typeof import("electron")=require("electron");
const {contextBridge,ipcRenderer}=electron;

contextBridge.exposeInMainWorld("mixspan",Object.freeze({
  state:()=>ipcRenderer.invoke("mixspan:state"),
  command:(payload:unknown)=>ipcRenderer.invoke("mixspan:command",payload),
  docs:()=>ipcRenderer.invoke("mixspan:docs"),
  nativeState:()=>ipcRenderer.invoke("mixspan:native-state"),
  systemState:()=>ipcRenderer.invoke("mixspan:system-state"),
  refreshDevices:()=>ipcRenderer.invoke("mixspan:refresh-devices"),
  nativeCommand:(payload:unknown)=>ipcRenderer.invoke("mixspan:native-command",payload),
  platform:process.platform
}));
