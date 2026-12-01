/** Stable UI/control types. They do not claim the C++ engine is rendering PCM. */
export const SOURCE_NAMES = ["Mic", "Game", "Chat", "Music", "Browser", "System", "Sampler", "Line"] as const;
export const BUS_NAMES = ["Monitor", "Broadcast", "ChatMic", "Recorder"] as const;
export type SourceName = typeof SOURCE_NAMES[number];
export type BusName = typeof BUS_NAMES[number];
export type AudioEndpoint = Readonly<{
  id: string;
  name: string;
  backend: string;
  inputChannels: number;
  outputChannels: number;
  sampleRate: number;
  defaultInput: boolean;
  defaultOutput: boolean;
}>;
export type GraphChannel = {name: string; gain: number; muted: boolean};
export type MixGraph = {
  ok?: boolean;
  engine?: string;
  processingActive?: boolean;
  audioCaptureActive?: boolean;
  sources: GraphChannel[];
  buses: GraphChannel[];
  sends: number[][];
  monitoring?: {
    active: boolean;
    sampleRate: number;
    captureChannels: number;
    inputChannel: number;
  };
};
export type StreamEndpoint = {index: number; name: string; default: boolean; channels: number};
export type StreamInventory = {capture: StreamEndpoint[]; playback: StreamEndpoint[]; error: string};
export type NativeSnapshot = {
  online: true;
  devices: AudioEndpoint[];
  graph: MixGraph;
  streams: StreamInventory;
};
export type NativeControl =
  | {type: "send"; source: SourceName; bus: BusName; value: number}
  | {type: "sourceGain" | "sourceMute"; source: SourceName; value: number}
  | {type: "busGain" | "busMute"; bus: BusName; value: number}
  | {type: "monitorStart"; captureIndex: number; playbackIndex: number; inputChannel: number}
  | {type: "monitorStop"};
export type NativeResult = {ok: true; [key: string]: unknown};
export type DiscoveryStatus = "detected" | "available" | "requires-authorization" | "unsupported" | "offline";
