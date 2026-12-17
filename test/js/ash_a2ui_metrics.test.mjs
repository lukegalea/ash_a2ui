// 3.86: instrumentation. The hook keeps a ring of the last 200 records and
// fires a bubbling `ash-a2ui:metrics` CustomEvent per record: `push` bytes
// per applied batch, `action` duration/outcome per settled call, and
// `remount` when a createSurface is applied for a surface the processor
// already held. The buffer is exposed as `el._ashA2uiMetrics`.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

const BOOT = [
  {
    version: "1.0",
    createSurface: {
      surfaceId: "s1",
      catalogId: admin.id,
      components: [{id: "root", component: "Column", children: []}],
      dataModel: {records: [], ui: {feedback: feedback()}},
    },
  },
];

test("a push, an action and a remount each leave a record and fire the event", async () => {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  const events = [];
  hook.el.addEventListener("ash-a2ui:metrics", (event) => events.push(event.detail));

  hook.processMessages(BOOT);
  await settle();
  assert.equal(hook.el._ashA2uiMetrics, hook.metrics, "the ring is on the container");

  const pushes = hook.metrics.filter((record) => record.kind === "push");
  assert.equal(pushes.length, 1);
  assert.equal(pushes[0].surfaceId, "s1");
  assert.ok(pushes[0].bytes > 0);
  assert.ok(events.some((event) => event.kind === "push"));

  // A remount: the same surface's createSurface arrives again — the
  // processor drops a deleteSurface in front of it.
  hook.processMessages(BOOT);
  await settle();
  const remounts = hook.metrics.filter((record) => record.kind === "remount");
  assert.equal(remounts.length, 1);
  assert.equal(remounts[0].surfaceId, "s1");

  // A settled action.
  hook.runAshAction({name: "query", context: {}}, {surface: {id: "s1"}});
  await settle();
  const call = sent(hook).at(-1).callAgentFunction.functionCallId;
  hook.processMessages([
    {version: "1.0", agentFunctionResponse: {functionCallId: call, value: {}}},
  ]);
  await settle();

  const actions = hook.metrics.filter((record) => record.kind === "action");
  assert.equal(actions.length, 1);
  assert.equal(actions[0].name, "query");
  assert.equal(actions[0].outcome, "ok");
  assert.ok(actions[0].durationMs >= 0);
  assert.ok(events.some((event) => event.kind === "action"));
});

test("the ring holds the last 200 records", async () => {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages(BOOT);
  await settle();

  for (let i = 0; i < 220; i++) hook.recordMetrics("push", {surfaceId: "s1", bytes: 1});

  assert.equal(hook.metrics.length, 200);
});
