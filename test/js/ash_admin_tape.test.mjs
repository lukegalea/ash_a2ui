// Admin catalog 3.52: the timeScrubber element. The positions and instants
// it shares with the server (test/fixtures/tape_positions.json, which
// test/ash_a2ui/tape_test.exs reads too), what it draws from a bound state,
// also a malformed one, and what it sends: the instant it showed, once, and
// nothing while the reader is still choosing.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readJson} from "./support.mjs";
import {TAPE_STEPS, instantAt, positionOf, readTape} from "../../priv/js/ash_admin_tape.js";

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

test("the positions and instants are the server's", () => {
  const shared = readJson("test/fixtures/tape_positions.json");
  const marks = shared.marks.map((at) => ({at}));
  assert.equal(TAPE_STEPS, shared.steps);

  for (const {position, live, at} of shared.instants) {
    const found = instantAt(position, {from: shared.from, to: shared.to, liveEnd: live, marks});
    // An instant that was given is returned as written; a computed one may
    // spell its zero milliseconds.
    if (at === "" || shared.marks.includes(at)) assert.equal(found, at, `position ${position}`);
    else assert.equal(Date.parse(found), Date.parse(at), `position ${position}`);
  }
  for (const {at, position} of shared.positions) {
    assert.equal(positionOf(at, shared), position, at);
  }
});

const TAPE = {
  status: "ok",
  from: "2026-01-01T00:00:00Z",
  to: "2026-01-11T00:00:00Z",
  asOf: "",
  liveEnd: true,
  notices: [],
  marks: [{at: "2026-01-06T00:05:00.000123Z", label: "Merged", description: "", tone: "success", when: ""}],
};

test("readTape keeps only what can be drawn", () => {
  for (const value of [undefined, null, "x", 3, []]) assert.equal(readTape(value), null);

  const empty = readTape({});
  assert.deepEqual(
    [empty.track, empty.asOf, empty.liveEnd, empty.notices, empty.marks],
    [false, "", false, [], []],
  );

  // No track for a window with no time in it, or one that is unreadable,
  // whatever the status says.
  for (const ends of [{to: TAPE.from}, {from: TAPE.to, to: TAPE.from}, {from: null}, {to: "soon"}, {status: "failed"}]) {
    assert.equal(readTape({...TAPE, ...ends}).track, false, JSON.stringify(ends));
  }

  const marks = [null, "x", {}, {at: "soon", label: "x"}, {at: TAPE.from}, {at: TAPE.from, label: " "}];
  assert.deepEqual(readTape({...TAPE, marks}).marks, []);
  assert.equal(readTape({...TAPE, marks: [{at: TAPE.from, label: "x", tone: "mauve"}]}).marks[0].tone, "neutral");
  // Live only when it is exactly so.
  assert.equal(readTape({...TAPE, liveEnd: "yes"}).liveEnd, false);
});

async function mount(tape, parent = document.body) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["tape_history"]},
          {
            id: "tape_history",
            component: "timeScrubber",
            label: "History",
            tape: {"@path": "/tape/history"},
            moveAction: {name: "tape", context: {component: "history"}},
          },
        ],
        dataModel: {tape: {history: tape}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  parent.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const scrubber = deep(element, "ash-admin-time-scrubber");
  assert.ok(scrubber, "the timeline renders");
  return {hook, element, scrubber, input: () => scrubber.renderRoot.querySelector("input")};
}

const moved = (hook) =>
  sent(hook).map(({callAgentFunction}) => {
    const {name, context} = callAgentFunction.callFunction.args;
    return {name, context};
  });

async function slide(input, value) {
  input.value = String(value);
  input.dispatchEvent(new Event("input", {bubbles: true}));
  await settle();
}

async function press(input, key) {
  input.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true}));
  await settle();
}

test("the handle says the moment, not a position", async () => {
  const {input} = await mount(TAPE);
  assert.equal(input().value, "1000");
  assert.equal(input().getAttribute("aria-valuetext"), "Live: now");

  const pinned = await mount({...TAPE, asOf: TAPE.marks[0].at});
  assert.equal(pinned.input().value, "500");
  assert.match(pinned.input().getAttribute("aria-valuetext"), /^As of .*2026.*, Merged$/);
});

test("a move is shown first and sent once, as the instant that was shown", async () => {
  const {hook, scrubber, input} = await mount(TAPE);
  await slide(input(), 500);
  assert.match(input().getAttribute("aria-valuetext"), /2026.*, Merged$/);
  assert.match(scrubber.renderRoot.textContent, /Not shown yet:/);
  assert.deepEqual(moved(hook), []);

  await press(input(), "Enter");
  assert.deepEqual(moved(hook), [{name: "tape", context: {component: "history", at: TAPE.marks[0].at}}]);
});

test("Escape puts the handle back and sends nothing", async () => {
  const {hook, scrubber, input} = await mount(TAPE);
  await slide(input(), 300);
  await press(input(), "Escape");
  assert.equal(input().value, "1000");
  assert.doesNotMatch(scrubber.renderRoot.textContent, /Not shown yet:/);
  await press(input(), "Enter");
  assert.deepEqual(moved(hook), []);
});

test("the window does not move while the reader is choosing", async () => {
  const {hook, scrubber, input} = await mount(TAPE);
  await slide(input(), 300);
  const before = input().getAttribute("aria-valuetext");
  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "s1",
        path: "/tape/history",
        value: {...TAPE, from: "2025-01-01T00:00:00Z", to: "2025-02-01T00:00:00Z"},
      },
    },
  ]);
  await settle();
  assert.equal(input().getAttribute("aria-valuetext"), before);
  await press(input(), "Escape");
  assert.match(scrubber.renderRoot.textContent, /2025/);
});

test("the right-hand end is now only when the state says so", async () => {
  const live = await mount({...TAPE, asOf: "2026-01-05T00:00:00Z"});
  await press(live.input(), "End");
  await press(live.input(), "Enter");
  assert.deepEqual(moved(live.hook), [{name: "tape", context: {component: "history", now: true}}]);

  const ended = await mount({...TAPE, asOf: "2026-01-05T00:00:00Z", liveEnd: false});
  await press(ended.input(), "End");
  await press(ended.input(), "Enter");
  assert.deepEqual(moved(ended.hook), [{name: "tape", context: {component: "history", at: TAPE.to}}]);
});

test("no state, no window and no answer are said in words, with no track", async () => {
  for (const state of [null, "x", {}, {...TAPE, marks: [], status: "failed", from: "", to: ""}]) {
    const {scrubber, input} = await mount(state);
    assert.equal(input(), null);
    assert.match(scrubber.renderRoot.textContent, /This timeline could not be read\./);
  }
  const {scrubber, input} = await mount({...TAPE, status: "empty", to: TAPE.from, notices: [{text: "No time at all."}]});
  assert.equal(input(), null);
  assert.match(scrubber.renderRoot.textContent, /No time at all\./);
});

test("the page that a move rebuilds gives the focus to the new handle", async () => {
  const {scrubber, input, element} = await mount(TAPE);
  await slide(input(), 500);
  await press(input(), "Enter");
  element.remove();
  assert.equal(scrubber.isConnected, false);

  const rebuilt = await mount({...TAPE, asOf: TAPE.marks[0].at});
  assert.equal(rebuilt.scrubber.shadowRoot?.activeElement ?? document.activeElement, rebuilt.input());
  // Once: the next page that is drawn does not take it.
  rebuilt.element.remove();
  document.activeElement?.blur?.();
  const next = await mount(TAPE);
  assert.notEqual(next.scrubber.shadowRoot?.activeElement, next.input());
});
