import {ipcMain, shell, type BrowserWindow, type IpcMainInvokeEvent} from "electron";
import {NativeHost} from "./audio/native-host";
import {nativeCommand, changesGraph} from "./audio/commands";
import {GraphStore} from "./state/graph-store";
import {SystemInventory} from "./system/inventory";

/** Compatibility API for the earlier Scarlett local service, not PCM handling. */
type LegacyBridge={
  state():Promise<unknown>;
  command(payload:unknown):Promise<unknown>;
};
const legacy=require("../../bridge.cjs") as LegacyBridge;

export function registerIpc(
  getWindow:()=>BrowserWindow|null,
  host:NativeHost,
  store:GraphStore,
  inventory:SystemInventory
):void{
  const authorize=(event:IpcMainInvokeEvent)=>{
    if(event.sender!==getWindow()?.webContents)throw new Error("Invalid window");
  };
  ipcMain.handle("mixspan:state",async(event)=>{
    authorize(event);
    try{return {online:true,state:await legacy.state()};}
    catch(error){
      return {online:false,error:error instanceof Error?error.message:"Backend offline"};
    }
  });
  ipcMain.handle("mixspan:command",async(event,payload:unknown)=>{
    authorize(event);
    return legacy.command(payload);
  });
  ipcMain.handle("mixspan:native-state",async(event)=>{
    authorize(event);
    if(!host.child)return {online:false,error:host.error||"Native host unavailable"};
    try{return await host.snapshot();}
    catch(error){
      return {online:false,error:error instanceof Error?error.message:"Native host offline"};
    }
  });
  ipcMain.handle("mixspan:system-state",async(event)=>{
    authorize(event);
    if(!host.child)return {online:false,error:host.error||"Native host unavailable"};
    try{
      const native=await host.snapshot();
      inventory.ingestNative(native);
      return {online:true,...inventory.snapshot()};
    }catch(error){
      return {online:false,error:error instanceof Error?error.message:"System inventory unavailable"};
    }
  });
  ipcMain.handle("mixspan:refresh-devices",async(event)=>{
    authorize(event);
    if(!host.child)throw new Error("Native host unavailable");
    host.invalidateDevices();
    return host.snapshot();
  });
  ipcMain.handle("mixspan:native-command",async(event,payload:unknown)=>{
    authorize(event);
    if(!host.child)throw new Error("Native host unavailable");
    const result=await host.request(nativeCommand(payload));
    if(changesGraph(payload)){
      const graph=await host.request("STATE");
      store.save(graph);
    }
    return result;
  });
  ipcMain.handle("mixspan:docs",async(event)=>{
    authorize(event);
    return shell.openExternal("https://github.com/caleb-media-studio/mixspan");
  });
}
