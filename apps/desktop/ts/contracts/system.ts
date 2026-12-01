/** The inventory is evidence-based, not a claim of live multichannel audio. */
export type SystemCategory =
  "audio-interface" | "console" | "rf-receiver" | "network-audio" |
  "monitor" | "control-surface" | "computer" | "other";
export type EvidenceState = "detected" | "control-connected" | "audio-verified";
export type HealthState = "unknown" | "healthy" | "warning" | "critical";
export type ClockState = "unknown" | "synced" | "unsynced";
export interface SystemDevice {
  id: string;
  name: string;
  category: SystemCategory;
  transport: string;
  source: string;
  evidence: EvidenceState;
  health: HealthState;
  clock: ClockState;
  capabilities: string[];
  lastSeen: number;
}
export interface ExpectedDevice {
  id: string;
  label: string;
  required: boolean;
  requiredCapabilities: string[];
}
export type PreflightState = "detected" | "missing" | "stale" | "capability-missing";
export interface PreflightItem {
  id: string;
  label: string;
  state: PreflightState;
  required: boolean;
  missingCapabilities: string[];
}
export interface SystemSnapshot {
  observedAt: number;
  devices: SystemDevice[];
  preflight: PreflightItem[];
  knownClocksVerified: boolean;
}
