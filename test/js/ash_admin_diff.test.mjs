// Admin catalog 3.57: the diffView element. What it makes of a bound state, also a
// malformed one, how lines stand beside each other, and what it asks the server. How
// it looks is in storybook/stories/components/diff_view.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {pairLines, readDiff} from "../../priv/js/ash_admin_diff.js";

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

const SAID = {context: "The same", added: "Added", removed: "Removed", unknown: "Not known whether it differs"};
const line = (kind, left, right, more = {}) => ({kind, said: SAID[kind], left, right, notes: [], receipt: [], ...more});
const LINES = [
  line("context", "a", "a"),
  line("removed", "b", null),
  line("removed", "c", null),
  line("added", null, "d", {receipt: [{address: "d-1"}]}),
  line("unknown", "e", null),
];
const DIFF = {
  status: "ok",
  notices: [],
  title: "Engine",
  left: {label: "Before", link: [{href: "/before", text: "Open page"}]},
  right: {label: "After", link: []},
  counts: "Lines added: 1, removed: 2, not known: 1",
  id: "engine",
  fingerprint: "MQ==",
  opened: "MQ==",
  hunks: [{key: "0", header: "Parts", notes: [], lines: LINES}],
};
const RECEIPT = {label: "Where this line came from", action: "context_select", context: {context: "receipt"}};

test("a state that is no comparison is not one without differences", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {status: "fine"}, {hunks: []}]) assert.equal(readDiff(value), null);
  assert.deepEqual(readDiff({status: "ok"}).hunks, []);
});

test("a line that does not say what its kind says is not known", () => {
  const odd = [
    line("context", "a", "b"),
    line("context", "a", null),
    line("context", null, null),
    line("added", "a", "a"),
    line("removed", null, "a"),
    line("changed", "a", "a"),
    line("removed", 7, null),
    {},
    null,
    "a",
  ];
  const [hunk] = readDiff({...DIFF, hunks: [{lines: odd}]}).hunks;
  assert.equal(hunk.lines.length, odd.length);
  for (const each of hunk.lines) assert.deepEqual([each.kind, each.said], ["unknown", "Not known whether it differs"]);
  assert.deepEqual([hunk.lines[0].left, hunk.lines[0].right], ["a", "b"]);
});

test("lines taken out stand beside the ones put in after them", () => {
  const names = pairLines(readDiff(DIFF).hunks[0].lines).map(({left, right}) => [left?.kind, right?.kind]);
  assert.deepEqual(names, [
    ["context", "context"],
    ["removed", "added"],
    ["removed", undefined],
    ["unknown", "unknown"],
  ]);
  assert.deepEqual(
    pairLines([line("added", null, "a"), line("removed", "b", null)]).map(({left, right}) => [left?.left, right?.right]),
    [
      [undefined, "a"],
      ["b", undefined],
    ],
  );
  assert.deepEqual(pairLines([]), []);
});

async function mount(diff, props = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["diff"]},
          {id: "diff", component: "diffView", label: "What changes", diff: {"@path": "/diff/comparison"}, ...props},
        ],
        dataModel: {diff: {comparison: diff}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const view = deep(element, "ash-admin-diff-view");
  const sent = [];
  view.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push([functionCall.args.name, functionCall.args.context]);
    return Promise.resolve({});
  };
  const write = async (value) => {
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path: "/diff/comparison", value}}]);
    await settle();
  };
  return {root: view.renderRoot, sent, write};
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
const rows = (root) => [...root.querySelectorAll("tbody tr:not(.part)")];
const button = (root, name) => [...root.querySelectorAll("button")].find((each) => words(each) === name);

test("side by side, each kind of line is said in words", async () => {
  const {root} = await mount(DIFF);
  assert.equal(rows(root).length, 4);
  assert.deepEqual(
    rows(root).map((row) => [...row.children].map((cell) => cell.dataset.kind)),
    [
      ["context", "context"],
      ["removed", "added"],
      ["removed", "none"],
      ["unknown", "unknown"],
    ],
  );
  assert.match(words(rows(root)[1]), /Removed: b.*Added: d/);
  assert.match(words(rows(root)[3]), /Not known whether it differs/);
  assert.equal(root.querySelector("thead a").getAttribute("href"), "/before");
  assert.equal(button(root, "Side by side").getAttribute("aria-pressed"), "true");
});

test("one below the other, a line that is not known says which side has what", async () => {
  const {root, write} = await mount(DIFF);
  button(root, "One below the other").click();
  await settle();
  assert.equal(rows(root).length, 5);
  assert.match(words(rows(root)[4]), /Not known whether it differs ?Before ?e/);
  assert.doesNotMatch(words(rows(root)[4]), /After/);
  // The choice is the reader's, whatever is written.
  await write({...DIFF, hunks: [{lines: LINES.slice(0, 2)}]});
  assert.equal(rows(root).length, 2);
  assert.equal(button(root, "One below the other").getAttribute("aria-pressed"), "true");
});

test("what there is to say is said, and a comparison that cannot be read too", async () => {
  const {root, write} = await mount({...DIFF, notices: [{text: "This changed since you opened it."}]});
  const said = () => words(root.querySelector('[role="status"]'));
  assert.equal(said(), "This changed since you opened it.");
  await write({...DIFF, status: "failed", notices: [{text: "No."}], hunks: []});
  assert.equal(said(), "No.");
  assert.equal(root.querySelector("table"), null);
  for (const value of [null, {hunks: []}]) {
    await write(value);
    assert.equal(said(), "This could not be compared.");
  }
});

test("a line with a receipt has one button, and only on a surface with receipts", async () => {
  const same = line("context", "a", "a", {receipt: [{address: "a-1"}]});
  const {root, sent} = await mount({...DIFF, hunks: [{lines: [same, ...LINES]}]}, {receiptAction: RECEIPT});
  const buttons = [...root.querySelectorAll("table button")];
  assert.equal(buttons.length, 2);
  buttons[1].click();
  await settle();
  assert.deepEqual(sent, [["context_select", {context: "receipt", value: "d-1"}]]);

  const without = await mount(DIFF);
  assert.equal(without.root.querySelector("table button"), null);
});

test("text is text, with its spaces, and no link runs a script", async () => {
  const nasty = "  <img src=x onerror=alert(1)>\n\t**x**";
  const {root} = await mount({
    ...DIFF,
    left: {label: "<b>x</b>", link: [{href: "javascript:x", text: "x"}]},
    hunks: [{header: "<i>h</i>", lines: [line("added", null, nasty)]}],
  });
  assert.equal(root.querySelector("img, b, i, thead a"), null);
  assert.equal(root.querySelector("pre").textContent, nasty);
});
