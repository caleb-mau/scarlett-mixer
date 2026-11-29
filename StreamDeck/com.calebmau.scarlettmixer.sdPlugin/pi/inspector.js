/* Elgato Stream Deck property inspector WebSocket protocol.
 * This script uses no external scripts, CDNs, or HTTP directly.
 */
(() => {
  "use strict";
  let socket;
  let context;
  let actionId = "";
  let settings = {};
  const ids = ["group", "operation", "step", "value", "pad", "scene", "destination"];
  const $ = (id) => document.getElementById(id);

  function send(message) {
    if (socket?.readyState === WebSocket.OPEN) socket.send(JSON.stringify(message));
  }
  function persist() {
    for (const id of ids) {
      const el = $(id);
      if (el && el.closest(".field")?.classList.contains("show")) {
        settings[id] = (id === "step" || id === "value" || id === "pad")
          ? Number(el.value) : el.value;
      }
    }
    send({ event: "setSettings", context, payload: settings });
  }
  function selectOptions(id, items, getValue, getName) {
    const el = $(id);
    const current = String(settings[id] ?? el.value);
    el.replaceChildren();
    for (const item of items) {
      const option = document.createElement("option");
      option.value = String(getValue(item));
      option.textContent = String(getName(item));
      el.appendChild(option);
    }
    if (Array.from(el.options).some(o => o.value === current)) el.value = current;
  }
  function hydrate() {
    for (const id of ids) if (settings[id] !== undefined && $(id)) {
      $(id).value = String(settings[id]);
    }
  }
  function show(kind) {
    for (const item of document.querySelectorAll(".field")) {
      item.classList.toggle("show", item.dataset.for?.split(" ").includes(kind));
    }
  }
  function update(payload) {
    const isOnline = Boolean(payload.online);
    $("status").textContent = isOnline ? "Connected to Scarlett Mixer" :
      "Scarlett Mixer is offline. Open the app, then refresh.";
    $("status").classList.toggle("connected", isOnline);
    if (!isOnline) return;
    selectOptions("group", payload.groups || ["Game"], x => x, x => x);
    selectOptions("pad", payload.pads || [], x => x.index, x => x.name);
    selectOptions("scene", payload.scenes || [],
      x => x.name, x => x.name);
    hydrate();
  }
  document.addEventListener("DOMContentLoaded", () => {
    for (const id of ids) $(id)?.addEventListener("change", persist);
    $("refresh").addEventListener("click", () => send({
      event: "sendToPlugin", action: actionId, context, payload: { event: "refresh" }
    }));
  });
  window.connectElgatoStreamDeckSocket = function (port, uuid, registerEvent, _info, actionInfo) {
    context = uuid;
    try {
      const parsed = JSON.parse(actionInfo);
      actionId = parsed.action || "";
      settings = parsed.payload?.settings || {};
      const kind = actionId.split(".").pop();
      show(kind);
      hydrate();
    } catch { show("volume"); }
    socket = new WebSocket("ws://127.0.0.1:" + port);
    socket.addEventListener("open", () => {
      send({ event: registerEvent, uuid });
      send({ event: "sendToPlugin", action: actionId, context,
        payload: { event: "refresh" } });
    });
    socket.addEventListener("message", (evt) => {
      let data;
      try { data = JSON.parse(evt.data); } catch { return; }
      if (data.event === "didReceiveSettings" && data.payload?.settings) {
        settings = data.payload.settings;
        hydrate();
      } else if (data.event === "sendToPropertyInspector" && data.payload) {
        update(data.payload);
      }
    });
    socket.addEventListener("close", () => {
      $("status").textContent = "Stream Deck connection closed.";
      $("status").classList.remove("connected");
    });
  };
})();
