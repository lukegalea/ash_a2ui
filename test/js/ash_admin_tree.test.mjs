// Admin catalog 3.56: the treeView element. What it makes of a bound state, also a
// malformed one, what the keyboard does, and what it asks the server. How it looks
// is in storybook/stories/components/tree_view.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {findByName, openPaths, readTree, visibleNodes} from "../../priv/js/ash_admin_tree.js";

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

const node = (path, more = {}) => ({
  key: JSON.stringify(path),
  path,
  label: path.at(-1),
  badge: {text: "", tone: "neutral"},
  assurance: "",
  stale: "",
  meta: [],
  state: "closed",
  notes: [],
  toggle: [],
  select: [{id: path.at(-1)}],
  link: [],
  nodes: [],
  ...more,
});
const open = (path, nodes, more = {}) => node(path, {state: "open", nodes, ...more});
const FAILED = {
  state: "failed",
  notes: [{text: "What is below this could not be read."}],
  toggle: [{to: "open", text: "Try again", path: ["hull"]}],
};
const TREE = {
  status: "ok",
  notices: [],
  open: [["engine"]],
  nodes: [
    open(["engine"], [node(["engine", "pump"]), node(["engine", "seal"], {state: "leaf", select: []})]),
    node(["hull"], FAILED),
    node(["mast"]),
  ],
};

test("a state that is no tree is not an empty one", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {status: "fine"}]) assert.equal(readTree(value), null);
  assert.deepEqual(readTree({status: "ok"}).nodes, []);
  // Nothing of a failed tree is drawn, whatever came with it.
  assert.deepEqual(readTree({...TREE, status: "failed"}).nodes, []);
});

test("an entry that cannot be told from another is not drawn twice, and an odd state is no leaf to open", () => {
  const twice = readTree({...TREE, nodes: [node(["a"]), node(["a"]), {label: "no path"}, null, node(["b"], {state: "x"})]});
  assert.deepEqual(
    twice.nodes.map(({label, state}) => [label, state]),
    [
      ["a", "closed"],
      ["b", "shut"],
    ],
  );
  const [scripted] = readTree({...TREE, nodes: [node(["a"], {link: [{href: "javascript:x", text: "x"}]})]}).nodes;
  assert.equal(scripted.link, null);
});

test("what is in view and what is open", () => {
  const {nodes} = readTree(TREE);
  const names = (closed) => visibleNodes(nodes, closed).map((row) => `${row.level}${row.node.label}`);
  assert.deepEqual(names(), ["1engine", "2pump", "2seal", "1hull", "1mast"]);
  const closed = new Set([nodes[0].key]);
  assert.deepEqual(names(closed), ["1engine", "1hull", "1mast"]);
  assert.deepEqual(openPaths(nodes), [["engine"], ["hull"]]);
  assert.deepEqual(openPaths(nodes, closed), [["hull"]]);

  const rows = visibleNodes(readTree({...TREE, nodes: ["Alpha", "Beta", "Bolt"].map((id) => node([id]))}).nodes);
  const found = (from, typed) => findByName(rows, rows[from].node.key, typed)?.node.label;
  assert.equal(found(0, "b"), "Beta");
  assert.equal(found(1, "b"), "Bolt");
  assert.equal(found(2, "b"), "Beta");
  assert.equal(found(1, "bo"), "Bolt");
  assert.equal(found(1, "x"), undefined);
});

async function mount(tree, props = {}, selected = "") {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["tree"]},
          {
            id: "tree",
            component: "treeView",
            label: "Parts",
            tree: {"@path": "/tree/parts"},
            selected: {"@path": "/context/part/value"},
            openAction: {action: "tree", context: {tree: "parts"}},
            selectAction: {action: "context_select", context: {context: "part"}},
            ...props,
          },
        ],
        dataModel: {tree: {parts: tree}, context: {part: {value: selected}}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const view = deep(element, "ash-admin-tree-view");
  const sent = [];
  const answers = [];
  view.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push([functionCall.args.name, functionCall.args.context]);
    return new Promise((resolve, reject) => answers.push({resolve, reject}));
  };
  const write = async (path, value) => {
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);
    await settle();
  };
  const root = view.renderRoot;
  const press = async (key) => {
    const at = root.querySelector('[role="treeitem"][tabindex="0"]');
    at.dispatchEvent(new window.KeyboardEvent("keydown", {key, bubbles: true, cancelable: true}));
    await settle();
  };
  const active = () => JSON.parse(root.querySelector('[role="treeitem"][tabindex="0"]').dataset.key).at(-1);
  return {root, sent, answers, write, press, active};
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
const item = (root, path) =>
  [...root.querySelectorAll('[role="treeitem"]')].find((each) => each.dataset.key === JSON.stringify(path));

