// Admin catalog 3.77: a value has no mark only where its record says so.

import test from "node:test";
import assert from "node:assert/strict";

import {markEntry} from "../../priv/js/ash_admin_marks.js";
import {marksIn, readMatrix} from "../../priv/js/ash_admin_matrix.js";

const unknown = {mark: "unknown", label: "Unknown"};

test("none is what the record says, and nothing else is read as it", () => {
  assert.equal(markEntry({mark: "none", label: ""}), null);
  for (const value of [undefined, null, {}, {mark: null}, {mark: ""}, {mark: "None"}, "none", {label: "none"}])
    assert.deepEqual(markEntry(value), unknown);
});

test("a cell of a marked matrix can have none, and is unknown where it does not say so", () => {
  const cell = (mark) => ({text: "Yes", recorded: true, ...mark});
  const state = readMatrix({columns: [{text: ""}, {text: "A"}, {text: "B"}], rows: [{cells: [{text: "One"}, cell({mark: {mark: "none", label: ""}}), cell({})]}]}, ["mark"]);
  assert.deepEqual(state.rows[0].cells.map(({mark}) => mark), [null, unknown]);
  assert.deepEqual(marksIn(state), [unknown]);
});
