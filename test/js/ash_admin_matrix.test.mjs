// Admin catalog 3.65: the matrixGrid element. What it makes of a bound grid, also a malformed
// one, and what it asks the server. How it looks, and the keys, are in
// storybook/stories/components/matrix_grid.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {marksIn, readMatrix, signsIn} from "../../priv/js/ash_admin_matrix.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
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

const UNKNOWN = {mark: "unknown", label: "Unknown"};
const ADMITTED = {mark: "admitted", label: "Admitted"};
const columns = ["Case", "v1", "v2"].map((text) => ({text}));
const read = (cells, beside = ["mark"]) => readMatrix({columns, rows: [{cells: [{text: "dosage"}, ...cells]}]}, beside).rows[0].cells;

test("a cell has its own mark, and one without is unknown", () => {
  const [one, other] = read([
    {text: "Improved", recorded: true, mark: ADMITTED},
    {text: "Failed", recorded: true},
  ]);
  assert.deepEqual([one.text, one.mark], ["Improved", ADMITTED]);
  assert.deepEqual([other.text, other.mark], ["Failed", UNKNOWN]);
});

test("a cell that is not there, or says nothing, is not known, whatever mark came with it", () => {
  for (const value of [undefined, null, "", 0, false, [], {}, {text: ""}, {text: "  "}, {text: 0}, {text: null}]) {
    const said = value && typeof value === "object" && !Array.isArray(value) ? {...value, recorded: true, mark: ADMITTED, receipt: [{address: "a"}]} : value;
    for (const beside of [["mark"], ["assurance"]]) {
      const [cell] = read([said], beside);
      assert.deepEqual([cell.text, cell.mark, cell.address], ["Not known", UNKNOWN, ""], JSON.stringify(said));
    }
  }
  assert.deepEqual(read([]).map(({text}) => text), ["Not known", "Not known"]);
});

test("where no mark is declared, only the value of a record needs none", () => {
  const [known, unfilled] = read(
    [
      {text: "Improved", recorded: true, assurance: {value: 2, label: "2 of 5"}},
      {text: "Hidden", recorded: false},
    ],
    ["assurance"],
  );
  assert.equal(known.mark, null);
  assert.deepEqual(known.gauges, [["assurance", {value: 2, label: "2 of 5"}]]);
  assert.deepEqual(unfilled.mark, UNKNOWN);
  assert.equal(unfilled.gauges[0][1].value, null);
});

test("a grid that is none has no cells, and a heading is never empty", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {rows: "x", columns: 1}]) assert.deepEqual(readMatrix(value).rows, []);
  const odd = readMatrix({columns: [{text: "Case"}, {text: " "}, null], rows: [null, {cells: [{text: ""}]}]}, ["mark"], "Inconnu");
  assert.deepEqual(odd.columns, ["Inconnu", "Inconnu"]);
  assert.deepEqual(odd.rows.map((row) => [row.heading, row.cells.length]), [["Inconnu", 2], ["Inconnu", 2]]);
});

test("a row with more or fewer cells than the columns is not known", () => {
  const cell = {text: "Improved", recorded: true, mark: ADMITTED, receipt: [{address: "a"}]};
  for (const cells of [[cell], [cell, cell, cell]])
    assert.deepEqual(read(cells).map(({text, mark, address}) => [text, mark, address]), [["Not known", UNKNOWN, ""], ["Not known", UNKNOWN, ""]]);
});

test("each mark is in the legend one time", () => {
  const cells = [ADMITTED, UNKNOWN, ADMITTED, {mark: "conflicting", label: "Conflicting", evidence: "conflicting"}].map((mark) => ({text: "a", recorded: true, mark}));
  const rows = [cells.slice(0, 2), cells.slice(2)].map((each) => ({cells: [{text: "r"}, ...each]}));
  assert.deepEqual(marksIn(readMatrix({columns, rows}, ["mark"])).map(({label}) => label), ["Admitted", "Unknown", "Conflicting"]);
});

const SIGNED = ["mark", "sign"];

test("the value of a record has the sign that it came with, and another one has none", () => {
  const signOf = (cell, beside = SIGNED) => read([cell], beside).length && readMatrix({columns: columns.slice(0, 2), rows: [{cells: [{text: "r"}, cell]}]}, beside).rows[0].cells[0];
  const yes = {text: "Yes", recorded: true, sign: "yes", mark: ADMITTED};
  assert.deepEqual([signOf(yes).sign, signOf(yes).text, signOf(yes).mark], ["yes", "Yes", ADMITTED]);
  // Not declared, not of a record, or not a sign.
  for (const [cell, beside] of [
    [yes, ["mark"]],
    [{...yes, recorded: false}],
    [{...yes, recorded: undefined}],
    [{...yes, text: ""}],
    [{...yes, sign: "maybe"}],
    [{...yes, sign: true}],
    [{...yes, sign: undefined}],
  ])
    assert.equal(signOf(cell, beside).sign, null, JSON.stringify(cell));
});

