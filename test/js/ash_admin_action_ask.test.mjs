// 3.106: a row's action, a column's field action and a card's field action
// that ask first, in the words their record carries (`ask`, ash_admin_ask.js),
// drawn as a link (`style: "link"`); and an entityPage whose gated section and
// nav entry follow their gates (`sectionGates`, a nav item's `gates`).

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";
import {askTexts} from "../../priv/js/ash_admin_ask.js";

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

const ask = {path: "_ask_remind", confirmLabel: "Send reminder", cancelLabel: "Cancel"};

const rows = [
  {
    id: "r1",
    name: "Tom Becker",
    when: "Sent Oct 12",
    _action_when: true,
    _ask_remind: {title: "Send a reminder to Tom Becker now?", body: "Tom Becker (ClearView) will get a reminder email now."},
  },
  {id: "r2", name: "Marcus Chen", when: "Signed Oct 16", _action_when: false, _ask_remind: {title: "Send a reminder to Marcus Chen now?"}},
];

const cellAction = {
  label: "Send reminder now",
  icon: "send",
  action: "field_action",
  ask,
  style: "link",
  context: {component: "signers", field: "when", recordId: {"@path": "id"}},
};

const rowAction = {
  label: "Close",
  action: "invoke",
  ask: {path: "_ask_close", confirmLabel: "Close it", cancelLabel: "Keep it"},
  style: "link",
  context: {action: "close", component: "table", recordId: {"@path": "id"}},
};

async function mount(components, dataModel) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {version: "1.0", createSurface: {surfaceId: "s1", catalogId: admin.id, components, dataModel: {ui: {feedback: feedback()}, ...dataModel}}},
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element};
}

async function mountGrid() {
  const {hook, element} = await mount(
    [
      {id: "root", component: "Column", children: ["grid"]},
      {
        id: "grid",
        component: "dataGrid",
        columns: [
          {label: "Signer", path: "name"},
          {label: "When", path: "when", action: cellAction, actionVisible: {path: "_action_when"}},
        ],
        rows: {"@path": "/records"},
        rowId: "id",
        rowActions: [rowAction],
      },
    ],
    {records: rows.map((row) => ({...row, _ask_close: {title: `Close ${row.name}?`}}))},
  );
  const grid = deep(element, "ash-admin-data-grid");
  assert.ok(grid, "the grid renders");
  return {hook, grid};
}

const calls = (hook) => sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
const tableRow = (grid, id) => grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"]`);
const dialog = (host) => host.renderRoot.querySelector("ash-admin-confirm-dialog");

async function choose(confirm, which) {
  await settle();
  const buttons = [...confirm.renderRoot.querySelectorAll(".dialog-actions button")];
  buttons[which === "confirm" ? buttons.length - 1 : 0].click();
  await settle();
}

test("askTexts reads the record's words, and falls back on the label", () => {
  const read = (path) => ({_ask_remind: {title: "Go?", body: "Now."}})[path];
  assert.deepEqual(askTexts(ask, read, "Send"), {title: "Go?", body: "Now.", confirmLabel: "Send reminder", cancelLabel: "Cancel"});
  assert.deepEqual(askTexts({path: "_missing"}, read, "Send"), {title: "Send", body: "", confirmLabel: "Send", cancelLabel: "Cancel"});
  assert.equal(askTexts(undefined, read, "Send"), null);
});

test("a column's field action drawn as a link: no icon, the link class, on its own line", async () => {
  const {grid} = await mountGrid();
  const holder = tableRow(grid, "r1").querySelector("[data-a2ui-action='field_action']");
  assert.equal(holder.getAttribute("data-style"), "link");
  const button = holder.querySelector("button");
  assert.ok(button.classList.contains("am-btn-link"));
  assert.equal(button.querySelector("svg"), null);
  assert.equal(button.textContent.trim(), "Send reminder now");
});

test("a column's field action asks in the row's words; cancel sends nothing, confirm sends it", async () => {
  const {hook, grid} = await mountGrid();
  tableRow(grid, "r1").querySelector("[data-a2ui-action='field_action'] button").click();
  await settle();

  const confirm = dialog(grid);
  assert.ok(confirm, "the dialog opens");
  assert.equal(confirm.title, "Send a reminder to Tom Becker now?");
  assert.equal(confirm.body, "Tom Becker (ClearView) will get a reminder email now.");
  assert.equal(confirm.confirmLabel, "Send reminder");
  assert.equal(confirm.destructive, false);
  assert.equal(calls(hook).find((args) => args.name === "field_action"), undefined);

  await choose(confirm, "cancel");
  assert.equal(dialog(grid), null);
  assert.equal(calls(hook).find((args) => args.name === "field_action"), undefined);

  tableRow(grid, "r1").querySelector("[data-a2ui-action='field_action'] button").click();
  await choose(dialog(grid), "confirm");
  const call = calls(hook).find((args) => args.name === "field_action");
  assert.ok(call, "the field action was sent");
  assert.equal(call.context.recordId, "r1");
  assert.equal(call.context.field, "when");
});

