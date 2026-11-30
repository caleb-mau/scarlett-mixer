"use strict";
const {app,BrowserWindow,ipcMain,shell,session}=require("electron");
const path=require("node:path");
const backend=require("./bridge.cjs");
let windowRef;
function createWindow() {
  windowRef=new BrowserWindow({
    width:1540,height:980,minWidth:1060,minHeight:710,backgroundColor:"#0d1016",
    title:"MixSpan",show:false,
    titleBarStyle:process.platform==="darwin"?"hiddenInset":"default",
    webPreferences:{preload:path.join(__dirname,"preload.cjs"),sandbox:true,
      contextIsolation:true,nodeIntegration:false,webSecurity:true,
      devTools:!app.isPackaged}
  });
  windowRef.once("ready-to-show",()=>windowRef?.show());
  windowRef.loadFile(path.join(__dirname,"src","index.html"));
  windowRef.webContents.setWindowOpenHandler(()=>({action:"deny"}));
  windowRef.webContents.on("will-navigate",(e)=>e.preventDefault());
}
app.whenReady().then(()=>{
  app.setAppUserModelId("com.calebmau.mixspan");
  session.defaultSession.webRequest.onBeforeRequest((details,callback)=>{
    callback({cancel:!details.url.startsWith("file://") && !details.url.startsWith("devtools://")});
  });
  ipcMain.handle("mixspan:state",async(event)=>{
    if(event.sender!==windowRef?.webContents) return {online:false,error:"Invalid window"};
    try{return {online:true,state:await backend.state()};}
    catch(error){return {online:false,error:error.message||"Backend offline"};}
  });
  ipcMain.handle("mixspan:command",async(event,payload)=>{
    if(event.sender!==windowRef?.webContents)throw new Error("Invalid window");
    return await backend.command(payload);
  });
  ipcMain.handle("mixspan:docs",async(event)=>{
    if(event.sender===windowRef?.webContents)
      await shell.openExternal("https://github.com/caleb-mau/mixspan");
  });
  createWindow();
  app.on("activate",()=>{
    if(BrowserWindow.getAllWindows().length===0)createWindow();
  });
});
app.on("window-all-closed",()=>{if(process.platform!=="darwin")app.quit();});
