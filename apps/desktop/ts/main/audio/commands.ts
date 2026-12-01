import {BUS_NAMES, SOURCE_NAMES, type NativeControl} from "../../contracts/audio";

/** Untrusted IPC input only maps into explicitly defined native control verbs. */
export function nativeCommand(data: unknown): string {
  if (!data || typeof data !== "object") throw new TypeError("Invalid native control payload");
  const c = data as Record<string, unknown>;
  if (c.type === "monitorStop") return "MONITOR_STOP";
  if (c.type === "monitorStart") {
    const valid = (v: unknown, max: number): v is number =>
      typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= max;
    if (!valid(c.captureIndex, 255) || !valid(c.playbackIndex, 255) ||
        !valid(c.inputChannel, 31)) throw new RangeError("Invalid physical input, output or channel");
    return "MONITOR_START " + c.captureIndex + " " + c.playbackIndex + " " + c.inputChannel;
  }
  if (typeof c.value !== "number")
    throw new RangeError("Gain or mute must be a finite numeric value between 0 and 1");
  const value = Number(c.value);
  if (!Number.isFinite(value) || value < 0 || value > 1)
    throw new RangeError("Gain or mute must be finite and between 0 and 1");
  const sources: readonly string[] = SOURCE_NAMES;
  const buses: readonly string[] = BUS_NAMES;
  if (c.type === "send" && typeof c.source === "string" &&
      typeof c.bus === "string" && sources.includes(c.source) && buses.includes(c.bus)) {
    if (c.source === "Chat" && c.bus === "ChatMic")
      throw new RangeError("Direct Chat to Chat Mic feedback route is prohibited");
    if (c.source === "Mic" && c.bus === "Monitor" && value > 0.15)
      throw new RangeError("Mic monitor send exceeds prevalidation maximum (15%)");
    return "SEND " + c.source + " " + c.bus + " " + value;
  }
  if ((c.type === "sourceMute" || c.type === "busMute") && value!==0 && value!==1)
    throw new RangeError("Mute must be exactly 0 or 1");
  if ((c.type === "sourceGain" || c.type === "sourceMute") &&
      typeof c.source === "string" && sources.includes(c.source)) {
    return (c.type === "sourceGain" ? "SOURCE_GAIN" : "SOURCE_MUTE") + " " +
      c.source + " - " + (c.type === "sourceMute" ? (value ? 1 : 0) : value);
  }
  if ((c.type === "busGain" || c.type === "busMute") &&
      typeof c.bus === "string" && buses.includes(c.bus)) {
    return (c.type === "busGain" ? "BUS_GAIN" : "BUS_MUTE") + " - " +
      c.bus + " " + (c.type === "busMute" ? (value ? 1 : 0) : value);
  }
  throw new TypeError("Unknown native control operation");
}

export function changesGraph(value: unknown): boolean {
  return !!value && typeof value === "object" &&
    ["send", "sourceGain", "sourceMute", "busGain", "busMute"]
      .includes(String((value as NativeControl).type));
}
