// The admin catalog's table interaction contract, on the stock dataGrid:
// roving row focus (1), checkbox and row click separation (2), the row's
// "More actions" menu (3), one filled button per row (4), focus handed to
// the next row when an action's row leaves the grid (5), the sticky header
// offset and the row-density token (6, 7), and a row left with no runnable
// action showing the server's reason (9). Row 8 is pinned by the existing
// suites (bootstrap skeleton, emptyState, /ui/feedback); row 10's bulk
// re-authorization is pinned by test/ash_a2ui/bulk/bulk_security_test.exs.

import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

const SOURCE = readFileSync(new URL("../../priv/js/ash_admin_catalog.js", import.meta.url), "utf8");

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

function deepActive() {
  let active = document.activeElement;
  for (;;) {
    const next = active?.shadowRoot?.activeElement;
    if (!next || next === active) return active;
    active = next;
  }
}

// Presses `key` on `target`, the way the browser delivers a keydown.
function press(key, target, {shiftKey = false} = {}) {
  const event = new KeyboardEvent("keydown", {key, shiftKey, bubbles: true, composed: true, cancelable: true});
  target.dispatchEvent(event);
  return event;
}

const rowClick = {
  label: "Open",
  action: "view_record",
  context: {recordId: {"@path": "id"}, component: "things"},
};

const invoke = (name) => ({
  label: name,
  action: "invoke",
  context: {action: name.toLowerCase(), recordId: {"@path": "id"}, component: "things"},
});

async function mountGrid({rows, rowActions = [], extraRowProps = {}, gridProps = {}} = {}) {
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
            rowActions,
            rowClick,
            ...extraRowProps,
            ...gridProps,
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
  return {hook, element, grid};
}

const tableRow = (grid, id) => grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"]`);
const actionButtons = (row) => [...row.querySelectorAll("[data-a2ui-action] button")];

const threeRows = [
  {id: "r1", title: "One"},
  {id: "r2", title: "Two"},
  {id: "r3", title: "Three"},
];

// --- contract row 1: roving focus -----------------------------------------

test("rows carry a roving tabindex: the first row is tabbable, the rest are not", async () => {
  const {grid} = await mountGrid({rows: threeRows});
  assert.equal(tableRow(grid, "r1").getAttribute("tabindex"), "0");
  assert.equal(tableRow(grid, "r2").getAttribute("tabindex"), "-1");
  assert.equal(tableRow(grid, "r3").getAttribute("tabindex"), "-1");
});

test("ArrowDown and ArrowUp move the focus ring row to row; Home and End to the ends", async () => {
  const {grid} = await mountGrid({rows: threeRows});
  const r1 = tableRow(grid, "r1");
  r1.focus();

  press("ArrowDown", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r2"), "ArrowDown moves to the next row");
  assert.equal(tableRow(grid, "r2").getAttribute("tabindex"), "0");
  assert.equal(tableRow(grid, "r1").getAttribute("tabindex"), "-1");

  press("ArrowDown", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r3"), "ArrowDown reaches the last row");
  press("ArrowDown", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r3"), "the last row does not wrap");

  press("ArrowUp", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r2"), "ArrowUp moves back");

  press("End", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r3"), "End reaches the last row");
  press("Home", deepActive());
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r1"), "Home reaches the first row");
});

test("Enter on a focused row runs the row's primary action", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows});
  tableRow(grid, "r2").focus();
  press("Enter", deepActive());
  await settle();

  const calls = sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
  const call = calls.find((args) => args.name === "view_record");
  assert.ok(call, "the row's primary action was sent");
  assert.equal(call.context.recordId, "r2");
});

// --- contract row 2: one gesture, one target -------------------------------

test("a click on a row runs the row's primary action; a click on the row's checkbox control never does", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows});
  tableRow(grid, "r1").dispatchEvent(new MouseEvent("click", {bubbles: true, composed: true}));
  await settle();
  let calls = sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
  assert.equal(calls.filter((args) => args.name === "view_record").length, 1, "the row click ran once");

  // A checkbox input inside the row (the bulk-selection control the bulk
  // composition draws) is the row click's guard: the input's gesture
  // toggles selection only, never the row's primary action.
  const input = document.createElement("input");
  input.type = "checkbox";
  tableRow(grid, "r1").querySelector("th, td").appendChild(input);
  input.click();
  await settle();
  calls = sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
  assert.equal(calls.filter((args) => args.name === "view_record").length, 1, "the checkbox added no row action");
});

test("a row-action button's click never reaches the row's own click", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: [invoke("Publish")]});
  actionButtons(tableRow(grid, "r1"))[0].click();
  await settle();
  const calls = sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
  assert.equal(calls.filter((args) => args.name === "invoke").length, 1, "the row action ran");
  assert.equal(calls.filter((args) => args.name === "view_record").length, 0, "the row click did not");
});

// --- contract row 3: the "More actions" menu --------------------------------

const fourActions = ["Publish", "Archive", "Escalate", "Delete"];

