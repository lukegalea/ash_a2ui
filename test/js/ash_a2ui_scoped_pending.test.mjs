// 3.86: pending and outcomes are scoped to the call. Two row actions in
// flight at once do not settle one another: the first response clears only
// its own pending entry (and busy state), and a failed call writes its
// outcome under its own scope alone.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent, feedbackOf} from "./harness.mjs";
import {actionScope, feedback, outcomePath, pendingPath} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deepAll(root, selector, out = []) {
  for (const node of root.querySelectorAll?.(selector) ?? []) out.push(node);
  for (const node of root.querySelectorAll?.("*") ?? []) {
    if (node.shadowRoot) deepAll(node.shadowRoot, selector, out);
  }
  return out;
}

const closeRow = {
  label: "Close",
  action: "invoke",
  context: {action: "close", recordId: {"@path": "id"}},
};

async function mountTwoRows() {
  const hook = mountHook({catalogs: [mergedCatalog, admin], actionTimeoutMs: 5000});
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
            rowActions: [closeRow],
          },
        ],
        dataModel: {
          records: [
            {id: "r1", title: "One"},
            {id: "r2", title: "Two"},
          ],
          ui: {feedback: feedback()},
        },
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element};
}

const answer = (functionCallId, kind, message, extra = {}) => [
  {
    version: "1.0",
    updateDataModel: {
      surfaceId: "s1",
      path: "/ui/feedback",
      value: feedback(kind, message, {functionCallId, ...extra}),
    },
  },
  {
    version: "1.0",
    agentFunctionResponse: {functionCallId, value: {}},
  },
];

test("two row actions in flight settle one at a time", async () => {
  const {hook, element} = await mountTwoRows();

  const r1 = deepAll(element, "[data-a2ui-action='close'] button")[0];
  const r2 = deepAll(element, "[data-a2ui-action='close'] button")[1];
  r1.click();
  await settle();
  r2.click();
  await settle();

  const [first, second] = sent(hook).map((m) => m.callAgentFunction.functionCallId);
  const grid = deepAll(element, "ash-admin-data-grid")[0];
  const dataModel = hook.processor.getSurface("s1").dataModel;

  // Each call's pending entry sits under its own scope.
  const scopes = [
    actionScope("invoke", {action: "close", recordId: "r1"}),
    actionScope("invoke", {action: "close", recordId: "r2"}),
  ];
  assert.notEqual(scopes[0], scopes[1], "the two rows have different scopes");
  for (const [index, scope] of scopes.entries()) {
    const entry = dataModel.get(pendingPath(scope));
    assert.ok(entry && entry.call, `row ${index + 1}'s pending entry is present`);
    assert.equal(entry.action, "invoke");
    assert.equal(entry.recordId, `r${index + 1}`);
  }
  assert.ok(grid._amBusyRowAction, "a row is busy");

  // The first response clears only its own pending entry.
  hook.processMessages(answer(first, "success", "Closed"));
  await settle();

  assert.ok(dataModel.get(pendingPath(scopes[0])) == null,
    "the first call's pending entry is gone",
  );
  assert.ok(dataModel.get(pendingPath(scopes[1])), "the second call is still pending");
  assert.ok(grid._amBusyRowAction, "the second row's button is still busy");

  // The second response clears the rest.
  hook.processMessages(answer(second, "success", "Closed"));
  await settle();
  assert.ok(dataModel.get(pendingPath(scopes[1])) == null, "the second entry is gone");
  assert.equal(grid._amBusyRowAction, null, "nothing is busy");
});

test("a failed call writes its outcome under its own scope only", async () => {
  const {hook, element} = await mountTwoRows();

  const r1 = deepAll(element, "[data-a2ui-action='close'] button")[0];
  const r2 = deepAll(element, "[data-a2ui-action='close'] button")[1];
  r1.click();
  await settle();
  r2.click();
  await settle();

  const [first, second] = sent(hook).map((m) => m.callAgentFunction.functionCallId);
  const dataModel = hook.processor.getSurface("s1").dataModel;
  const scopes = [
    actionScope("invoke", {action: "close", recordId: "r1"}),
    actionScope("invoke", {action: "close", recordId: "r2"}),
  ];

  hook.processMessages(
    answer(first, "error", "That lane is closed.", {code: "VALIDATION_FAILED", recordId: "r1"}),
  );
  await settle();

  const outcome = dataModel.get(outcomePath(scopes[0]));
  assert.ok(outcome, "the failed call's outcome is present");
  assert.equal(outcome.kind, "error");
  assert.equal(outcome.code, "VALIDATION_FAILED");
  assert.equal(outcome.message, "That lane is closed.");
  assert.equal(outcome.recordId, "r1");
  assert.ok(dataModel.get(outcomePath(scopes[1])) == null, "the other row has no outcome");

  // The successful call writes no outcome.
  hook.processMessages(answer(second, "success", "Closed"));
  await settle();
  assert.ok(dataModel.get(outcomePath(scopes[1])) == null, "success writes no outcome");
});

test("a retried call starts without the error the last attempt ended with", async () => {
  const {hook, element} = await mountTwoRows();
  const dataModel = hook.processor.getSurface("s1").dataModel;
  const scope = actionScope("invoke", {action: "close", recordId: "r1"});

  deepAll(element, "[data-a2ui-action='close'] button")[0].click();
  await settle();
  hook.processMessages(
    answer(sent(hook)[0].callAgentFunction.functionCallId, "error", "That lane is closed.", {
      code: "VALIDATION_FAILED",
      recordId: "r1",
    }),
  );
  await settle();
  assert.ok(dataModel.get(outcomePath(scope)), "the first attempt's error is said");

  // Retried: the old error must not outlive the new attempt, or a success would still show it.
  deepAll(element, "[data-a2ui-action='close'] button")[0].click();
  await settle();
  assert.ok(dataModel.get(pendingPath(scope)), "the retry is out");
  assert.ok(dataModel.get(outcomePath(scope)) == null, "the old error is gone while it is");

  hook.processMessages(answer(sent(hook)[1].callAgentFunction.functionCallId, "success", "Closed"));
  await settle();
  assert.ok(dataModel.get(outcomePath(scope)) == null, "a success leaves nothing said");
  assert.ok(dataModel.get(pendingPath(scope)) == null, "and nothing pending");
});

test("a refresh that rewrites the whole model does not end the calls that are out", async () => {
  const {hook, element} = await mountTwoRows();
  const dataModel = hook.processor.getSurface("s1").dataModel;
  const scope = actionScope("invoke", {action: "close", recordId: "r1"});

  deepAll(element, "[data-a2ui-action='close'] button")[0].click();
  await settle();
  assert.ok(dataModel.get(pendingPath(scope)), "the call is out");

  // A PubSub push or a change of the address: the server's whole model has no /ui/pending.
  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/",
        value: {records: [{id: "r1", title: "One II"}, {id: "r2", title: "Two"}], ui: {feedback: feedback()}},
      },
    },
  ]);
  await settle();

  assert.equal(dataModel.get("/records")[0].title, "One II", "the refresh landed");
  assert.ok(dataModel.get(pendingPath(scope)), "the call that is out is still out");
  const button = deepAll(element, "[data-a2ui-action='close'] button")[0];
  assert.ok(button.disabled || button.getAttribute("aria-busy") === "true", "its button is still busy");
});