test("only a cell that says no more than that it is not known is without its words", () => {
  const wordless = (cell, beside = SIGNED) => read([cell, cell], beside)[0].wordless;
  assert.equal(wordless({text: "Not known", recorded: false, mark: UNKNOWN}), true);
  assert.equal(wordless(null), true);
  assert.equal(wordless({text: "Not known", recorded: false, mark: UNKNOWN}, ["mark"]), false);
  for (const text of ["Hidden", "No value", "More than one record"]) assert.equal(wordless({text, recorded: false, mark: UNKNOWN}), false);
  assert.equal(wordless({text: "Yes", recorded: true, sign: "yes"}), false);
});

test("the signs that are there are under the table, each with its word", () => {
  const cell = (sign, text) => ({text, recorded: true, sign, mark: ADMITTED});
  const signs = (...cells) => signsIn(readMatrix({columns, rows: [{cells: [{text: "r"}, ...cells]}]}, SIGNED));
  assert.deepEqual(signs(cell("no", "Non"), cell("yes", "Oui")), [["yes", "Oui"], ["no", "Non"]]);
  assert.deepEqual(signs(cell("no", "Non"), null), [["no", "Non"]]);
  assert.deepEqual(signs(null, null), []);
});

const RECEIPT = {label: "Receipt for Outcome", action: "context_select", context: {context: "receipt"}};
const MATRIX = {
  columns,
  rows: [
    {
      cells: [
        {text: "dosage"},
        {text: "Improved", recorded: true, mark: ADMITTED, receipt: [{address: "r/1"}]},
        {text: "Not known", recorded: false, mark: UNKNOWN, receipt: []},
      ],
    },
  ],
};

async function mount(props = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["matrix"]},
          {id: "matrix", component: "matrixGrid", label: "Results", matrix: {"@path": "/_matrix_r"}, beside: ["mark"], ...props},
        ],
        dataModel: {_matrix_r: MATRIX},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const view = deep(element, "ash-admin-matrix-grid");
  const sent = [];
  view.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push([functionCall.args.name, functionCall.args.context]);
    return Promise.resolve({});
  };
  const write = async (value) => {
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path: "/_matrix_r", value}}]);
    await settle();
  };
  return {root: view.renderRoot, sent, write};
}

test("a cell with an address opens it, and one without has no button", async () => {
  const {root, sent} = await mount({receipt: RECEIPT, beside: ["mark", "receipt"]});
  const buttons = [...root.querySelectorAll("td button")];
  assert.equal(buttons.length, 1);
  assert.equal(root.querySelector("table").getAttribute("role"), "grid");
  buttons[0].click();
  assert.deepEqual(sent, [["context_select", {context: "receipt", value: "r/1"}]]);
});

test("without a receipt there is nothing to press, whatever a cell carries", async () => {
  const {root} = await mount();
  assert.equal(root.querySelectorAll("button").length, 0);
  assert.equal(root.querySelector("table").getAttribute("role"), "grid");
});

test("a sign is in the place of its word, which is the name and the tooltip of the cell", async () => {
  const {root, write} = await mount({beside: SIGNED});
  const accepted = {mark: "admitted", label: "Accepted as evidence", evidence: "accepted"};
  const cells = [{text: "dosage"}, {text: "Yes", recorded: true, sign: "yes", mark: accepted}, {text: "Not known", recorded: false, mark: UNKNOWN}];
  await write({columns, rows: [{cells}]});
  const [yes, none] = root.querySelectorAll("td");
  const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
  assert.deepEqual([words(yes), yes.querySelector("[title]").title], ["Accepted as evidence: Yes", "Accepted as evidence: Yes"]);
  assert.deepEqual([words(none), none.querySelector("[title]").title], ["Unknown: Not known", "Unknown: Not known"]);
  assert.equal(yes.querySelectorAll("svg").length, 1, "the one tick is that of the value");
  assert.equal(yes.querySelectorAll(".words").length, 0);
  assert.deepEqual([...root.querySelectorAll(".legend")].map((list) => list.querySelectorAll("li").length), [1, 2]);
  assert.equal(root.querySelectorAll(".legend")[1].querySelector("li").querySelectorAll("svg").length, 0);
});

test("a grid that nothing is bound to draws nothing, and does not fail", async () => {
  const {root} = await mount({matrix: undefined, beside: undefined});
  assert.equal(root.querySelector("table"), null);
});

test("a grid that changes is drawn again", async () => {
  const {root, write} = await mount();
  await write({columns, rows: [{cells: [{text: "triage"}, {text: "Failed", recorded: true, mark: UNKNOWN}]}]});
  assert.equal(root.querySelector("tbody th").textContent.trim(), "triage");
  assert.equal(root.querySelectorAll("td").length, 2);
  await write({columns, rows: []});
  assert.equal(root.querySelector("table"), null);
});
