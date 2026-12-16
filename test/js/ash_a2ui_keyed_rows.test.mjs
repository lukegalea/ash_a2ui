// 3.86: dataGrid rows and cards are keyed by row identity — a refresh that
// leaves a row where it was keeps its element (and its focus), also when
// other rows change or a row is inserted above them.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

const rowsOf = (records) => ({records, ui: {feedback: feedback()}});

async function mountGrid() {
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
            columns: [{label: "Name", path: "name"}],
            rows: {"@path": "/records"},
            rowId: "id",
            rowActions: [],
          },
        ],
        dataModel: rowsOf([
          {id: "r1", name: "Alpha"},
          {id: "r2", name: "Beta"},
          {id: "r3", name: "Gamma"},
        ]),
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const grid = element.querySelector("ash-admin-data-grid") || deep(element, "ash-admin-data-grid");
  assert.ok(grid, "the grid renders");
  return {hook, element, grid};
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

const row = (grid, id) => grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"]`);

test("a refresh that changes one row keeps every row's element", async () => {
  const {hook, grid} = await mountGrid();
  const before = {r1: row(grid, "r1"), r2: row(grid, "r2"), r3: row(grid, "r3")};
  for (const [id, el] of Object.entries(before)) assert.ok(el, `${id} rendered`);

  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/records",
        value: [
          {id: "r1", name: "Alpha II"},
          {id: "r2", name: "Beta"},
          {id: "r3", name: "Gamma"},
        ],
      },
    },
  ]);
  await settle();

  const after = {r1: row(grid, "r1"), r2: row(grid, "r2"), r3: row(grid, "r3")};
  // Untouched rows are the same element objects, moved for nothing.
  assert.equal(after.r2, before.r2, "row 2 is the same element");
  assert.equal(after.r3, before.r3, "row 3 is the same element");
  // The changed row is also the same element, with the new text.
  assert.equal(after.r1, before.r1, "row 1 is the same element");
  assert.ok(after.r1.textContent.includes("Alpha II"), "row 1 shows the new name");
});

test("a refresh that inserts a row moves the rows, and none are recreated", async () => {
  const {hook, grid} = await mountGrid();
  const before = {r1: row(grid, "r1"), r2: row(grid, "r2"), r3: row(grid, "r3")};

  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/records",
        value: [
          {id: "r0", name: "Zero"},
          {id: "r1", name: "Alpha"},
          {id: "r2", name: "Beta"},
          {id: "r3", name: "Gamma"},
        ],
      },
    },
  ]);
  await settle();

  for (const [id, el] of Object.entries(before)) {
    assert.equal(row(grid, id), el, `${id} survived the insert`);
  }
  assert.ok(row(grid, "r0"), "the new row renders");
});
