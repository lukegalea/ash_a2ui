// Admin catalog 3.58: the graphView element. What it makes of a bound state, also a
// malformed one, what it gives the engine to draw, and what it asks the server. How it
// looks is in storybook/stories/components/graph_view.stories.js, with the real engine.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {drawingElements, edgesByEnds, readGraph} from "../../priv/js/ash_admin_graph.js";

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

const node = (key, more = {}) => ({key, label: key, said: "Job", tone: "neutral", unresolved: false, select: [{id: `${key}-id`}], ...more});
const edge = (from, to, more = {}) => ({from, to, label: "Feeds", said: "Feeds (observed)", contains: false, observed: true, ...more});
const NO_MATRIX = {rows: [], columns: [], notices: []};
const entry = (key) => ({
  key,
  path: [key],
  label: key,
  badge: {text: "Job", tone: "neutral"},
  assurance: "",
  stale: "",
  meta: [{label: "Feeds", text: "b (observed)"}],
  state: "leaf",
  notes: [],
  toggle: [],
  select: [{id: `${key}-id`}],
  link: [],
  nodes: [],
});
const GRAPH = {
  status: "ok",
  notices: [],
  counts: "Nodes: 3, connections: 2, not resolved: 1",
  nodes: [node("a"), node("b"), node("lost", {unresolved: true, select: []})],
  edges: [edge("a", "b"), edge("b", "lost", {observed: false, said: "Feeds (declared, not observed)"})],
  matrix: NO_MATRIX,
  outline: {status: "ok", notices: [], open: [], nodes: [entry("a"), entry("b"), entry("lost")]},
};
const WORDS = {unresolved: "Not resolved"};

test("a state that is no graph is not an empty one", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {status: "fine"}, {nodes: []}]) assert.equal(readGraph(value), null);
  assert.deepEqual(readGraph({status: "ok"}).nodes, []);
});

test("a node that does not say whether it is resolved is not, and an edge is declared until it says", () => {
  const state = readGraph({
    ...GRAPH,
    nodes: [node("a", {unresolved: undefined}), node("a"), {label: "no key"}, null, node("b")],
    edges: [edge("a", "b", {observed: "yes"}), edge("a", "gone"), null],
  });
  assert.deepEqual(
    state.nodes.map((each) => [each.key, each.unresolved]),
    [
      ["a", true],
      ["b", false],
    ],
  );
  assert.deepEqual(
    state.edges.map((each) => each.observed),
    [false],
  );
});

test("the engine is given every node, and the unresolved ones in a group that says how many", () => {
  const elements = drawingElements(readGraph(GRAPH), WORDS);
  const [group, a, , lost, first, second] = elements;
  assert.equal(elements.length, 6);
  assert.deepEqual(group, {data: {id: "unresolved", label: "Not resolved: 1"}, classes: "group"});
  assert.deepEqual(a, {data: {id: "a", label: "a\nJob", tone: "neutral"}, classes: ""});
  assert.equal(lost.data.parent, "unresolved");
  assert.equal(lost.classes, "unresolved");
  assert.deepEqual([first.data.observed, second.data.observed], [true, false]);

  const [long] = drawingElements(readGraph({...GRAPH, nodes: [node("a", {label: "x".repeat(90)})], edges: []}), WORDS);
  assert.equal(long.data.label.split("\n")[0], `${"x".repeat(20)}\u200b${"x".repeat(20)}\u200bxxx…`);
});

test("a node's mark is drawn when it is one, and an unresolved node is unknown whatever it says", () => {
  const state = readGraph({
    ...GRAPH,
    nodes: [
      node("a", {mark: "proposed"}),
      node("b", {mark: "certain"}),
      node("c"),
      node("lost", {unresolved: true, mark: "admitted", select: []}),
    ],
    edges: [],
  });
  assert.deepEqual(
    state.nodes.map((each) => [each.key, each.mark]),
    [["a", "proposed"], ["b", null], ["c", null], ["lost", "unknown"]],
  );
  const [, a, b, , lost] = drawingElements(state, WORDS);
  assert.equal(a.data.mark, "proposed");
  assert.equal("mark" in b.data, false);
  assert.equal(lost.data.mark, "unknown");
});

test("edges are found by their ends, however many there are", () => {
  const byEnds = edgesByEnds(readGraph({...GRAPH, edges: [edge("a", "b"), edge("a", "b"), edge("b", "a")]}).edges);
  assert.equal(byEnds.get("a").get("b").length, 2);
  assert.equal(byEnds.get("b").get("a").length, 1);
  assert.equal(byEnds.get("lost")?.get("a"), undefined);
});

// Stands in for ash_a2ui_graph.js: what it was asked to draw. One for all tests, as the
// catalog loads its engine once.
const engine = {
  layered: () => {},
  create: (options) => {
    if (engine.broken) throw new Error("no canvas");
    engine.options = options;
    return {
      draw: (elements) => engine.drawn.push(elements),
      select: (key) => engine.selected.push(key),
      restyle: () => {},
      destroy: () => {},
    };
  },
};
globalThis.__testGraphEngine = engine;

