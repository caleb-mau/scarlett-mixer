import {app, BrowserWindow, session} from "electron";
import {NativeHost,nativeBinary} from "./audio/native-host";
import {GraphStore} from "./state/graph-store";
import {SystemInventory} from "./system/inventory";
import {createStudioWindow} from "./platform/window";
import {registerIpc} from "./ipc";

let currentWindow:BrowserWindow|null=null;
let host:NativeHost|null=null;

app.whenReady().then(()=>{
  app.setAppUserModelId("com.calebmau.mixspan");
  // No remote content in the local renderer. External links are handled
  // through allowlisted main-process commands.
  session.defaultSession.webRequest.onBeforeRequest((details,callback)=>{
    const url=details.url;
    callback({cancel:!url.startsWith("file://")&&!url.startsWith("devtools://")});
  });
  host=new NativeHost(nativeBinary({
    packaged:app.isPackaged,
    resourcesPath:process.resourcesPath
  }));
  const store=new GraphStore(app.getPath("userData"));
  host.start();
  registerIpc(()=>currentWindow,host,store,new SystemInventory());
  // Restore settings on the control plane only. Never start capture here.
  store.restore(host).catch((error:unknown)=>{
    console.error("MixSpan could not restore software graph settings:",
      error instanceof Error?error.message:String(error));
  });
  currentWindow=createStudioWindow();
  app.on("activate",()=>{
    if(BrowserWindow.getAllWindows().length===0)currentWindow=createStudioWindow();
  });
});
app.on("window-all-closed",()=>{
  if(process.platform!=="darwin")app.quit();
});
app.on("before-quit",()=>host?.stop());