test("the first two row actions are quiet buttons in the row; the rest sit in the menu", async () => {
  const {grid} = await mountGrid({rows: threeRows, rowActions: fourActions.map(invoke)});
  const row = tableRow(grid, "r1");
  const inline = actionButtons(row).filter((button) => button.closest("[data-a2ui-menu]") === null);
  assert.deepEqual(
    inline.map((button) => button.textContent.trim()).slice(0, 2),
    ["Publish", "Archive"],
  );
  const more = row.querySelector('[data-a2ui-reveal="actions"]');
  assert.ok(more, "the overflow button renders");
  assert.equal(more.getAttribute("aria-haspopup"), "menu");
  assert.equal(more.getAttribute("aria-expanded"), "false");
  assert.equal(more.textContent.trim(), "More actions");
  assert.equal(row.querySelector('[role="menu"]'), null, "the menu opens on demand");
});

test("opening the menu draws its items; arrow keys move in it; Escape closes and returns focus", async () => {
  const {grid} = await mountGrid({rows: threeRows, rowActions: fourActions.map(invoke)});
  const row = tableRow(grid, "r1");
  row.querySelector('[data-a2ui-reveal="actions"]').click();
  await settle();

  const menu = row.querySelector('[role="menu"]');
  assert.ok(menu, "the menu opens");
  assert.deepEqual(
    [...menu.querySelectorAll('[role="menuitem"]')].map((item) => item.textContent.trim()),
    ["Escalate", "Delete"],
  );
  assert.equal(row.querySelector('[data-a2ui-reveal="actions"]').getAttribute("aria-expanded"), "true");

  menu.querySelector('[role="menuitem"]').focus();
  press("ArrowDown", deepActive());
  assert.ok(
    deepActive() === menu.querySelectorAll('[role="menuitem"]')[1],
    "ArrowDown moves to the next item",
  );

  press("Escape", deepActive());
  await settle();
  assert.equal(row.querySelector('[role="menu"]'), null, "Escape closes the menu");
  assert.ok(
    deepActive() === row.querySelector('[data-a2ui-reveal="actions"]'),
    "focus returns to the menu's button",
  );
});

test("pressing `a` on a focused row opens its menu; activating a menu item runs the action", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: fourActions.map(invoke)});
  const row = tableRow(grid, "r2");
  row.focus();
  press("a", deepActive());
  await settle();
  const menu = row.querySelector('[role="menu"]');
  assert.ok(menu, "`a` opened the menu");
  assert.ok(deepActive() === menu.querySelector('[role="menuitem"]'), "focus moved into the menu");

  menu.querySelectorAll('[role="menuitem"]')[0].click();
  await settle();
  const calls = sent(hook).map((message) => message.callAgentFunction?.callFunction?.args).filter(Boolean);
  const call = calls.find((args) => args.name === "invoke");
  assert.ok(call, "the menu item's action was sent");
  assert.equal(call.context.action, "escalate");
  assert.equal(call.context.recordId, "r2");
});

test("a row with at most two actions draws no overflow button", async () => {
  const {grid} = await mountGrid({rows: threeRows, rowActions: ["Publish", "Archive"].map(invoke)});
  assert.equal(tableRow(grid, "r1").querySelector('[data-a2ui-reveal="actions"]'), null);
});

// --- contract row 4: one filled button per row -------------------------------

test("at most one filled button per row; the row's declared actions are quiet", async () => {
  const {grid} = await mountGrid({
    rows: threeRows,
    rowActions: fourActions.map(invoke),
    gridProps: {rowClick: {...rowClick, inline: true}},
  });
  for (const id of ["r1", "r2", "r3"]) {
    const row = tableRow(grid, id);
    const filled = [...row.querySelectorAll("button")].filter(
      (button) =>
        button.classList.contains("am-btn-primary") || button.classList.contains("am-btn-destructive"),
    );
    assert.ok(filled.length <= 1, `row ${id} has at most one filled button`);
    for (const button of actionButtons(row)) {
      assert.equal(
        button.classList.contains("am-btn-primary"),
        false,
        "row actions draw quiet",
      );
    }
  }
});

// --- contract row 5: focus hand-off after a refresh --------------------------

test("when an action's row leaves the grid, focus moves to the next row's primary control", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: [invoke("Publish")]});
  const action = actionButtons(tableRow(grid, "r2"))[0];
  action.focus();
  action.click();
  await settle();
  const {functionCallId} = sent(hook).at(-1).callAgentFunction;

  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/rows", value: [threeRows[0], threeRows[2]]}},
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: {kind: "success"}}},
    {version: "1.0", agentFunctionResponse: {functionCallId, value: {}}},
  ]);
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r3"), "focus handed to the next row");
});

