/** Local-only communication with Scarlett Mixer. */
export type MixerState = {
  version: number;
  groups: string[];
  levels: Record<string, number>;
  muted: string[];
  routes: Record<string, string>;
  scenes: { id: string; name: string }[];
  pads: { index: number; name: string }[];
  scarlettConnected: boolean;
};
const BASE_URL = "http://127.0.0.1:17861";
export class ScarlettOfflineError extends Error {
  constructor(message = "Open Scarlett Mixer to connect Stream Deck.") {
    super(message);
    this.name = "ScarlettOfflineError";
  }
}
export async function getState(): Promise<MixerState> {
  let response: Response;
  try {
    response = await fetch(BASE_URL + "/state", {
      signal: AbortSignal.timeout(1800),
      headers: { Accept: "application/json" }
    });
  } catch { throw new ScarlettOfflineError(); }
  if (!response.ok) throw new ScarlettOfflineError("Scarlett Mixer returned " + response.status);
  const data: unknown = await response.json();
  if (!data || typeof data !== "object") throw new Error("Invalid Scarlett state");
  const state = data as MixerState;
  if (!Array.isArray(state.groups) || !state.levels || !Array.isArray(state.scenes))
    throw new Error("Invalid Scarlett state");
  return state;
}
export async function send(path: string, parameters: Record<string, string> = {}): Promise<string> {
  const url = new URL(BASE_URL + path);
  for (const [key, value] of Object.entries(parameters)) url.searchParams.set(key, value);
  let response: Response;
  try { response = await fetch(url, { method: "POST", signal: AbortSignal.timeout(2300) }); }
  catch { throw new ScarlettOfflineError(); }
  const body = await response.text();
  if (!response.ok) throw new Error(body || "Scarlett Mixer returned " + response.status);
  return body;
}
export function resolveGroup(state: MixerState, requested: string): string {
  const group = state.groups.find(g => g.toLowerCase() === requested.trim().toLowerCase());
  if (!group) throw new Error("Choose an existing Scarlett Mixer group.");
  return group;
}
export async function volume(group: string, amount: number): Promise<void> {
  if (!Number.isFinite(amount)) throw new Error("Invalid volume");
  await send("/channel/" + encodeURIComponent(group.toLowerCase()) + "/volume", {
    value: String(Math.max(0, Math.min(1, amount)))
  });
}
export async function mute(group: string, muted: boolean): Promise<void> {
  await send("/channel/" + encodeURIComponent(group.toLowerCase()) + "/mute", {
    value: muted ? "1" : "0"
  });
}
export async function route(group: string, destination: "system" | "scarlett" | "bus"): Promise<void> {
  await send("/route/" + encodeURIComponent(group.toLowerCase()), { destination });
}
export async function recallScene(name: string): Promise<void> {
  await send("/scene/name", { name });
}
export async function triggerPad(index: number): Promise<void> {
  if (!Number.isInteger(index) || index < 0 || index > 63) throw new Error("Invalid sound pad");
  await send("/pad/" + index);
}
