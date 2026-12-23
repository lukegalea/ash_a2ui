// 3.86: optimism is an overlay keyed by the call. Dispatching an
// `optimistic` row action writes the overlay into the call's pending
// entry at once: a `remove` takes the row out of its list; a `set` moves
// a copy of the row into the lane whose section value is the typed
// prompt field's value, marked data-a2ui-overlay. The answer replaces
// the entry (the rows return); a failure restores and shows the outcome
// beside the row. A draft typed in between is untouched.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback, pendingPath} from "../../priv/js/ash_a2ui_protocol.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deepAll(root, selector, out = []) {
  for (const node of root.querySelectorAll?.(selector) ?? []) out.push(node);
  for (const node of root.querySelectorAll?.("*") ?? []) {
    if (node.shadowRoot) deepAll(node.shadowRoot, selector, out);
  }
  return out;
}

const moveAction = {
  label: "Move",
  action: "invoke",
  context: {action: "move_ticket", recordId: {"@path": "id"}},
  optimistic: {kind: "remove"},
};

async function mountBoard(rows) {
  const hook = mountHook({catalogs: [mergedCatalog, admin], actionTimeoutMs: 5_000});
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
            rowActions: [moveAction],
          },
        ],
        dataModel: {records: rows, ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element, dataModel: hook.processor.getSurface("s1").dataModel};
}

const button = (element) => deepAll(element, "[data-a2ui-action='move_ticket'] button")[0];

test("a remove overlay hides the row the moment it dispatches, and the answer brings it back", async () => {
  const rows = [
    {id: "t1", title: "Alpha"},
    {id: "t2", title: "Beta"},
  ];
  const {hook, element, dataModel} = await mountBoard(rows);

  button(element).click();
  await settle();

  const grid = deepAll(element, "ash-admin-data-grid")[0];
  const shown = grid.displayedRows(rows).map((row) => row.id);
  assert.deepEqual(shown, ["t2"], "the dispatched row is hidden at once");

  const call = sent(hook)[0].callAgentFunction;
  const entry = dataModel.get(pendingPath(`invoke|move_ticket|t1`));
  assert.ok(entry, "the pending entry carries the overlay");
  assert.equal(entry.overlay.kind, "remove");
  assert.equal(entry.overlay.recordId, "t1");
  assert.equal(entry.action, "invoke");

  // The answer replaces the overlay: the rows return to what the server says.
  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/records",
        value: [{id: "t2", title: "Beta"}],
      },
    },
    {version: "1.0", agentFunctionResponse: {functionCallId: call.functionCallId, value: {}}},
  ]);
  await settle();

  assert.ok(dataModel.get(pendingPath(`invoke|move_ticket|t1`)) == null);
  const shownAfter = grid.displayedRows([{id: "t2", title: "Beta"}]).map((row) => row.id);
  assert.deepEqual(shownAfter, ["t2"]);
});

test("a failure restores the row and writes the outcome under the call's scope", async () => {
  const rows = [
    {id: "t1", title: "Alpha"},
    {id: "t2", title: "Beta"},
  ];
  const {hook, element, dataModel} = await mountBoard(rows);

  button(element).click();
  await settle();

  const call = sent(hook)[0].callAgentFunction;
  const grid = deepAll(element, "ash-admin-data-grid")[0];
  assert.deepEqual(
    grid.displayedRows(rows).map((row) => row.id),
    ["t2"],
  );

  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/ui/feedback",
        value: feedback("error", "That lane is closed.", {
          functionCallId: call.functionCallId,
          code: "VALIDATION_FAILED",
        }),
      },
    },
    {version: "1.0", agentFunctionResponse: {functionCallId: call.functionCallId, value: {}}},
  ]);
  await settle();

  // The overlay is gone (the entry cleared), so the row shows again...
  assert.ok(dataModel.get(pendingPath(`invoke|move_ticket|t1`)) == null);
  assert.deepEqual(
    grid.displayedRows(rows).map((row) => row.id),
    ["t1", "t2"],
  );

  // ...and the outcome alert names the row.
  const alert = deepAll(element, ".am-row-outcome")[0];
  assert.ok(alert, "the outcome alert is beside the row");
  assert.match(alert.textContent, /That lane is closed/);
});

test("a draft typed over an optimistic overlay is untouched by it", async () => {
  const rows = [{id: "t1", title: "Alpha"}];
  const {element, dataModel} = await mountBoard(rows);

  button(element).click();
  await settle();

  // A value a person typed into an editable cell of another row lives in
  // /ui/edits — the overlay never touches it.
  dataModel.set("/ui/edits", {t2: {title: "Beta, corrected"}});

  const grid = deepAll(element, "ash-admin-data-grid")[0];
  grid.displayedRows(rows);
  assert.deepEqual(dataModel.get("/ui/edits"), {t2: {title: "Beta, corrected"}});
});
