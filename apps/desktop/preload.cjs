"use strict";
const {contextBridge,ipcRenderer}=require("electron");
contextBridge.exposeInMainWorld("mixspan",Object.freeze({
  state:()=>ipcRenderer.invoke("mixspan:state"),
  command:(data)=>ipcRenderer.invoke("mixspan:command",data),
  docs:()=>ipcRenderer.invoke("mixspan:docs"),
  nativeState:()=>ipcRenderer.invoke("mixspan:native-state"),
  nativeCommand:(data)=>ipcRenderer.invoke("mixspan:native-command",data),
  platform:process.platform
}));
