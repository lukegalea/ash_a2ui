// Admin catalog 3.35: a table's primary action button with an icon beside
// its label. rowClick's icon (a cell icon name) and iconPosition (leading
// or trailing) draw the icon before or after the label in the inline
// button; the label stays the button's name and the envelope is unchanged.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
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

const rowClick = {
  label: "Select",
  action: "select_context",
  context: {context: "template", recordId: {"@path": "id"}, component: "templates"},
  inline: true,
};

async function mountGrid(click, rows = [{id: "r1", title: "One"}]) {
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
            rowActions: [],
            rowClick: click,
          },
        ],
        dataModel: {rows, ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const grid = deep(element, "ash-admin-data-grid");
  assert.ok(grid, "the grid renders");
  const button = grid.renderRoot.querySelector('tr[data-a2ui-row-id="r1"] [data-a2ui-primary-action] button');
  assert.ok(button, "the inline button is drawn");
  return {hook, button, grid};
}

test("a trailing icon is drawn after the label, decorative", async () => {
  const {hook, button} = await mountGrid({...rowClick, icon: "chevron_right", iconPosition: "trailing"});
  const icon = button.querySelector("svg.am-btn-icon");
  assert.ok(icon, "the icon is drawn");
  assert.equal(icon.getAttribute("data-position"), "trailing");
  assert.equal(icon.getAttribute("aria-hidden"), "true");
  assert.equal(button.lastElementChild, icon, "after the label");
  assert.equal(button.textContent.trim(), "Select");

  button.click();
  await settle();
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "select_context");
  assert.equal(call.context.recordId, "r1");
});

test("a leading icon is drawn before the label", async () => {
  const {button} = await mountGrid({...rowClick, icon: "chevron_right", iconPosition: "leading"});
  const icon = button.querySelector("svg.am-btn-icon");
  assert.equal(icon.getAttribute("data-position"), "leading");
  assert.equal(button.firstElementChild, icon, "before the label");
});

test("no icon, or a name the renderer does not know, draws the label alone", async () => {
  for (const click of [rowClick, {...rowClick, icon: "rocket", iconPosition: "trailing"}]) {
    const {button} = await mountGrid(click);
    assert.equal(button.querySelector("svg"), null);
    assert.equal(button.textContent.trim(), "Select");
  }
});

// 3.46: the icon per row, read off the row at iconPath ("" for none on that
// row); icon stays the default for a row without the key.
test("each row draws its own icon: the default, another, or none", async () => {
  const rows = [
    {id: "r1", title: "One", _primary_icon: "chevron_right"},
    {id: "r2", title: "Two", _primary_icon: "check"},
    {id: "r3", title: "Three", _primary_icon: ""},
    {id: "r4", title: "Four"},
  ];
  const {grid} = await mountGrid({...rowClick, icon: "chevron_right", iconPosition: "trailing", iconPath: "_primary_icon"}, rows);
  const drawn = (id) => {
    const button = grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"] [data-a2ui-primary-action] button`);
    const icon = button.querySelector("svg.am-btn-icon");
    return icon ? `${icon.getAttribute("data-position")}:${icon.querySelector("path").getAttribute("d")}` : null;
  };
  const chevron = drawn("r1");
  assert.ok(chevron && chevron.startsWith("trailing:"));
  assert.ok(drawn("r2").startsWith("trailing:"));
  assert.notEqual(drawn("r2"), chevron, "another icon on that row");
  assert.equal(drawn("r3"), null, "no icon on that row");
  assert.equal(drawn("r4"), chevron, "the default without the key");
});
