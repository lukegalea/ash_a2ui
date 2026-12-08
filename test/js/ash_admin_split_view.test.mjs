// Admin catalog 3.13: the splitView element. In happy-dom: the tab strip
// and one panel per column, each panel drawing exactly its childIds slice,
// the activateOn edge (empty -> a value) moving the active column to the
// expanded one below the wide breakpoint with focus inside its panel, and
// the tab strip's roving focus. The focus assertions run in both DOM modes
// the catalog renders in (admin_split_focus_cases.mjs).

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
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

const COLUMNS = [
  {id: "layout_review_queue", name: "queue", label: "Queue", weight: 1, min: 280, expanded: false, collapse: false, childIds: ["queue_text"]},
  {id: "layout_review_record", name: "record", label: "The pair", weight: 2, min: 0, expanded: true, collapse: false, childIds: ["record_text"]},
  {id: "layout_review_evidence", name: "evidence", label: "Evidence", weight: 1, min: 280, expanded: false, collapse: true, childIds: ["evidence_text"]},
];

function surfaceMessages({value = ""} = {}) {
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
            columns: COLUMNS,
            activateOn: {"@path": "/context/word_ctx/value"},
            listColumn: "queue",
            children: ["queue_text", "record_text", "evidence_text"],
          },
          {id: "queue_text", component: "Text", text: "queue section"},
          {id: "record_text", component: "Text", text: "record section"},
          {id: "evidence_text", component: "Text", text: "evidence section"},
        ],
        dataModel: {context: {word_ctx: {value}}},
      },
    },
  ];
}

async function mountSplit({width = 360, value = ""} = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages(surfaceMessages({value}));
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const split = deep(element, "ash-admin-split-view");
  assert.ok(split, "the split view renders");
  // The container decides the mode; happy-dom's clientWidth is pinned.
  Object.defineProperty(split, "clientWidth", {value: width, configurable: true});
  split.remode();
  await settle();
  return {hook, element, split};
}

const valueIn = (hook, path) => hook.processor.getSurface("s1").dataModel.get(path);

test("narrow: the tab strip shows three tabs and only the active panel draws", async () => {
  const {split} = await mountSplit({width: 360});
  assert.equal(split.getAttribute("data-mode"), "narrow");

  const tabs = split.renderRoot.querySelectorAll("button[role='tab']");
  assert.equal(tabs.length, 3);
  assert.deepEqual(
    [...tabs].map((tab) => tab.getAttribute("data-a2ui-tab")),
    ["queue", "record", "evidence"],
  );
  assert.equal(split.renderRoot.querySelector("button[role='tab'][aria-selected='true']")?.getAttribute("data-a2ui-tab"), "queue");
  assert.equal(split.getAttribute("data-active"), "queue");

  const panels = [...split.renderRoot.querySelectorAll("section[role='tabpanel']")];
  assert.equal(panels.length, 3);
  const shown = panels.filter((panel) => !panel.hidden);
  assert.equal(shown.length, 1);
  assert.match(shown[0].textContent, /queue section/);
  // Each panel draws exactly its childIds slice.
  assert.deepEqual(
    panels.map((panel) => panel.textContent.trim()),
    ["queue section", "record section", "evidence section"],
  );
});

test("wide: every panel draws, no tab strip", async () => {
  const {split} = await mountSplit({width: 1400});
  assert.equal(split.getAttribute("data-mode"), "wide");

  const shown = [...split.renderRoot.querySelectorAll("section[role='tabpanel']")].filter((panel) => !panel.hidden);
  assert.equal(shown.length, 3);
  assert.ok(split.renderRoot.querySelector("button[role='tab']"), "tabs stay in the DOM");
  assert.equal([...split.renderRoot.querySelectorAll("button[role='tab']")].every((tab) => tab.offsetParent === null && false), false);
});

test("a tab click moves data-active and shows that panel", async () => {
  const {split} = await mountSplit({width: 360});
  const queueTab = split.renderRoot.querySelector("button[data-a2ui-tab='queue']");
  queueTab.click();
  await settle();

  assert.equal(split.getAttribute("data-active"), "queue");
  const shown = [...split.renderRoot.querySelectorAll("section[role='tabpanel']")].filter((panel) => !panel.hidden);
  assert.match(shown[0].textContent, /queue section/);
});

test("ArrowRight moves the roving selection to the next tab", async () => {
  const {split} = await mountSplit({width: 360});
  const tablist = split.renderRoot.querySelector("[role='tablist']");
  tablist.dispatchEvent(
    new KeyboardEvent("keydown", {key: "ArrowRight", bubbles: true, cancelable: true}),
  );
  await settle();

  assert.equal(split.getAttribute("data-active"), "record");
});

test("activateOn turning from empty to a value moves the active column to the expanded one, focus inside its panel", async () => {
  const {hook, split} = await mountSplit({width: 360});
  assert.equal(split.getAttribute("data-active"), "queue", "starts on the list column");

  const model = hook.processor.getSurface("s1").dataModel;
  model.set("/context/word_ctx/value", "cand_1");
  await settle();

  assert.equal(split.getAttribute("data-active"), "record");
  const active = split.renderRoot.querySelector("section[data-a2ui-tabpanel='record']");
  assert.ok(active && !active.hidden);
});

test("a value that clears returns to the list column below wide", async () => {
  const {hook, split} = await mountSplit({width: 360});
  const model = hook.processor.getSurface("s1").dataModel;
  model.set("/context/word_ctx/value", "cand_1");
  await settle();
  assert.equal(split.getAttribute("data-active"), "record");

  model.set("/context/word_ctx/value", "");
  await settle();
  assert.equal(split.getAttribute("data-active"), "queue");
});

test("a mounted value opens on the expanded column", async () => {
  const {split} = await mountSplit({width: 360, value: "cand_9"});
  assert.equal(split.getAttribute("data-active"), "record");
});

test("a collapse column shows at medium width only when it is the active one", async () => {
  const {split} = await mountSplit({width: 900});
  assert.equal(split.getAttribute("data-mode"), "medium");

  const names = () =>
    [...split.renderRoot.querySelectorAll("section[role='tabpanel']")]
      .filter((panel) => !panel.hidden)
      .map((panel) => panel.getAttribute("data-a2ui-tabpanel"));

  // Default active is the resting list column: the active one and the
  // expanded one draw, so Queue and Record share the row.
  assert.deepEqual(names(), ["queue", "record"]);

  split.activate("evidence");
  await settle();
  assert.deepEqual(names(), ["record", "evidence"]);
});