test("the roles say what each entry is, and a failed one is not an end", async () => {
  const {root} = await mount(TREE, {}, "pump");
  const said = (path, name) => item(root, path).getAttribute(name);
  assert.equal(said(["engine"], "aria-expanded"), "true");
  assert.equal(said(["mast"], "aria-expanded"), "false");
  assert.equal(said(["hull"], "aria-expanded"), "false");
  assert.equal(said(["engine", "seal"], "aria-expanded"), null);
  assert.equal(said(["engine", "pump"], "aria-selected"), "true");
  assert.equal(said(["mast"], "aria-selected"), "false");
  assert.equal(said(["engine", "seal"], "aria-selected"), null);
  assert.deepEqual(["aria-level", "aria-posinset", "aria-setsize"].map((name) => said(["engine", "seal"], name)), ["2", "2", "2"]);
  assert.match(words(item(root, ["hull"])), /could not be read\. Try again/);
  // One entry is in the tab order: the chosen one.
  assert.equal(root.querySelectorAll('[role="treeitem"][tabindex="0"]').length, 1);
  assert.equal(said(["engine", "pump"], "tabindex"), "0");
});

test("a tree that cannot be read is said to be one", async () => {
  for (const value of [null, {nodes: []}]) {
    const {root} = await mount(value);
    assert.match(words(root), /This tree could not be read\./);
    assert.equal(root.querySelector('[role="tree"]'), null);
  }
});

test("the keyboard reaches everything", async () => {
  const {root, sent, press, active} = await mount(TREE);
  assert.equal(active(), "engine");
  await press("ArrowDown");
  assert.equal(active(), "pump");
  await press("ArrowLeft");
  assert.equal(active(), "engine");
  await press("End");
  assert.equal(active(), "mast");
  await press("ArrowDown");
  assert.equal(active(), "mast");
  await press("Home");
  await press("ArrowRight");
  assert.equal(active(), "pump");
  await press("h");
  assert.equal(active(), "hull");
  await press("Home");
  assert.deepEqual(sent, []);

  // Closing asks nothing, and opening again has it at once.
  await press("ArrowLeft");
  assert.equal(item(root, ["engine", "pump"]), undefined);
  assert.equal(item(root, ["engine"]).getAttribute("aria-expanded"), "false");
  await press("ArrowRight");
  assert.ok(item(root, ["engine", "pump"]));
  assert.deepEqual(sent, []);

  await press("ArrowRight");
  await press("Enter");
  assert.deepEqual(sent.pop(), ["context_select", {context: "part", value: "pump"}]);
  // One that cannot be chosen and not opened either.
  await press("ArrowDown");
  await press(" ");
  assert.equal(active(), "seal");
  assert.deepEqual(sent, []);
});

test("opening names what is open and being read, once, and says what came of it", async () => {
  const {root, sent, answers, write, press} = await mount(TREE);
  await press("End");
  await press("ArrowRight");
  await press("ArrowRight");
  assert.deepEqual(sent, [["tree", {tree: "parts", open: [["engine"], ["hull"]], path: ["mast"], to: "open"}]]);
  assert.equal(item(root, ["mast"]).getAttribute("aria-busy"), "true");

  // Another one before the first is answered takes the first with it.
  await press("ArrowUp");
  await press("ArrowRight");
  assert.deepEqual(sent[1][1], {tree: "parts", open: [["engine"], ["hull"], ["mast"]], path: ["hull"], to: "open"});

  const leaf = node(["mast"], {state: "leaf", notes: [{text: "There is nothing below this."}]});
  await write("/tree/parts", {...TREE, nodes: [TREE.nodes[0], TREE.nodes[1], leaf]});
  answers[0].resolve({});
  await settle();
  assert.equal(item(root, ["mast"]).getAttribute("aria-busy"), null);
  assert.equal(item(root, ["hull"]).getAttribute("aria-busy"), "true");
  assert.equal(words(root.querySelector('[role="status"]')), "mast. There is nothing below this.");

  // One that is refused can be asked for again.
  answers[1].reject(new Error("no"));
  await settle();
  root.querySelector("button").click();
  await settle();
  assert.equal(sent.length, 3);
});

test("what is closed here stays closed when the state is written again", async () => {
  const {root, write, press} = await mount(TREE);
  await press("ArrowLeft");
  await write("/tree/parts", {...TREE, nodes: [...TREE.nodes]});
  assert.equal(item(root, ["engine", "pump"]), undefined);
  await write("/tree/parts", {...TREE, nodes: TREE.nodes.slice(1)});
  assert.equal(item(root, ["hull"]).getAttribute("tabindex"), "0");
});

test("when the entry with the focus is gone it goes to the one above", async () => {
  const {write, press, active} = await mount(TREE);
  await press("ArrowDown");
  await write("/tree/parts", {...TREE, nodes: [node(["first"]), open(["engine"], [node(["engine", "new"])])]});
  assert.equal(active(), "engine");
});

test("a click on the arrow opens, one on the entry chooses, and labels are text", async () => {
  const label = "<img src=x onerror=alert(1)> **x**";
  const {root, sent} = await mount({...TREE, nodes: [node(["a"], {label})]});
  assert.equal(root.querySelector("img"), null);
  assert.equal(words(root.querySelector(".label")), label);
  root.querySelector(".twist").click();
  root.querySelector(".label").click();
  await settle();
  assert.deepEqual(sent.map(([name]) => name), ["tree", "context_select"]);
});
