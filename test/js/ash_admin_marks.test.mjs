// The mark of a value (catalog 3.62): what a payload may make of it. Anything
// that is not one of the seven marks is drawn as unknown, under that name.

import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";
import {gaugeEntry, markEntry} from "../../priv/js/ash_admin_marks.js";

const MARKS = ["proposed", "observed", "admitted", "authorized", "unknown", "conflicting", "stale"];
const UNKNOWN = {mark: "unknown", label: "Unknown"};

test("a mark is one of seven, with the payload's words or its own name", () => {
  for (const mark of MARKS) {
    assert.deepEqual(markEntry({mark, label: "Constaté"}), {mark, label: "Constaté"});
    assert.equal(markEntry({mark}).label.toLowerCase(), mark);
  }
});

test("anything else is unknown, and not under the name it came with", () => {
  for (const value of [
    undefined,
    null,
    "",
    "admitted",
    {},
    [],
    {label: "Admitted"},
    {mark: null, label: "Admitted"},
    {mark: "Admitted", label: "Admitted"},
    {mark: "verified", label: "Verified"},
    {mark: "constructor", label: "Admitted"},
    {mark: "__proto__", label: "Admitted"},
    {mark: ["admitted"], label: 1, toString: () => "admitted"},
  ]) {
    assert.deepEqual(markEntry(value), UNKNOWN, JSON.stringify(value));
  }
});

const DECIDES = {
  observed: "observed",
  inferred: "proposed",
  submitted: "proposed",
  accepted: "admitted",
  established: "admitted",
  unverified: "unknown",
  conflicting: "conflicting",
  stale: "stale",
};

test("evidence is drawn over the mark it decides, and over no other", () => {
  for (const [evidence, decided] of Object.entries(DECIDES)) {
    for (const mark of MARKS) {
      const entry = markEntry({mark, evidence, label: "Constaté"});
      assert.deepEqual(entry, mark === decided ? {mark, evidence, label: "Constaté"} : UNKNOWN, `${evidence}, ${mark}`);
    }
    assert.ok(markEntry({mark: decided, evidence}).label);
  }
  for (const evidence of ["", "proven", "constructor", ["accepted"], 1])
    assert.deepEqual(markEntry({mark: "admitted", evidence, label: "Admitted"}), UNKNOWN);
});

test("a number out of its range is not known, under that name, and never 0", () => {
  for (const value of [0, 3, 5]) assert.deepEqual(gaugeEntry("assurance", {value, label: "Vérifié"}), {value, label: "Vérifié"});
  assert.equal(gaugeEntry("assurance", {value: 3}).label, "Assurance: 3 of 5");
  for (const [value, percent] of [[0, 0], [0.001, 1], [0.45, 45], [0.999, 99], [1, 100]])
    assert.equal(gaugeEntry("disagreement", {value}).label, `Disagreement: ${percent}%`);

  for (const value of [undefined, "3", -1, 6, 2.5, NaN, true, [3]])
    assert.deepEqual(gaugeEntry("assurance", {value, label: "5 of 5"}), {value: null, label: "Assurance: not known"});
  for (const value of [undefined, "0.4", -0.1, 1.1, NaN, true])
    assert.deepEqual(gaugeEntry("disagreement", {value, label: "0%"}), {value: null, label: "Disagreement: not known"});
  for (const sent of [undefined, null, 3, "3", {}])
    assert.deepEqual(gaugeEntry("assurance", sent), {value: null, label: "Assurance: not known"});
  assert.deepEqual(gaugeEntry("assurance", {value: null, label: "Inconnu"}), {value: null, label: "Inconnu"});
});

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deepAll(root, selector) {
  const found = [...root.querySelectorAll(selector)];
  for (const node of root.querySelectorAll("*")) if (node.shadowRoot) found.push(...deepAll(node.shadowRoot, selector));
  return found;
}

async function mount(components, dataModel) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {surfaceId: "s1", catalogId: admin.id, components, dataModel: {ui: {feedback: feedback()}, ...dataModel}},
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {element, hook, marks: () => deepAll(element, ".am-mark").map((mark) => mark.dataset.mark)};
}