async function mount(graph, {selected = "", broken = false} = {}) {
  Object.assign(engine, {drawn: [], selected: [], broken});
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["graph"]},
          {
            id: "graph",
            component: "graphView",
            label: "What feeds what",
            graph: {"@path": "/graph/jobs"},
            selected: {"@path": "/context/job/value"},
            selectAction: {action: "context_select", context: {context: "job"}},
            child: "outline",
          },
          {id: "outline", component: "treeView", label: "As a list", tree: {"@path": "/graph/jobs/outline"}},
        ],
        dataModel: {graph: {jobs: graph}, context: {job: {value: selected}}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const view = deep(element, "ash-admin-graph-view");
  const sent = [];
  view.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push([functionCall.args.name, functionCall.args.context]);
    return Promise.resolve({});
  };
  const write = async (path, value) => {
    hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);
    await settle();
  };
  return {root: view.renderRoot, sent, write};
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
const button = (root, name) => [...root.querySelectorAll("button")].find((each) => words(each) === name);

test("the picture is hidden from assistive technology, and the outline beside it has every node", async () => {
  const {root} = await mount(GRAPH);
  assert.equal(engine.drawn.length, 1);
  assert.equal(engine.options.wheelZoom, false);
  assert.equal(root.querySelector(".canvas").getAttribute("aria-hidden"), "true");
  assert.equal(root.querySelector(".canvas button"), null);
  const outline = deep(root, '[role="tree"]');
  assert.equal(outline.querySelectorAll('[role="treeitem"]').length, 3);
  assert.deepEqual([...root.querySelectorAll(".legend li")].map(words), ["Observed", "Declared, not observed"]);
});

test("a node chosen in the picture is sent once, and one that cannot be is only lit", async () => {
  const {sent, write} = await mount(GRAPH, {selected: "b-id"});
  assert.equal(engine.selected.at(-1), "b");
  engine.options.onSelect("a");
  assert.deepEqual(sent, [["context_select", {context: "job", value: "a-id"}]]);
  await write("/context/job", {value: "a-id"});
  assert.equal(engine.selected.at(-1), "a");
  engine.options.onSelect("a");
  engine.options.onSelect("lost");
  assert.equal(engine.selected.at(-1), "lost");
  assert.equal(sent.length, 1);
  engine.options.onClear();
  assert.equal(engine.selected.at(-1), "a");
});

test("the same answer again leaves the picture, another one is drawn", async () => {
  const {write} = await mount(GRAPH);
  await write("/graph/jobs", structuredClone(GRAPH));
  assert.equal(engine.drawn.length, 1);
  await write("/graph/jobs", {...GRAPH, nodes: [...GRAPH.nodes, node("new")]});
  assert.equal(engine.drawn.length, 2);
});

test("when nothing can be drawn the outline is there alone", async () => {
  const warn = console.warn;
  console.warn = () => {};
  try {
    const {root} = await mount(GRAPH, {broken: true});
    assert.equal(root.querySelector(".body").dataset.drawn, "false");
    assert.ok(root.querySelector(".body > [hidden] .canvas"));
    assert.ok(deep(root, '[role="tree"]'));
  } finally {
    console.warn = warn;
  }
});

test("a large graph has a table, with both kinds of connection in words", async () => {
  const matrix = {rows: ["a", "b"], columns: ["b", "lost"], notices: [{text: "The table is cut."}]};
  const {root, write} = await mount({...GRAPH, matrix});
  assert.equal(root.querySelector("table"), null);
  button(root, "Table").click();
  await settle();
  const cells = [...root.querySelectorAll("tbody tr")].map((row) => [...row.children].map(words));
  assert.deepEqual(cells, [
    ["a", "●Feeds (observed)", ""],
    ["b", "", "○Feeds (declared, not observed)"],
  ]);
  assert.match(words(root), /The table is cut\./);
  // A smaller graph has none, and is a picture again.
  await write("/graph/jobs", GRAPH);
  assert.equal(root.querySelector("table"), null);
  assert.equal(button(root, "Table"), undefined);
});

test("one that could not be read says so, and draws nothing", async () => {
  for (const value of [null, {nodes: []}]) {
    const {root} = await mount(value);
    assert.match(words(root.querySelector('[role="status"]')), /This graph could not be read\./);
    assert.equal(root.querySelector(".canvas"), null);
    assert.equal(engine.drawn.length, 0);
  }
});

test("labels are text", async () => {
  const label = "<img src=x onerror=alert(1)>";
  const matrix = {rows: ["a"], columns: ["a"], notices: []};
  const {root} = await mount({...GRAPH, nodes: [node("a", {label})], edges: [edge("a", "a", {said: label})], matrix});
  button(root, "Table").click();
  await settle();
  assert.equal(root.querySelector("img"), null);
  assert.equal(words(root.querySelector("tbody th")), label);
});
