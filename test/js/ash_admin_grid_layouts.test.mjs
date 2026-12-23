// The data grid's `rows` and `cards` layouts, its footer, and the arrangement behind them
// (priv/js/ash_admin_grid_layouts.js). How they look is in the Storybook.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {arrange, leftOut, runs} from "../../priv/js/ash_admin_grid_layouts.js";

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

const COLUMNS = [
  {label: "Title", path: "title"},
  {label: "State", path: "state", badge: {path: "_badge_state"}},
  {label: "Note", path: "note", emptyText: "No note"},
  {label: "Terms", path: "terms", placement: "expand"},
];
const ROWS = [
  {id: "r1", title: "One", state: "open", _badge_state: "Open", note: null, terms: "Sixty days"},
  {id: "r2", title: "Two", state: "done", _badge_state: "Done", note: "Signed", terms: ""},
];

async function mount(props) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["grid"]},
          {id: "grid", component: "dataGrid", columns: COLUMNS, rows: {"@path": "/rows"}, rowId: "id", ...props},
        ],
        dataModel: {rows: ROWS, detail: {case: {note: "2 versions on file"}}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return deep(element, "ash-admin-data-grid").renderRoot;
}

const words = (node) => node.textContent.replace(/\s+/g, " ").trim();

test("every column has one place, whatever the order", () => {
  const places = arrange([
    {path: "price", placement: "trailing"},
    {path: "title"},
    {path: "state", badge: {}},
    {path: "due", badge: {}},
    {path: "site", placement: "group"},
  ]);
  assert.equal(places.title.path, "title");
  assert.equal(places.badge.path, "state");
  assert.deepEqual(places.meta.map((column) => column.path), ["due"]);
  assert.deepEqual(places.trailing.map((column) => column.path), ["price"]);
  assert.equal(places.group.path, "site");
  assert.equal(arrange([]).title, undefined);
});

test("a group is a run of rows, so the order the server sent stays", () => {
  const result = runs([{s: "a"}, {s: "a"}, {s: "b"}, {s: "a"}], (row) => row.s);
  assert.deepEqual(result.map((run) => [run.value, run.rows.map((entry) => entry.index)]), [["a", [0, 1]], ["b", [2]], ["a", [3]]]);
});

for (const [layout, row] of [["rows", ".list-row"], ["cards", ".card"]]) {
  test(`layout ${layout} draws each row once, with its badge, its empty text and its disclosure`, async () => {
    const root = await mount({layout, expandLabel: "Show the terms"});
    assert.equal(root.querySelector("table"), null);
    const rows = [...root.querySelectorAll("[data-a2ui-row-id]")];
    assert.deepEqual(rows.map((item) => item.getAttribute("data-a2ui-row-id")), ["r1", "r2"]);
    assert.ok(rows.every((item) => item.matches(row)));
    assert.match(words(rows[0]), /One.*Open.*No note/);
    assert.match(words(rows[1]), /Two.*Done.*Signed/);
    assert.equal(words(rows[0].querySelector("summary")), "Show the terms");
    assert.match(words(rows[0].querySelector("details")), /Sixty days/);
  });
}

test("a column that says hideEmpty is left out of a row where it is empty, unless a reason says why", () => {
  const get = (row, path) => row[path];
  const note = {label: "Note", path: "note", hideEmpty: true, emptyReason: {path: "_empty_note"}};
  for (const value of [null, undefined, "", []]) assert.equal(leftOut({note: value}, note, get), true);
  assert.equal(leftOut({note: "Signed"}, note, get), false);
  assert.equal(leftOut({note: 0}, note, get), false);
  assert.equal(leftOut({note: null, _empty_note: "Does not apply"}, note, get), false);
  assert.equal(leftOut({note: null}, {label: "Note", path: "note"}, get), false);
});

// 3.87: the note's caption is not drawn on the row that has none; its empty text is no longer said there.
const HIDDEN = COLUMNS.map((column) => (column.path === "note" || column.path === "terms" ? {...column, hideEmpty: true} : column));

for (const [layout, row] of [["rows", ".list-row"], ["cards", ".card"], [undefined, ".card"]]) {
  test(`layout ${layout ?? "table"} leaves out an empty value that hideEmpty names, with its caption`, async () => {
    const root = await mount({layout, columns: HIDDEN, expandLabel: "Show the terms"});
    const rows = [...root.querySelectorAll(`${row}[data-a2ui-row-id]`)];
    assert.equal(rows.length, 2);
    const captions = (item) => [...item.querySelectorAll("dt")].map(words);
    assert.ok(!captions(rows[0]).includes("Note"));
    assert.doesNotMatch(words(rows[0]), /No note/);
    assert.ok(captions(rows[1]).includes("Note"));
    assert.match(words(rows[1]), /Signed/);
    // The second row has no terms, so nothing is behind a disclosure; the first still has its own.
    if (layout) {
      assert.equal(rows[1].querySelector("details"), null);
      assert.match(words(rows[0].querySelector("details")), /Sixty days/);
    }
  });
}

test("a table's cell that hideEmpty names is blank where it is empty, with no dash", async () => {
  const root = await mount({columns: HIDDEN});
  const cells = [...root.querySelectorAll("table tbody td[data-a2ui-column='note']")];
  assert.equal(cells.length, 2);
  assert.equal(words(cells[0]), "");
  assert.equal(words(cells[1]), "Signed");
});

test("the footer draws its note and its link, and no address that runs a script", async () => {
  const note = {"@path": "/detail/case/note"};
  const footer = (await mount({footerNote: note, footerLink: {href: "#all", label: "All versions"}})).querySelector(".grid-footer");
  assert.equal(words(footer), "2 versions on file All versions");
  assert.equal(footer.querySelector("a").getAttribute("href"), "#all");

  const unsafe = await mount({footerNote: note, footerLink: {href: "javascript:alert(1)", label: "All versions"}});
  assert.equal(unsafe.querySelector(".grid-footer a"), null);
  assert.equal((await mount({})).querySelector(".grid-footer"), null);
});
