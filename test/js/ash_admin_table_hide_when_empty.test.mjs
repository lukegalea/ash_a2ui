// `hide_when_empty`: a table's root children sit in a zero-or-one List over
// its `_rows_visible` sentinel. The stock catalogs draw the grid, its card
// header included, while the sentinel is on, and nothing once a re-read
// empties it; the grid comes back when rows do.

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

function deepText(root) {
  let text = root.textContent || "";
  for (const node of root.querySelectorAll("*")) if (node.shadowRoot) text += deepText(node.shadowRoot);
  return text;
}

const ON = [{id: "on"}];
const rows = [{id: "r1", title: "Checkup"}];

test("the gated grid draws with rows, leaves with none, and comes back", async () => {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["table_gate", "other"]},
          {
            id: "table_gate",
            component: "List",
            children: {componentId: "table_gate_body", path: "/_rows_visible"},
          },
          {id: "table_gate_body", component: "Column", children: ["data_grid"]},
          {
            id: "data_grid",
            component: "dataGrid",
            heading: "Visits",
            columns: [{label: "Title", path: "title"}],
            rows: {"@path": "/records"},
            rowId: "id",
          },
          {id: "other", component: "Text", text: "Always here"},
        ],
        dataModel: {records: rows, _rows_visible: ON, ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();

  const grid = () => deep(element, "ash-admin-data-grid");
  assert.ok(grid(), "the grid renders while the table has rows");
  assert.equal(grid().renderRoot.querySelector(".grid-heading-title").textContent.trim(), "Visits");
  assert.ok(grid().renderRoot.querySelector('tr[data-a2ui-row-id="r1"]'), "its rows render");

  const update = (path, value) =>
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);

  update("/records", []);
  update("/_rows_visible", []);
  await settle();
  assert.equal(grid(), null, "the grid and its heading leave with the rows");
  assert.match(deepText(element), /Always here/, "the rest of the surface stays");

  update("/records", rows);
  update("/_rows_visible", ON);
  await settle();
  assert.ok(grid(), "the grid comes back with rows");
  assert.ok(grid().renderRoot.querySelector('tr[data-a2ui-row-id="r1"]'));
});
