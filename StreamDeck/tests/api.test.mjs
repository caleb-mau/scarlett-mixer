import test from "node:test";
import assert from "node:assert/strict";
import {
  getState, mute, volume, route, recallScene, triggerPad, resolveGroup,
  ScarlettOfflineError
} from "../src/api.ts";

const sample = {
  version: 1,
  groups: ["Game", "Chat", "Sunday Service"],
  levels: { Game: 0.5, Chat: 1 },
  muted: ["Chat"],
  routes: { Game: "bus", Chat: "scarlett" },
  scenes: [{ id: "id123", name: "Sunday Service" }],
  pads: [{ index: 0, name: "Amen" }],
  scarlettConnected: true
};

test("read a valid Scarlett mixer status", async () => {
  const previous = globalThis.fetch;
  globalThis.fetch = async (url, opts) => {
    assert.equal(new URL(url).hostname, "127.0.0.1");
    assert.equal(opts.headers.Accept, "application/json");
    return new Response(JSON.stringify(sample), { status: 200 });
  };
  try { assert.deepEqual(await getState(), sample); } finally { globalThis.fetch = previous; }
});
test("group lookup is case insensitive", () => {
  assert.equal(resolveGroup(sample, "sunday service"), "Sunday Service");
  assert.throws(() => resolveGroup(sample, "Unknown"), /existing/);
});
test("volume is clamped and only POSTs to localhost", async () => {
  const previous = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url, opts) => {
    calls.push([new URL(url), opts]);
    return new Response("OK", { status: 200 });
  };
  try {
    await volume("Game", 1.7);
    await mute("Chat", true);
    await route("Game", "bus");
    await recallScene("Sunday Service");
    await triggerPad(0);
    assert.equal(calls.length, 5);
    assert.deepEqual(calls.map(x => x[0].pathname),
      ["/channel/game/volume", "/channel/chat/mute", "/route/game",
       "/scene/name", "/pad/0"]);
    assert.equal(calls[0][0].searchParams.get("value"), "1");
    assert.equal(calls[1][0].searchParams.get("value"), "1");
    assert.equal(calls[2][0].searchParams.get("destination"), "bus");
    assert.equal(calls[3][0].searchParams.get("name"), "Sunday Service");
    assert(calls.every(x => x[0].host === "127.0.0.1:17861" && x[1].method === "POST"));
    await assert.rejects(() => volume("Game", NaN), /Invalid/);
    await assert.rejects(() => triggerPad(-1), /Invalid/);
  } finally { globalThis.fetch = previous; }
});
test("offline requests do not report success", async () => {
  const previous = globalThis.fetch;
  globalThis.fetch = async () => { throw new Error("refused"); };
  try {
    await assert.rejects(() => getState(), ScarlettOfflineError);
    await assert.rejects(() => mute("Game", false), ScarlettOfflineError);
  } finally { globalThis.fetch = previous; }
});
