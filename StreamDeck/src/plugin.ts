import streamDeck, {
  action, SingletonAction,
  type KeyDownEvent, type DialDownEvent, type DialRotateEvent,
  type WillAppearEvent, type WillDisappearEvent, type DidReceiveSettingsEvent
} from "@elgato/streamdeck";
import {
  getState, mute, volume, route, recallScene, triggerPad,
  resolveGroup, type MixerState
} from "./api.js";

type Settings = {
  group?: string;
  operation?: "increase" | "decrease" | "set" | "toggle";
  step?: number;
  value?: number;
  pad?: number;
  scene?: string;
  destination?: "system" | "scarlett" | "bus";
  [key: string]: string | number | undefined;
};
type Kind = "volume" | "mute" | "pad" | "scene" | "route";
type ActionView = {
  id: string;
  kind: Kind;
  settings: Settings;
  action: { setTitle(title: string): Promise<void>; showAlert(): Promise<void> };
};
const visible = new Map<string, ActionView>();
let refreshing = false;

function normalized(kind: Kind, settings: Settings): Settings {
  return {
    group: settings.group || "Game",
    operation: settings.operation || "increase",
    step: Number.isFinite(settings.step) ? Math.max(1, Math.min(25, Number(settings.step))) : 5,
    value: Number.isFinite(settings.value) ? Math.max(0, Math.min(100, Number(settings.value))) : 50,
    pad: Number.isInteger(settings.pad) ? Number(settings.pad) : 0,
    scene: settings.scene || "",
    destination: settings.destination || "bus"
  };
}

async function updateTitle(
  actionRef: ActionView["action"], kind: Kind, settings: Settings,
  state: MixerState | undefined
): Promise<void> {
  if (!state) { await actionRef.setTitle("Scarlett\nOffline"); return; }
  const group = state.groups.find(g => g.toLowerCase() === (settings.group || "Game").toLowerCase())
    || settings.group || "Game";
  if (kind === "volume") {
    await actionRef.setTitle(group + "\n" + Math.round((state.levels[group] ?? 1) * 100) + "%");
  } else if (kind === "mute") {
    await actionRef.setTitle(group + "\n" + (state.muted.includes(group) ? "MUTED" : "LIVE"));
  } else if (kind === "pad") {
    await actionRef.setTitle(state.pads.find(p => p.index === settings.pad)?.name || "Pad " + settings.pad);
  } else if (kind === "scene") {
    await actionRef.setTitle(settings.scene || "Choose Scene");
  } else {
    await actionRef.setTitle(group + "\n" + (state.routes[group] || "system"));
  }
}

async function refreshVisible(): Promise<void> {
  if (refreshing || visible.size === 0) return;
  refreshing = true;
  let state: MixerState | undefined;
  try { state = await getState(); } catch { state = undefined; }
  await Promise.allSettled([...visible.values()].map(item =>
    updateTitle(item.action, item.kind, item.settings, state)
  ));
  refreshing = false;
}

abstract class BaseAction extends SingletonAction<Settings> {
  protected abstract readonly kind: Kind;

