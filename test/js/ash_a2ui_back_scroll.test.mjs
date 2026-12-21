import test from "node:test";
import assert from "node:assert/strict";

import {scrollToRestore} from "../../priv/js/ash_a2ui_hook.js";

const href = "http://localhost/app/audit";

test("Back to a page puts back the position its entry kept", () => {
  assert.equal(scrollToRestore({state: {scroll: 700}, href, traversedTo: href}), 700);
});

test("Back or Forward to the page the browser loaded, and a reload, put it back too", () => {
  for (const navigationType of ["back_forward", "reload"]) {
    assert.equal(scrollToRestore({state: {scroll: 700}, href, traversedTo: null, navigationType}), 700);
  }
});

test("Following a link puts nothing back", () => {
  assert.equal(scrollToRestore({state: {scroll: 700}, href, traversedTo: null, navigationType: "navigate"}), null);
  // Back went somewhere else, and this page was reached by a link afterwards.
  assert.equal(scrollToRestore({state: {scroll: 700}, href, traversedTo: "http://localhost/app/people"}), null);
});

test("An entry with no position, or the top, needs nothing", () => {
  for (const state of [null, {}, {scroll: 0}, {scroll: "700"}]) {
    assert.equal(scrollToRestore({state, href, traversedTo: href}), null);
  }
});
