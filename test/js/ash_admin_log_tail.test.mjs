// Admin catalog 3.54: the logTail element. What it draws from a bound state,
// also a malformed one, how it tells what is new from what it had, and how
// often it says so. Where it scrolls in a real browser is in
// storybook/stories/components/log_tail.stories.js.

import test, {mock} from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {alignLines, readLog, SAY_MS} from "../../priv/js/ash_admin_log_tail.js";

const realTimeout = globalThis.setTimeout;

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => realTimeout(resolve, 0));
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

const line = (text, more = {}) => ({
  at: "2026-10-17T14:03:05Z",
  level: "info",
  levelText: "Info",
  source: "web",
  text,
  ...more,
});
const lines = (from, to) => Array.from({length: to - from + 1}, (_, index) => line(`line ${from + index}`));
const LOG = {status: "ok", live: true, readout: "Live: new lines appear here", notices: [], lines: lines(1, 3)};

test("readLog keeps only what can be drawn", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {status: "fine"}, {...LOG, status: ""}]) {
    assert.equal(readLog(value), null, JSON.stringify(value));
  }
  assert.deepEqual(readLog({status: "ok"}), {status: "ok", live: false, readout: "", notices: [], lines: []});
  const odd = [null, "x", {}, {text: 7}, {text: "kept", at: 5, level: null}];
  assert.deepEqual(readLog({...LOG, lines: odd}).lines, [
    {at: "", level: "", levelText: "", source: "", text: "kept"},
  ]);
});

test("readLog keeps at most `limit` lines, the newest", () => {
  assert.deepEqual(readLog({...LOG, lines: lines(1, 9)}, 2).lines.map(({text}) => text), ["line 8", "line 9"]);
});

test("alignLines tells what went from the start and what came at the end", () => {
  assert.deepEqual(alignLines([], lines(1, 3)), {dropped: 0, added: 3});
  assert.deepEqual(alignLines(lines(1, 3), lines(1, 3)), {dropped: 0, added: 0});
  assert.deepEqual(alignLines(lines(1, 3), lines(1, 5)), {dropped: 0, added: 2});
  assert.deepEqual(alignLines(lines(1, 3), lines(2, 4)), {dropped: 1, added: 1});
  assert.deepEqual(alignLines(lines(1, 3), lines(8, 9)), {dropped: 3, added: 2});
  assert.deepEqual(alignLines(lines(1, 3), []), {dropped: 3, added: 0});
});

async function mount(log = LOG, props = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["log"]},
          {id: "log", component: "logTail", label: "Output", log: {"@path": "/log_tail/output"}, ...props},
        ],
        dataModel: {log_tail: {output: log}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const root = deep(element, "ash-admin-log-tail").renderRoot;
  const write = async (value) => {
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path: "/log_tail/output", value}}]);
    await settle();
  };
  return {root, write};
}

const words = (root) => root.textContent.replace(/\s+/g, " ").trim();
const texts = (root) => [...root.querySelectorAll("li.line .text")].map(words);

test("a log that cannot be read is said to be one, never drawn as an empty one", async () => {
  for (const log of [null, "x", {status: "fine"}, {lines: lines(1, 2)}]) {
    const {root} = await mount(log);
    assert.match(words(root), /This log could not be read\./);
    assert.equal(root.querySelector("section").dataset.status, "failed");
    assert.equal(root.querySelector("[role=log]"), null);
  }
});

test("the notices are drawn whatever the status is", async () => {
  for (const status of ["ok", "none", "empty", "failed"]) {
    const {root} = await mount({...LOG, status, notices: [{text: "Something."}]});
    assert.match(words(root), /Something\./);
  }
});

test("text is text", async () => {
  const {root} = await mount({...LOG, lines: [line("<img src=x onerror=alert(1)> <b>bold</b>", {source: "<i>web</i>"})]});
  assert.deepEqual(texts(root), ["<i>web</i> <img src=x onerror=alert(1)> <b>bold</b>"]);
  assert.equal(root.querySelector("img, b, i"), null);
});

test("an append replaces the lines, and words over them leave them", async () => {
  const {root, write} = await mount();
  await write({...LOG, lines: lines(2, 5)});
  assert.deepEqual(texts(root), ["web line 2", "web line 3", "web line 4", "web line 5"]);

  await write({...LOG, status: "failed", notices: [{text: "New lines could not be read."}], lines: lines(2, 5)});
  assert.equal(root.querySelector("section").dataset.status, "failed");
  assert.match(words(root), /New lines could not be read\./);
  assert.equal(texts(root).length, 4);
});

test("a limit bounds what is drawn, whatever was sent", async () => {
  const {root} = await mount({...LOG, lines: lines(1, 50)}, {limit: 4});
  assert.equal(texts(root).length, 4);
});

test("the lines are not live for a screen reader, and their number is said once in a while", async () => {
  mock.timers.enable({apis: ["setTimeout"]});
  try {
    const {root, write} = await mount();
    const log = root.querySelector("[role=log]");
    assert.equal(log.getAttribute("aria-live"), "off");
    assert.equal(log.getAttribute("tabindex"), "0");
    const said = () => words(root.querySelector("[data-said]"));

    for (let last = 4; last <= 23; last++) await write({...LOG, lines: lines(1, last)});
    assert.equal(said(), "");
    mock.timers.tick(SAY_MS);
    await settle();
    assert.equal(said(), "New lines: 20");
    mock.timers.tick(SAY_MS * 5);
    await settle();
    assert.equal(said(), "New lines: 20");
  } finally {
    mock.timers.reset();
  }
});