  override async onWillAppear(event: WillAppearEvent<Settings>): Promise<void> {
    if (!("setTitle" in event.action)) return;
    visible.set(event.action.id, {
      id: event.action.id,
      kind: this.kind,
      settings: normalized(this.kind, event.payload.settings),
      action: event.action as ActionView["action"]
    });
    await refreshVisible();
  }
  override onWillDisappear(event: WillDisappearEvent<Settings>): void {
    visible.delete(event.action.id);
  }
  override async onDidReceiveSettings(event: DidReceiveSettingsEvent<Settings>): Promise<void> {
    const existing = visible.get(event.action.id);
    if (existing) existing.settings = normalized(this.kind, event.payload.settings);
    await refreshVisible();
  }
  override async onPropertyInspectorDidAppear(): Promise<void> { await this.sendOptions(); }
  override async onSendToPlugin(): Promise<void> { await this.sendOptions(); }
  private async sendOptions(): Promise<void> {
    try {
      const state = await getState();
      await streamDeck.ui.sendToPropertyInspector({
        event: "options", online: true,
        groups: state.groups, scenes: state.scenes, pads: state.pads
      });
    } catch {
      await streamDeck.ui.sendToPropertyInspector({
        event: "options", online: false, groups: [], scenes: [], pads: []
      });
    }
  }
  override async onKeyDown(event: KeyDownEvent<Settings>): Promise<void> {
    await this.perform(event.action, normalized(this.kind, event.payload.settings));
  }
  override async onDialDown(event: DialDownEvent<Settings>): Promise<void> {
    const data = normalized(this.kind, event.payload.settings);
    await this.perform(event.action,
      this.kind === "volume" ? { ...data, operation: "toggle" } : data);
  }
  override async onDialRotate(event: DialRotateEvent<Settings>): Promise<void> {
    if (this.kind !== "volume") return;
    const data = normalized(this.kind, event.payload.settings);
    try {
      const state = await getState();
      const group = resolveGroup(state, data.group || "Game");
      const ticks = Number(event.payload.ticks);
      if (!Number.isFinite(ticks)) return;
      await volume(group, (state.levels[group] ?? 1) + ticks * Number(data.step) / 100);
      await refreshVisible();
    } catch (error) {
      streamDeck.logger.warn(String(error));
      await event.action.showAlert();
    }
  }
  private async perform(
    actionRef: { showOk?(): Promise<void>; showAlert(): Promise<void> },
    settings: Settings
  ): Promise<void> {
    try {
      const state = await getState();
      const group = this.kind === "pad" || this.kind === "scene" ? "" :
        resolveGroup(state, settings.group || "Game");
      if (this.kind === "volume") {
        const current = state.levels[group] ?? 1;
        const step = Number(settings.step || 5) / 100;
        if (settings.operation === "toggle") {
          await mute(group, !state.muted.includes(group));
        } else if (settings.operation === "set") {
          await volume(group, Number(settings.value || 0) / 100);
        } else {
          await volume(group, current + (settings.operation === "decrease" ? -step : step));
        }
      } else if (this.kind === "mute") {
        await mute(group, !state.muted.includes(group));
      } else if (this.kind === "pad") {
        await triggerPad(Number(settings.pad || 0));
      } else if (this.kind === "scene") {
        if (!settings.scene) throw new Error("Choose a scene in action settings.");
        await recallScene(settings.scene);
      } else {
        await route(group, settings.destination || "bus");
      }
      await actionRef.showOk?.();
      await refreshVisible();
    } catch (error) {
      streamDeck.logger.warn("Scarlett Mixer " + this.kind + ": " + String(error));
      await actionRef.showAlert();
    }
  }
}

@action({ UUID: "com.calebmau.scarlettmixer.volume" })
class VolumeAction extends BaseAction { protected readonly kind = "volume" as const; }
@action({ UUID: "com.calebmau.scarlettmixer.mute" })
class MuteAction extends BaseAction { protected readonly kind = "mute" as const; }
@action({ UUID: "com.calebmau.scarlettmixer.pad" })
class PadAction extends BaseAction { protected readonly kind = "pad" as const; }
@action({ UUID: "com.calebmau.scarlettmixer.scene" })
class SceneAction extends BaseAction { protected readonly kind = "scene" as const; }
@action({ UUID: "com.calebmau.scarlettmixer.route" })
class RouteAction extends BaseAction { protected readonly kind = "route" as const; }

streamDeck.actions.registerAction(new VolumeAction());
streamDeck.actions.registerAction(new MuteAction());
streamDeck.actions.registerAction(new PadAction());
streamDeck.actions.registerAction(new SceneAction());
streamDeck.actions.registerAction(new RouteAction());

setInterval(() => { void refreshVisible(); }, 3000);
streamDeck.connect();