const field = (record, props = {}) =>
  mount(
    [
      {id: "root", component: "Column", children: ["rent"]},
      {
        id: "rent",
        component: "fieldDisplay",
        label: "Rent",
        value: {"@path": "/detail/lease/rent"},
        mark: {"@path": "/detail/lease/_mark_rent"},
        ...props,
      },
    ],
    {detail: {lease: record}},
  );

test("a value whose record brings no mark, or one that nobody knows, is unknown", async () => {
  for (const record of [{rent: "900"}, {rent: "900", _mark_rent: null}, {rent: "900", _mark_rent: {mark: "ok", label: "OK"}}]) {
    const {marks, element} = await field(record);
    assert.deepEqual(marks(), ["unknown"]);
    assert.ok(!element.textContent.includes("OK"));
  }
});

test("before there is a record there is nothing to mark", async () => {
  assert.deepEqual((await field(null)).marks(), []);
});

test("a field without the property has no mark", async () => {
  assert.deepEqual((await field({rent: "900", _mark_rent: UNKNOWN}, {mark: undefined})).marks(), []);
});

test("a field that declares an assurance says one, with a mark and without", async () => {
  const assurance = {assurance: {"@path": "/detail/lease/_assurance_rent"}};
  const said = async (record, props = {}) => {
    const {element, marks} = await field(record, {...assurance, ...props});
    const [gauge] = deepAll(element, ".am-gauge");
    return [gauge?.textContent.trim(), gauge?.hasAttribute("data-unknown"), deepAll(element, ".am-tick[data-on]").length, marks().length];
  };
  const three = {value: 3, label: "Assurance: 3 of 5"};
  assert.deepEqual(await said({rent: "900", _assurance_rent: three}), ["Assurance: 3 of 5", false, 3, 1]);
  assert.deepEqual(await said({rent: "900", _assurance_rent: three}, {mark: undefined}), ["Assurance: 3 of 5", false, 3, 0]);
  assert.deepEqual(await said({rent: "900"}), ["Assurance: not known", true, 0, 1]);
  assert.deepEqual(await said(null), [undefined, undefined, 0, 0]);
});

test("a masked value, an empty one and a badge have their mark", async () => {
  const masked = {masked: {"@path": "/detail/lease/_masked"}};
  assert.deepEqual((await field({rent: "Hidden", _masked: "No access", _mark_rent: UNKNOWN}, masked)).marks(), ["unknown"]);
  const admitted = {mark: "admitted", label: "Admitted"};
  assert.deepEqual((await field({rent: null, _mark_rent: admitted}, {emptyText: "None"})).marks(), ["admitted"]);
  const badge = {badge: {"@path": "/detail/lease/_badge"}};
  assert.deepEqual((await field({rent: "due", _badge: "Due", _mark_rent: admitted}, badge)).marks(), ["admitted"]);
});

test("a row that brings no mark is unknown, and a column that declares none has none", async () => {
  const {marks} = await mount(
    [
      {
        id: "root",
        component: "dataGrid",
        label: "Leases",
        rows: {"@path": "/records"},
        rowId: "id",
        rowActions: [],
        layout: "compact",
        columns: [
          {label: "Name", path: "name"},
          {label: "Rent", path: "rent", mark: {path: "_mark_rent"}},
        ],
        children: [],
      },
    ],
    {records: [{id: "1", name: "a", rent: "900"}, {id: "2", name: "b", rent: "950", _mark_rent: {mark: "stale", label: "Stale"}}]},
  );
  assert.deepEqual([...new Set(marks())].sort(), ["stale", "unknown"]);
});

test("the shapes survive forced colours and paper", () => {
  const source = readFileSync(new URL("../../priv/js/ash_admin_marks.js", import.meta.url), "utf8");
  // Forced colours leave every gradient out, and draw a transparent border as a line.
  assert.match(source, /forced-colors: active\)[^}]*\.am-mark \{[^}]*forced-color-adjust: none/);
  assert.match(source, /:host \.am-gauge\[data-kind\] \{\s*--gauge-ink: CanvasText;\s*forced-color-adjust: none/);
  assert.match(source, /\[data-mark="observed"\] \{\s*border: 0;/);
  assert.match(source, /[^-]print-color-adjust: exact/);
});