test("a row action asks in the row's words, and its button is a link", async () => {
  const {hook, grid} = await mountGrid();
  const button = tableRow(grid, "r2").querySelector("[data-a2ui-action='close'] button");
  assert.ok(button.classList.contains("am-btn-link"));
  button.click();
  await settle();

  const confirm = dialog(grid);
  assert.equal(confirm.title, "Close Marcus Chen?");
  assert.equal(confirm.confirmLabel, "Close it");
  assert.equal(confirm.cancelLabel, "Keep it");

  await choose(confirm, "confirm");
  const call = calls(hook).find((args) => args.name === "invoke");
  assert.equal(call.context.action, "close");
  assert.equal(call.context.recordId, "r2");
});

test("a card's field action asks in its record's words", async () => {
  const {hook, element} = await mount(
    [
      {id: "root", component: "Column", children: ["card"]},
      {
        id: "card",
        component: "fieldDisplay",
        label: "When",
        value: {"@path": "/detail/signer/when"},
        action: {...cellAction, ask: {...ask, path: "/detail/signer/_ask_remind"}, context: {component: "signer", field: "when", recordId: {"@path": "/detail/signer/id"}}},
        actionVisible: {"@path": "/detail/signer/_action_when"},
      },
    ],
    {detail: {signer: rows[0]}},
  );
  const display = deep(element, "ash-admin-field-display");
  const holder = display.renderRoot.querySelector("[data-a2ui-action='field_action']");
  assert.equal(holder.getAttribute("data-style"), "link");
  holder.querySelector("button").click();
  await settle();

  const confirm = dialog(display);
  assert.equal(confirm.title, "Send a reminder to Tom Becker now?");
  // the card is rewritten while the dialog is open: it still sends for the record it asked about
  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path: "/detail/signer", value: rows[1]}}]);
  await settle();
  await choose(confirm, "confirm");

  const call = calls(hook).find((args) => args.name === "field_action");
  assert.equal(call.context.recordId, "r1");
});

async function mountPage(open) {
  const {hook, element} = await mount(
    [
      {
        id: "root",
        component: "entityPage",
        title: "Dossier",
        children: ["section_facts", "section_signers"],
        sectionGates: {section_signers: ["/_rows_visible", "/detail/request/_record_shown"]},
        nav: {
          label: "Sections",
          items: [
            {label: "Facts", anchor: "facts", target: "section_facts"},
            {label: "Signers", anchor: "signers", target: "section_signers", gates: ["/_rows_visible", "/detail/request/_record_shown"]},
          ],
        },
      },
      {id: "section_facts", component: "Column", children: ["facts_text"]},
      {id: "facts_text", component: "Text", text: "Facts"},
      {id: "section_signers", component: "Column", children: ["signers_text"]},
      {id: "signers_text", component: "Text", text: "Signers"},
    ],
    {_rows_visible: open ? [{id: "visible"}] : [], detail: {request: {}}},
  );
  const page = deep(element, "ash-admin-entity-page");
  assert.ok(page, "the page renders");
  return {hook, page};
}

const write = (hook, path, value) => hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);
const bodyText = (page) => page.renderRoot.querySelector(".page-body").textContent;
const entry = (page, index) => page.renderRoot.querySelector(`[data-a2ui-nav-item="${index}"]`);

test("a section whose gates are all closed is left out, and so is its nav entry", async () => {
  const {hook, page} = await mountPage(false);
  assert.equal(page.renderRoot.querySelector(".page-body").children.length, 1);
  assert.equal(entry(page, 0).hidden, false);
  assert.equal(entry(page, 1).hidden, true);

  // one gate opening is enough
  write(hook, "/detail/request", {id: "q1", _record_shown: [{id: "shown"}]});
  await settle();
  assert.equal(page.renderRoot.querySelector(".page-body").children.length, 2);
  assert.equal(entry(page, 1).hidden, false);

  write(hook, "/detail/request", {});
  await settle();
  assert.equal(page.renderRoot.querySelector(".page-body").children.length, 1);
  assert.equal(entry(page, 1).hidden, true);
  assert.ok(bodyText(page) !== undefined);
});

test("a section with an open gate is drawn with its entry", async () => {
  const {page} = await mountPage(true);
  assert.equal(page.renderRoot.querySelector(".page-body").children.length, 2);
  assert.equal(entry(page, 1).hidden, false);
});
