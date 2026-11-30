"use strict";
const {contextBridge,ipcRenderer}=require("electron");
contextBridge.exposeInMainWorld("mixspan",Object.freeze({
  state:()=>ipcRenderer.invoke("mixspan:state"),
  command:(data)=>ipcRenderer.invoke("mixspan:command",data),
  docs:()=>ipcRenderer.invoke("mixspan:docs"),
  platform:process.platform
}));
