// display :compact (catalog 3.22): a list in a narrow work-surface column
// stays a grid. The grid carries data-grid-layout="compact" only for the
// compact layout; the compact band (data-compact) holds while the *window*
// is at least 48rem and the grid's own container is narrower — cards take
// over on a narrow window — and prunes the trailing columns while the
// frame overflows, leaving the first column and one inline row action.

import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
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

const rowClick = {
  label: "Open",
  action: "view_record",
  context: {recordId: {"@path": "id"}, component: "things"},
};

const selectAction = {
  label: "Select",
  action: "context_select",
  context: {context: "word_ctx", value: {"@path": "id"}, component: "things"},
};

const invoke = (name) => ({
  label: name,
  action: "invoke",
  context: {action: name.toLowerCase(), recordId: {"@path": "id"}, component: "things"},
});

const rowActions = [selectAction, invoke("Approve"), invoke("Reject")];

const threeRows = [
  {id: "r1", title: "One"},
  {id: "r2", title: "Two"},
  {id: "r3", title: "Three"},
];

async function mountGrid({dataModel = {}, gridProps = {}} = {}) {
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
            columns: [
              {label: "Title", path: "title"},
              {label: "Seen by", path: "seen_by"},
              {label: "Status", path: "status"},
            ],
            rows: {"@path": "/rows"},
            rowId: "id",
            rowActions,
            rowClick,
            ...gridProps,
          },
        ],
        dataModel: {rows: threeRows, ui: {feedback: feedback()}, ...dataModel},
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

// Pins `clientWidth` on an element (happy-dom lays nothing out) and hands
// the refit a fresh measurement, the way a real resize would.
function pinWidth(element, value) {
  Object.defineProperty(element, "clientWidth", {value, configurable: true});
}

const compactRows = (grid) => [...grid.renderRoot.querySelectorAll("tbody tr")];
const inlineWrappers = (row) => row.querySelectorAll(".cell-actions .row-action");
const moreButton = (row) => row.querySelector('.cell-actions [aria-haspopup="menu"]');

test("a compact grid carries the layout attribute; a plain grid carries none and hides no column", async () => {
  const {grid} = await mountGrid({gridProps: {layout: "compact"}});
  assert.equal(grid.getAttribute("data-grid-layout"), "compact");
  await settle();
  assert.equal(grid.renderRoot.querySelectorAll("[data-col][hidden]").length, 0);

  const plain = await mountGrid({});
  assert.equal(plain.grid.hasAttribute("data-grid-layout"), false);
  plain.grid.refit();
  await settle();
  assert.equal(plain.grid.renderRoot.querySelectorAll("[data-col][hidden]").length, 0);
});

test("a narrow container draws compact: data-compact, one inline action beside More actions", async () => {
  const {grid} = await mountGrid({gridProps: {layout: "compact"}});
  pinWidth(grid, 480);
  grid.refit();
  await settle();
  assert.equal(grid.hasAttribute("data-compact"), true);
  for (const row of compactRows(grid)) {
    assert.equal(inlineWrappers(row).length, 1, "one inline row action in the compact band");
    assert.ok(moreButton(row), "More actions sits beside the first action");
  }

  pinWidth(grid, 900);
  grid.refit();
  await settle();
  assert.equal(grid.hasAttribute("data-compact"), false);
  for (const row of compactRows(grid)) {
    assert.equal(inlineWrappers(row).length, 2, "the table contract's two inline actions");
  }
});

test("a opens the menu of a compact row with two actions, and nothing where every action is a button", async () => {
  const {grid} = await mountGrid({gridProps: {layout: "compact", rowActions: rowActions.slice(0, 2)}});
  const press = async () => {
    const [row] = compactRows(grid);
    const event = new window.KeyboardEvent("keydown", {key: "a", bubbles: true, cancelable: true});
    row.dispatchEvent(event);
    await settle();
    return [event.defaultPrevented, grid.renderRoot.querySelectorAll('tbody [role="menuitem"]').length];
  };
  for (const [width, pressed] of [[900, [false, 0]], [480, [true, 1]]]) {
    pinWidth(grid, width);
    grid.refit();
    await settle();
    assert.deepEqual(await press(), pressed, `${width} wide`);
  }
});

test("a narrow window shows cards, not the compact band", async () => {
  const previous = window.innerWidth;
  window.innerWidth = 390;
  try {
    const {grid} = await mountGrid({gridProps: {layout: "compact"}});
    pinWidth(grid, 480);
    grid.refit();
    await settle();
    assert.equal(grid.hasAttribute("data-compact"), false);
  } finally {
    window.innerWidth = previous;
  }
});

test("the compact band prunes the trailing columns while the frame overflows", async () => {
  const {grid} = await mountGrid({gridProps: {layout: "compact"}});
  pinWidth(grid, 480);
  const frame = grid.renderRoot.querySelector(".grid-frame");
  assert.ok(frame, "the grid frame renders");
  Object.defineProperty(frame, "clientWidth", {value: 480, configurable: true});
  Object.defineProperty(frame, "scrollWidth", {
    get() {
      const visible = frame.querySelectorAll("thead [data-col]:not([hidden])").length;
      return visible > 1 ? 600 : 480;
    },
    configurable: true,
  });
  grid.refit();
  await settle();
  const unhidden = (scope) =>
    [...scope.querySelectorAll("[data-col]:not([hidden])")].map((cell) => cell.getAttribute("data-col"));
  assert.deepEqual(unhidden(grid.renderRoot.querySelector("thead")), ["0"]);
  for (const row of compactRows(grid)) {
    assert.deepEqual(unhidden(row), ["0"], "only the leading column survives");
  }
});

test("the row whose record is open carries aria-current", async () => {
  const {hook, grid} = await mountGrid({dataModel: {context: {word_ctx: {value: "r2"}}}});
  const rowById = (id) =>
    compactRows(grid).find((row) => row.getAttribute("data-a2ui-row-id") === id);
  const current = rowById("r2");
  assert.equal(current.getAttribute("aria-current"), "true");
  assert.ok(current.classList.contains("is-current"));
  for (const id of ["r1", "r3"]) {
    const row = rowById(id);
    assert.equal(row.hasAttribute("aria-current"), false, `${id} is not the open record`);
    assert.equal(row.classList.contains("is-current"), false);
  }

  const model = hook.processor.getSurface("s1").dataModel;
  model.set("/context/word_ctx/value", "r1");
  await settle();
  assert.equal(rowById("r1").getAttribute("aria-current"), "true");
  assert.equal(current.hasAttribute("aria-current"), false);
});

test("SOURCE carries the three compact rule blocks, media after the plain ones", () => {
  const plain = SOURCE.indexOf(':host([data-grid-layout="compact"]) .grid-frame');
  assert.ok(plain >= 0, "the plain compact rules are in the stylesheet");
  const media = SOURCE.indexOf("@media (max-width: 47.99rem)", plain);
  assert.ok(media > plain, "the media rule comes after the plain rules");
  const container = SOURCE.indexOf("@container (max-width: 47.99rem)", media);
  assert.ok(container > media, "the container rule comes after the media rule");
});
