// 3.75: what an act will do, before it is confirmed. How an answer is read, and what the dialog does with one that is
// late, or that comes for a dialog that is closed. The stories have the rest.
import test from "node:test";
import assert from "node:assert/strict";

import {EFFECTS_ACTION, PATIENCE, createAsk, readEffects} from "../../priv/js/ash_admin_effects.js";

const words = {title: "Release this record?", cancelLabel: "Cancel", label: "It:", reading: "Reading.", none: "None.", unknown: "Not known."};
const unknown = {state: "unknown", label: "It:", lines: ["Not known."]};

test("only a known, empty list is none", () => {
  assert.deepEqual(readEffects({known: true, effects: []}, words), {state: "none", label: "It:", lines: ["None."]});
  assert.deepEqual(readEffects({known: true, effects: ["A."]}, words), {state: "known", label: "It:", lines: ["A."]});

  for (const answer of [undefined, null, "", [], {}, {effects: []}, {known: "true", effects: []}, {known: false, effects: []}, {known: true}, {known: true, effects: {}}, {known: true, effects: ["A.", ""]}, {known: true, effects: [null]}, {known: false, why: " "}])
    assert.deepEqual(readEffects(answer, words), unknown, JSON.stringify(answer));

  assert.deepEqual(readEffects({known: false, why: "Hidden."}, words).lines, ["Hidden."]);
});

test("a button without its words says none of them, and never that there is nothing", () => {
  assert.equal(readEffects({known: true, effects: []}, {}).state, "unknown");
  assert.match(readEffects({known: true, effects: []}, {}).lines[0], /not known/);
});

/** A dialog that a test can look at, and `answer`, which answers its question. */
function dialogs(t) {
  t.mock.timers.enable({apis: ["setTimeout"]});
  const opened = [];
  const asked = [];
  globalThis.document = {
    createElement: () => Object.assign(new EventTarget(), {remove() { this.removed = true; }}),
  };
  t.after(() => delete globalThis.document);
  const host = {context: "context", renderRoot: {append: (dialog) => opened.push(dialog)}};
  const dispatch = (context, spec, {update}) =>
    new Promise((resolve, reject) => asked.push({spec, context: update({action: "release", recordId: "p1"}), resolve, reject}));
  const ran = [];
  const ask = createAsk(host, {tag: "x-dialog", dispatch});
  const open = () =>
    ask.open({effects: words, label: "Release", spec: {name: "invoke"}, run: (update) => ran.push(update({action: "release", recordId: "p2"}))});
  return {ask, open, opened, asked, ran, settled: () => new Promise((resolve) => setImmediate(resolve))};
}

test("it asks for the record, and one that takes too long is not known until it is answered", async (t) => {
  const {open, opened, asked, settled} = dialogs(t);
  open();
  await settled();
  assert.equal(asked[0].spec.name, EFFECTS_ACTION);
  assert.deepEqual(asked[0].context, {action: "release", recordId: "p1", of: "invoke"});
  assert.equal(opened[0].effects.state, "reading");

  t.mock.timers.tick(PATIENCE - 1);
  assert.equal(opened[0].effects.state, "reading");
  t.mock.timers.tick(1);
  assert.deepEqual(opened[0].effects, unknown);

  asked[0].resolve({known: true, effects: ["A."]});
  await settled();
  assert.equal(opened[0].effects.state, "known");
  t.mock.timers.tick(PATIENCE);
  assert.equal(opened[0].effects.state, "known");
});

test("an answer is for the dialog that asked, and what is confirmed is for its record", async (t) => {
  const {open, opened, asked, ran, settled} = dialogs(t);
  open();
  await settled();
  open();
  await settled();
  assert.equal(opened[0].removed, true);
  asked[0].resolve({known: true, effects: []});
  await settled();
  assert.equal(opened[1].effects.state, "reading");

  asked[1].reject(new Error("gone"));
  await settled();
  assert.deepEqual(opened[1].effects, unknown);

  opened[0].dispatchEvent(new Event("confirm"));
  assert.deepEqual(ran, []);
  opened[1].dispatchEvent(new Event("confirm"));
  opened[1].dispatchEvent(new Event("confirm"));
  assert.deepEqual(ran, [{action: "release", recordId: "p1"}]);
});