test("a dropped last row hands focus to the previous row; an emptied grid to the grid's first control", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: [invoke("Publish")]});
  const last = actionButtons(tableRow(grid, "r3"))[0];
  last.focus();
  last.click();
  await settle();
  const {functionCallId} = sent(hook).at(-1).callAgentFunction;
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/rows", value: [threeRows[0], threeRows[1]]}},
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: {kind: "success"}}},
    {version: "1.0", agentFunctionResponse: {functionCallId, value: {}}},
  ]);
  await settle();
  assert.ok(deepActive() === tableRow(grid, "r2"), "the previous row takes focus when the last row left");

  const only = actionButtons(tableRow(grid, "r1"))[0];
  only.focus();
  only.click();
  await settle();
  const {functionCallId: second} = sent(hook).at(-1).callAgentFunction;
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/rows", value: []}},
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: {kind: "success"}}},
    {version: "1.0", agentFunctionResponse: {functionCallId: second, value: {}}},
  ]);
  await settle();
  const active = deepActive();
  assert.ok(
    active?.classList.contains("grid-frame") ||
      active?.classList.contains("grid-empty") ||
      active?.hasAttribute("data-am-button"),
    "the grid's first control takes focus when no row is left",
  );
});

test("a row that survives its action keeps the focus where it was", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: [invoke("Publish")]});
  actionButtons(tableRow(grid, "r1"))[0].click();
  await settle();
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/rows", value: threeRows}},
  ]);
  await settle();
  assert.notEqual(deepActive(), tableRow(grid, "r2"), "no hand-off while the row is still listed");
});

test("a button whose row survives its action has the focus again, unless it is elsewhere by then", async () => {
  const {hook, grid} = await mountGrid({rows: threeRows, rowActions: [invoke("Publish")]});
  const press = async (id) => {
    const button = actionButtons(tableRow(grid, id))[0];
    button.focus();
    button.click();
    await settle();
    // As a browser does with a disabled button.
    button.blur();
    return button;
  };
  const answered = async () => {
    hook.processMessages([
      {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: {kind: "success"}}},
    ]);
    await settle();
  };

  const pressed = await press("r2");
  assert.ok(pressed.disabled, "disabled while it runs");
  await answered();
  assert.ok(deepActive() === pressed, "the pressed button");

  await press("r1");
  tableRow(grid, "r3").focus();
  await answered();
  assert.ok(deepActive() === tableRow(grid, "r3"), "where the reader went");
});

// --- contract rows 6 and 7: sticky header and density token ------------------

test("the header sticks below the surface navigation; the row size is a token with a 32px default", () => {
  assert.match(SOURCE, /--am-grid-row-size: var\(--ash-admin-grid-row-size, 32px\)/);
  assert.match(SOURCE, /--am-grid-sticky-top: var\(--ash-admin-nav-top, 0px\)/);
  assert.match(SOURCE, /\.grid-table thead th \{[^}]*position: sticky;[^}]*top: var\(--am-grid-sticky-top\)/s);
  // The header, the row and the pager all consume the same size.
  assert.match(SOURCE, /\.grid-table thead th \{[^}]*height: var\(--am-grid-row-size\)/s);
  assert.match(SOURCE, /\.grid-table td,\n          \.grid-table th\[scope="row"\] \{[^}]*height: var\(--am-grid-row-size\)/s);
  assert.match(SOURCE, /\.grid-pagination \{[^}]*min-height: var\(--am-grid-row-size\)/s);
});

test("card mode's container rule reaches both DOM modes", () => {
  // Shadow DOM: `:host` rules; light DOM: the tag-prefixed rules that tie
  // the scoped base rules' specificity. Separate rules: one unusable
  // selector must not invalidate the others.
  assert.match(
    SOURCE,
    /@container \(max-width: 47\.99rem\)\s*\{\s*:host \.grid-frame\s*\{\s*display: none;/,
  );
  assert.match(SOURCE, /:host \.grid-cards\s*\{\s*display: grid;/);
  assert.match(SOURCE, /ash-admin-data-grid \.grid-cards \{\s*display: grid;/);
});

// --- contract row 9: the reason a row has no runnable action -----------------

const hidden = {label: "Publish", action: "invoke", context: {action: "publish", recordId: {"@path": "id"}, component: "things"}, visiblePath: "_visible_publish"};

test("a row whose actions are all hidden shows the server's reason; a visible row shows controls", async () => {
  const {grid} = await mountGrid({
    rows: [
      {id: "r1", title: "Blocked", _visible_publish: [], _row_actions_reason: "You are not a reviewer for this record."},
      {id: "r2", title: "Open", _visible_publish: [{id: "r2"}]},
    ],
    rowActions: [hidden],
  });
  const blocked = tableRow(grid, "r1");
  const reason = blocked.querySelector(".row-actions-reason");
  assert.ok(reason, "the reason line renders");
  assert.equal(reason.textContent.trim(), "You are not a reviewer for this record.");
  assert.equal(actionButtons(blocked).length, 0, "no controls on the blocked row");

  assert.equal(tableRow(grid, "r2").querySelector(".row-actions-reason"), null);
  assert.equal(actionButtons(tableRow(grid, "r2")).length, 1, "the offered row keeps its control");
});

test("one token sets the font of column headers, card labels and field labels", () => {
  for (const selector of ["\\.card-field dt", "\\.field-label"]) {
    assert.match(SOURCE, new RegExp(`${selector} \\{\\s*font-family: var\\(--am-font-label\\)`));
  }
  assert.match(SOURCE, /font-family: var\(--am-font-label\);\s*font-size: var\(--am-grid-header-size\)/);
});
