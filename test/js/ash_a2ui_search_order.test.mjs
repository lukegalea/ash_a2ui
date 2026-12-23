// 3.86: searches answer out of order. A search the person has superseded
// settles (its response lands) but never writes its rows back: the surface
// keeps the newest search's values.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

async function mountTable() {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["grid"]},
          {
            id: "grid",
            component: "dataGrid",
            columns: [{label: "Title", path: "title"}],
            rows: {"@path": "/records"},
            rowId: "id",
            rowActions: [],
          },
        ],
        dataModel: {records: [{id: "r1", title: "Alpha"}], ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element};
}

const search = (words) => ({
  name: "query",
  context: {component: "grid", query: {search: words}},
});

test("a superseded search settles but never writes its rows", async () => {
  const {hook} = await mountTable();

  hook.runAshAction(search("a"), {surface: {id: "s1"}});
  await settle();
  hook.runAshAction(search("ab"), {surface: {id: "s1"}});
  await settle();

  const calls = sent(hook).map((m) => m.callAgentFunction);
  assert.equal(calls.length, 2, "two search calls went out");
  const [older, newer] = calls.map((c) => c.functionCallId);
  assert.notEqual(older, newer);

  // The answers arrive in reverse: the newer search's rows first.
  hook.processor.getSurface("s1").dataModel.set("/ui/feedback", feedback());
  const newerRows = [
    {
      version: "1.0",
      updateDataModel: {surfaceId: "s1", path: "/records", value: [{id: "n1", title: "Alpine"}]},
    },
    {version: "1.0", agentFunctionResponse: {functionCallId: newer, value: {}}},
  ];
  hook.processMessages(newerRows);
  await settle();

  const model = hook.processor.getSurface("s1").dataModel;
  assert.deepEqual(model.get("/records"), [{id: "n1", title: "Alpine"}], "the newer rows landed");

  // The older answer lands afterwards: it settles, and writes nothing.
  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/records",
        value: [{id: "o1", title: "A"}],
      },
    },
    {version: "1.0", agentFunctionResponse: {functionCallId: older, value: {}}},
  ]);
  await settle();

  assert.deepEqual(
    model.get("/records"),
    [{id: "n1", title: "Alpine"}],
    "the stale answer's rows never landed",
  );
  assert.equal(hook.pendingCalls.size, 0, "both calls settled");
});
