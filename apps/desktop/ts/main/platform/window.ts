import {BrowserWindow} from "electron";
import path from "node:path";

/** Renderer remains sandboxed and cannot directly access system audio. */
export function createStudioWindow():BrowserWindow{
  const window=new BrowserWindow({
    width:1440,
    height:940,
    minWidth:1020,
    minHeight:690,
    title:"MixSpan",
    backgroundColor:"#111518",
    show:false,
    autoHideMenuBar:true,
    webPreferences:{
      preload:path.resolve(__dirname,"../../preload/index.js"),
      sandbox:true,
      contextIsolation:true,
      nodeIntegration:false,
      webSecurity:true,
      devTools:!process.env.MIXSPAN_DISABLE_DEVTOOLS
    }
  });
  window.once("ready-to-show",()=>window.show());
  window.loadFile(path.resolve(__dirname,"../../../src/index.html"));
  window.webContents.setWindowOpenHandler(()=>({action:"deny"}));
  window.webContents.on("will-navigate",event=>event.preventDefault());
  return window;
}
