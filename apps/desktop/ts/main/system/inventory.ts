import type {NativeSnapshot,AudioEndpoint} from "../../contracts/audio";
import type {SystemDevice,ExpectedDevice,SystemSnapshot,PreflightItem} from "../../contracts/system";

const DEFAULT_STALE_MS=60_000;

/**
 * Persistent in-process system observation model.
 * It never opens any USB handle, network socket or audio stream itself.
 * Only known and fresh adapter evidence may appear as healthy/synced.
 */
export class SystemInventory {
  private devices=new Map<string,SystemDevice>();
  private expected:ExpectedDevice[]=[];
  constructor(private readonly staleAfterMs=DEFAULT_STALE_MS){
    if(!Number.isFinite(staleAfterMs)||staleAfterMs<1000)
      throw new RangeError("Invalid inventory stale threshold");
  }
  /** Only trusted service/adapters call this; not exposed as renderer IPC. */
  ingestNative(snapshot:NativeSnapshot,now=Date.now()):void{
    for(const endpoint of snapshot.devices){
      if(!endpoint.id||!endpoint.name)continue;
      const capabilities:string[]=[];
      if(endpoint.inputChannels>0)capabilities.push("audio.capture.discovered");
      if(endpoint.outputChannels>0)capabilities.push("audio.playback.discovered");
      // Native OS enumeration proves existence, not verified signal flow.
      const device:SystemDevice={
        id:"os:"+endpoint.backend+":"+endpoint.id,
        name:endpoint.name,
        category:"audio-interface",
        transport:endpoint.backend,
        source:"os-audio-inventory",
        evidence:"detected",
        health:"unknown",
        clock:"unknown",
        capabilities,
        lastSeen:now
      };
      this.devices.set(device.id,device);
    }
  }
  /** Vetted integration modules may provide data, never untrusted registry JSON. */
  ingestVerified(observed:SystemDevice,now=Date.now()):void{
    if(!observed.id||!observed.name||!observed.source||
       !Number.isFinite(now)||now<=0)throw new TypeError("Invalid device observation");
    this.devices.set(observed.id,{
      ...observed,
      capabilities:[...new Set(observed.capabilities)],
      lastSeen:now
    });
  }
  /** Internal configuration only, not a public write-capable renderer API. */
  setExpectedTopology(expected:readonly ExpectedDevice[]):void{
    if(expected.length>512)throw new RangeError("Installation topology too large");
    const keys=new Set<string>();
    this.expected=expected.map(item=>{
      if(!item.id||!item.label||keys.has(item.id)||
          !Array.isArray(item.requiredCapabilities)||
          item.requiredCapabilities.some(cap=>typeof cap!=="string"||!cap))
        throw new TypeError("Invalid or duplicate expected device");
      keys.add(item.id);
      return {...item,requiredCapabilities:[...item.requiredCapabilities]};
    });
  }
  snapshot(now=Date.now()):SystemSnapshot{
    const devices=[...this.devices.values()].sort((a,b)=>
      a.name.localeCompare(b.name)||a.id.localeCompare(b.id));
    const preflight:PreflightItem[]=this.expected.map(expected=>{
      const device=this.devices.get(expected.id);
      const missingCapabilities=device?
        expected.requiredCapabilities.filter(c=>!device.capabilities.includes(c)):
        [...expected.requiredCapabilities];
      const state=!device?"missing":
        now-device.lastSeen>this.staleAfterMs?"stale":
        missingCapabilities.length?"capability-missing":"detected";
      return {
        id:expected.id,label:expected.label,required:expected.required,
        state,missingCapabilities
      };
    });
    const clocks=devices.filter(d=>d.clock!=="unknown");
    // An empty set of clock observations never means "all synchronized".
    const knownClocksVerified=clocks.length>0 &&
      clocks.every(d=>d.clock==="synced") &&
      devices.every(d=>d.clock!=="unknown");
    return {observedAt:now,devices,preflight,knownClocksVerified};
  }
}
