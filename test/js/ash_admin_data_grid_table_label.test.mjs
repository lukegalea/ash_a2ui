// Admin catalog 3.97: a dataGrid's label may be a binding. A query whose
// presets name the table (`table_label`) binds the label to the query
// state's tableLabel, so the table's accessible name follows the selected
// preset. A literal label is drawn as before.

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

async function mountGrid(label, query = {}) {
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
            label,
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

test("a literal label names the table, as before", async () => {
  const {grid} = await mountGrid("Orders");
  assert.equal(tableName(grid), "Orders");
});

test("a label bound to tableLabel names the table after the selected preset", async () => {
  const {grid} = await mountGrid({"@path": "/query/tableLabel"}, {preset: "open", tableLabel: "Open orders"});
  assert.equal(tableName(grid), "Open orders");
});

test("the name follows tableLabel when the preset changes", async () => {
  const {hook, grid} = await mountGrid({"@path": "/query/tableLabel"}, {preset: "open", tableLabel: "Open orders"});

  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/query",
        value: {preset: "archived", tableLabel: "Archived orders"},
      },
    },
  ]);
  await settle();

  assert.equal(tableName(grid), "Archived orders");
});
