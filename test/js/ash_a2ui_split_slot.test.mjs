// 3.86: a layout column with `preset: retained_inspector` is a slot. Its
// box is reserved and its children stay mounted in every state; a row that
// opened its own record (the grid's ash-a2ui:slot-open, raised before the
// context_select dispatches) shows the row's title over the skeleton bars
// while the read is in flight, and the slot is `ready` when the context's
// value lands.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

const SLOT_COLUMNS = [
  {id: "layout_review_list", name: "list", label: "List", weight: 2, min: 0, expanded: true, collapse: false, childIds: ["list_text"]},
  {
    id: "layout_review_detail",
    name: "detail",
    label: "Detail",
    weight: 1,
    min: 280,
    expanded: false,
    collapse: false,
    preset: "retained_inspector",
    context: "ticket",
    childIds: ["detail_text"],
  },
];

function surfaceMessages() {
  return [
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["layout_review"]},
          {
            id: "layout_review",
            component: "splitView",
            columns: SLOT_COLUMNS,
            children: ["list_text", "detail_text"],
          },
          {id: "list_text", component: "Text", text: "list section"},
          {id: "detail_text", component: "Text", text: "detail section"},
        ],
        dataModel: {
          context: {ticket: {value: ""}},
          ui: {feedback: feedback()},
        },
      },
    },
  ];
}

async function mountSplit() {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages(surfaceMessages());
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const split = deep(element, "ash-admin-split-view");
  assert.ok(split, "the split view renders");
  Object.defineProperty(split, "clientWidth", {value: 1024, configurable: true});
  split.remode();
  await settle();
  return {hook, element, split, dataModel: hook.processor.getSurface("s1").dataModel};
}

function deep(root, selector) {
  const found = root.querySelector(selector);
  if (found) return found;
  for (const node of root.querySelectorAll("*")) {
    const inner = node.shadowRoot && deep(node.shadowRoot, selector);
    if (inner) return inner;
  }
  return null;
}

const pane = (split, name) => split.renderRoot.querySelector(`section[data-a2ui-tabpanel="${name}"]`);

test("a slot starts empty with its children mounted and its box reserved", async () => {
  const {split} = await mountSplit();
  const slot = pane(split, "detail");

  assert.equal(slot.getAttribute("data-slot"), "detail");
  assert.equal(slot.getAttribute("data-slot-state"), "empty");
  assert.match(slot.textContent, /detail section/, "the children are mounted while empty");
  assert.equal(slot.querySelector(".am-slot-header"), null, "nothing loading: no header");
});

test("a slot-open while the read is in flight shows loading with the row's title", async () => {
  const {split, dataModel} = await mountSplit();
  const slot = pane(split, "detail");

  split.dispatchEvent(
    new CustomEvent("ash-a2ui:slot-open", {
      detail: {context: "ticket", recordId: "t9", title: "Fix the roof"},
    }),
  );
  await settle();
  assert.equal(slot.getAttribute("data-slot-state"), "empty", "nothing pending yet: not loading");

  dataModel.set("/ui/pending", {
    [encodeURIComponent("context_select|ticket|t9")]: {
      call: "fc_1",
      action: "context_select",
      recordId: "t9",
      startedAt: Date.now(),
    },
  });
  await settle();

  assert.equal(slot.getAttribute("data-slot-state"), "loading");
  assert.match(slot.textContent, /Fix the roof/, "the row's title is in the header");
  const children = slot.querySelector(".am-slot-children");
  assert.equal(children.getAttribute("aria-busy"), "true");
  assert.match(children.getAttribute("style") || "", /visibility: hidden/);
  assert.match(slot.textContent, /detail section/, "the children stay mounted while loading");
  assert.ok(slot.querySelector("header"), "the loading header is drawn");

  // The answer lands: the pending entry goes, the context value is in.
  dataModel.set("/ui/pending", null);
  dataModel.set("/context", {ticket: {value: "t9"}});
  await settle();

  assert.equal(slot.getAttribute("data-slot-state"), "ready");
  assert.equal(slot.querySelector(".am-slot-header"), null);
  assert.equal(children.getAttribute("aria-busy"), "false");
});

test("a context value with nothing pending is ready", async () => {
  const {dataModel, split} = await mountSplit();
  dataModel.set("/context", {ticket: {value: "t2"}});
  await settle();
  assert.equal(pane(split, "detail").getAttribute("data-slot-state"), "ready");
});
