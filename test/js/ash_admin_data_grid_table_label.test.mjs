// Admin catalog 3.97: presetLabel on dataGrid. A query whose presets name
// the table (`table_label`) binds presetLabel to the query state's
// tableLabel; the table (and a scrolling frame) is named by it when it has
// words, and by its literal label otherwise. A grid without it is named by
// label, as before.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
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

async function mountGrid(props, query = {}) {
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
            rows: {"@path": "/rows"},
            rowId: "id",
            ...props,
          },
        ],
        dataModel: {rows: [{id: "r1", title: "One"}], query, ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const grid = deep(element, "ash-admin-data-grid");
  assert.ok(grid, "the grid renders");
  return {hook, grid};
}

const tableName = (grid) => grid.renderRoot.querySelector("table.grid-table").getAttribute("aria-label");
const bound = {label: "Order", presetLabel: {"@path": "/query/tableLabel"}};

function choose(hook, preset, tableLabel) {
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/query", value: {preset, tableLabel}}},
  ]);
}

test("a grid without presetLabel is named by its label, as before", async () => {
  const {grid} = await mountGrid({label: "Orders"});
  assert.equal(tableName(grid), "Orders");
});

test("presetLabel names the table after the selected preset", async () => {
  const {grid} = await mountGrid(bound, {preset: "open", tableLabel: "Open orders"});
  assert.equal(tableName(grid), "Open orders");
});

test("the name follows tableLabel when the preset changes", async () => {
  const {hook, grid} = await mountGrid(bound, {preset: "open", tableLabel: "Open orders"});

  choose(hook, "archived", "Archived orders");
  await settle();

  assert.equal(tableName(grid), "Archived orders");
});

test("a preset without a name (an empty tableLabel) leaves the table its own label", async () => {
  const {hook, grid} = await mountGrid(bound, {preset: "open", tableLabel: ""});
  assert.equal(tableName(grid), "Order");

  choose(hook, "archived", "Archived orders");
  await settle();
  assert.equal(tableName(grid), "Archived orders");

  choose(hook, "open", "");
  await settle();
  assert.equal(tableName(grid), "Order");
});

test("a scrolling frame is named as its table is, and follows the preset", async () => {
  const {hook, grid} = await mountGrid(bound, {preset: "open", tableLabel: "Open orders"});
  const frame = grid.renderRoot.querySelector(".grid-frame");
  // happy-dom lays nothing out: pin a frame narrower than its table.
  Object.defineProperty(frame, "scrollWidth", {get: () => 1000, configurable: true});
  Object.defineProperty(frame, "clientWidth", {get: () => 100, configurable: true});
  grid.syncScrollStop();
  assert.equal(frame.getAttribute("aria-label"), "Open orders");
  assert.equal(frame.tabIndex, 0);

  // updated() refits on every render: no manual syncScrollStop here.
  choose(hook, "archived", "Archived orders");
  await settle();

  const now = grid.renderRoot.querySelector(".grid-frame");
  assert.equal(now.getAttribute("aria-label"), "Archived orders");
  assert.equal(now.getAttribute("aria-label"), tableName(grid));
});
