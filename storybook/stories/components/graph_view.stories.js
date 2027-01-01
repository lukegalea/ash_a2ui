import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

export default {title: "Catalog/graphView", ...componentMeta("graphView")};

const HOW = {true: "observed", false: "declared, not observed"};
const node = (key, label, said, more = {}) => ({key, label, said, tone: "neutral", unresolved: false, select: [{id: key}], ...more});
const edge = (from, to, label, observed = true, more = {}) => ({
  from,
  to,
  label,
  said: `${label} (${HOW[observed]})`,
  contains: false,
  observed,
  ...more,
});
const contains = (from, to) => edge(from, to, "Contains", false, {contains: true});

// The state as the server writes it: the outline has the same nodes and edges in words.
function state(nodes, edges, more = {}) {
  const labels = new Map(nodes.map((each) => [each.key, each.label]));
  const how = (each) => `(${HOW[each.observed]})`;
  const entry = (each, path, below = []) => ({
    key: each.key,
    path: [...path, each.key],
    label: each.label,
    badge: {text: each.said, tone: each.tone},
    assurance: "",
    stale: "",
    meta: edges.flatMap((one) => [
      ...(one.from === each.key && !one.contains ? [{label: one.label, text: `${labels.get(one.to)} ${how(one)}`}] : []),
      ...(one.to === each.key ? [{label: `${one.label}, from`, text: `${labels.get(one.from)} ${how(one)}`}] : []),
    ]),
    state: below.length > 0 ? "open" : "leaf",
    notes: [],
    toggle: [],
    select: each.select,
    link: [],
    nodes: below.map((one) => entry(one, [...path, each.key])),
  });
  const inside = new Map(edges.filter((one) => one.contains).map((one) => [one.to, one.from]));
  const lost = nodes.filter((each) => each.unresolved);
  const known = nodes.filter((each) => !each.unresolved);
  const group = node("group", `Not resolved: ${lost.length}`, "", {select: []});
  return {
    status: "ok",
    notices: [],
    counts: `Nodes: ${nodes.length}, connections: ${edges.length}, not resolved: ${lost.length}`,
    nodes,
    edges,
    matrix: {rows: [], columns: [], notices: []},
    outline: {
      status: "ok",
      notices: [],
      open: [],
      nodes: [
        ...known
          .filter((each) => !inside.has(each.key))
          .map((each) => entry(each, [], known.filter((one) => inside.get(one.key) === each.key))),
        ...(lost.length > 0 ? [entry(group, [], lost)] : []),
      ],
    },
    ...more,
  };
}

const JOBS = state(
  [
    node("billing", "Billing", "System"),
    node("reports", "Reports", "System"),
    node("load", "Load invoices", "Job, In order", {tone: "success"}),
    node("match", "Match payments", "Job, Needs attention", {tone: "warning"}),
    node("monthly", "Monthly report", "Job, Problem", {tone: "danger"}),
    node("ledger", "ledger_v2", "Unknown, Table, Not resolved", {unresolved: true, select: [], mark: "unknown"}),
    node("archive", "archive", "Unknown, Not resolved", {unresolved: true, select: [], mark: "unknown"}),
  ],
  [
    contains("billing", "load"),
    contains("billing", "match"),
    contains("reports", "monthly"),
    edge("load", "match", "Feeds"),
    edge("match", "monthly", "Feeds"),
    edge("match", "ledger", "Writes to", false),
    edge("archive", "monthly", "Feeds", false),
  ],
);

const story = (graph, {args = {}, selected = "", play, ...parameters} = {}) => ({
  args: {
    label: "What feeds what",
    graph: at("/graph/jobs"),
    selected: at("/context/job/value"),
    selectAction: {action: "context_select", context: {context: "job"}},
    child: "outline",
    ...args,
  },
  parameters: {
    data: {graph: {jobs: graph}, context: {job: {value: selected}}},
    children: [
      {
        id: "outline",
        component: "treeView",
        label: "As a list",
        tree: at("/graph/jobs/outline"),
        selected: at("/context/job/value"),
        selectAction: {action: "context_select", context: {context: "job"}},
      },
    ],
    ...parameters,
  },
  ...(play ? {play} : {}),
});

const view = (root) => deepElements(root).find((element) => element.localName === "ash-admin-graph-view");
const button = (root, name) => deepElements(root).find((element) => element.matches("button") && textOf(element) === name);
const says = (...words) => async ({canvasElement}) => {
  const text = textOf(await drawn(canvasElement));
  for (const each of words) await expect(text).toContain(each);
};

// The live Cytoscape instance, once it has drawn.
async function picture(root) {
  await waitFor(() => expect(view(root)?._drawing?.cy?.nodes().length).toBeGreaterThan(0), {timeout: 10_000});
  return view(root)._drawing.cy;
}

// Nothing stands on something else, and everything is in view.
async function readable(cy, {lines = true} = {}) {
  const boxes = cy
    .nodes()
    .filter((each) => !each.isParent())
    .map((each) => ({id: each.id(), ...each.boundingBox({includeLabels: false, includeOverlays: false})}));
  // One check for all pairs: each `expect` in a story is a recorded step, and 61 nodes are 1830 pairs.
  const meeting = boxes.flatMap((a, index) =>
    boxes
      .slice(index + 1)
      .filter((b) => !(a.x2 <= b.x1 || b.x2 <= a.x1 || a.y2 <= b.y1 || b.y2 <= a.y1))
      .map((b) => `${a.id} on ${b.id}`),
  );
  await expect(meeting).toEqual([]);
  // No line passes behind a node that is not one of its ends.
  for (const edge of cy.edges("[!contains]")) {
    const [a, b] = [edge.sourceEndpoint(), edge.targetEndpoint()];
    const over = edge.controlPoints()?.[0] ?? {x: (a.x + b.x) / 2, y: (a.y + b.y) / 2};
    const ends = [edge.source().id(), edge.target().id()];
    const others = cy.nodes().filter((each) => !each.isParent() && !ends.includes(each.id()));
    const at = (t, axis) => (1 - t) ** 2 * a[axis] + 2 * t * (1 - t) * over[axis] + t ** 2 * b[axis];
    const behind = others.filter((each) => {
      const box = each.boundingBox({includeLabels: false, includeOverlays: false});
      return Array.from({length: 41}, (_, step) => step / 40).some(
        (t) => at(t, "x") > box.x1 && at(t, "x") < box.x2 && at(t, "y") > box.y1 && at(t, "y") < box.y2,
      );
    });
    if (lines) await expect(behind.map((each) => `${ends.join(" to ")} behind ${each.id()}`)).toEqual([]);
  }
  const all = cy.elements().renderedBoundingBox();
  await expect(all.x1).toBeGreaterThanOrEqual(-1);
  await expect(all.x2).toBeLessThanOrEqual(cy.width() + 1);
}

/** What is only declared is dashed. What could not be resolved has a group of its own. */
export const Default = story(JOBS, {
  selected: "match",
  play: async ({canvasElement}) => {
    const cy = await picture(canvasElement);
    await readable(cy);
    await expect(cy.getElementById("match").hasClass("selected")).toBe(true);
    await expect(cy.getElementById("ledger").parent().data("label")).toBe("Not resolved: 2");
    // Containment first: what contains stands above what it contains.
    await expect(cy.getElementById("billing").position("y")).toBeLessThan(cy.getElementById("load").position("y"));
    await expect(cy.getElementById("load").position("y")).toBeLessThan(cy.getElementById("ledger").position("y"));
    const style = (name, index) => cy.edges()[index].style(name);
    await expect([style("line-style", 3), style("line-style", 5)]).toEqual(["solid", "dashed"]);
  },
});

// A page with a flow lets nothing scroll inside it. The drawing is not something that scrolls: it keeps its height.
const flowing = (flow) =>
  story(JOBS, {
    wrap: [{component: "entityPage", title: "Case", flow}],
    play: async ({canvasElement}) => {
      const cy = await picture(canvasElement);
      await expect(view(canvasElement).renderRoot.querySelector(".drawing").clientHeight).toBeGreaterThan(300);
      await waitFor(() => expect(cy.height()).toBeGreaterThan(300));
      const outline = view(canvasElement).renderRoot.querySelector(".outline");
      await expect(getComputedStyle(outline).maxHeight).toBe("none");
    },
  });

export const InAFlowingPage = flowing("page");
export const InAFittedPage = flowing("fit");

/** Choosing a node in the picture, and in the outline. */
export const Choosing = {
  ...story(JOBS, {args: {onAction: fn()}}),
  play: async ({canvasElement, args}) => {
    const cy = await picture(canvasElement);
    cy.getElementById("load").emit("tap");
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    await expect(args.onAction.mock.calls[0][0].context.value).toBe("load");
    // One that is not resolved has nothing to open: it is only lit.
    cy.getElementById("ledger").emit("tap");
    await expect(cy.getElementById("ledger").hasClass("selected")).toBe(true);
    const items = deepElements(canvasElement).filter((element) => element.matches("[role=treeitem]"));
    items.find((element) => textOf(element).startsWith("Match payments")).focus();
    await userEvent.keyboard("{Enter}");
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(2));
  },
};

// 3.109: how far each node is settled, with its word first.
const MARKED = state(
  [
    node("run", "Nightly run", "Admitted, Run, In order", {tone: "success", mark: "admitted"}),
    node("load", "Load invoices", "Proposed, Job", {mark: "proposed"}),
    node("match", "Match payments", "Conflicting, Job, Needs attention", {tone: "warning", mark: "conflicting"}),
    node("report", "Monthly report", "Stale, Job", {mark: "stale"}),
    node("ledger", "ledger_v2", "Unknown, Dataset, Not resolved", {unresolved: true, select: [], mark: "unknown"}),
  ],
  [
    edge("run", "load", "Runs"),
    edge("run", "match", "Runs"),
    edge("load", "match", "Feeds"),
    edge("match", "report", "Feeds"),
    edge("ledger", "load", "Read by", false),
  ],
);

/** Marked nodes: a solid, dashed, double or dotted outline, hatching for what is unknown, and always the word. */
export const MarkedNodes = {
  name: "Marked nodes",
  ...story(MARKED),
  play: async ({canvasElement}) => {
    const cy = await picture(canvasElement);
    await readable(cy, {lines: false});
    const border = (id) => cy.getElementById(id).style("border-style");
    await expect(["run", "load", "match", "report", "ledger"].map(border)).toEqual([
      "solid",
      "dashed",
      "double",
      "dotted",
      "dashed",
    ]);
    await expect(cy.getElementById("ledger").style("background-image")).toContain("data:image/svg+xml");
    await says("Proposed, Job", "Unknown, Dataset, Not resolved")({canvasElement});
  },
};

// Without containment: placed by what feeds what, and round again.
const FLOW = state(
  ["Read", "Check", "Enrich", "Store", "Publish"].map((label, index) => node(`n${index}`, label, "Step")),
  [
    edge("n0", "n1", "Feeds"),
    edge("n1", "n2", "Feeds"),
    edge("n1", "n3", "Feeds"),
    edge("n2", "n3", "Feeds", false),
    edge("n3", "n4", "Feeds"),
    edge("n4", "n0", "Starts", false),
  ],
);
export const Cycle = story(FLOW, {
  play: async ({canvasElement}) => {
    const cy = await picture(canvasElement);
    await readable(cy);
    // From the first node on.
    await expect(cy.getElementById("n0").position("y")).toBeLessThan(cy.getElementById("n4").position("y"));
  },
});

const MANY = Array.from({length: 60}, (_, index) => node(`j${index}`, `Job ${index}`, "Job"));
const LARGE = state(
  [node("hub", "Nightly run", "System"), ...MANY],
  [...MANY.map((each) => contains("hub", each.key)), ...MANY.slice(1).map((each, index) => edge(`j${index}`, each.key, "Feeds", index % 3 > 0))],
);
LARGE.matrix = {rows: ["hub", ...MANY.slice(0, 59).map((each) => each.key)], columns: MANY.map((each) => each.key), notices: []};

/** More than 45 connections: lines cross, and a table is offered. */
export const Large = story(LARGE, {
  play: async ({canvasElement}) => {
    const cy = await picture(canvasElement);
    // Too many lines for all of them to go around everything.
    await readable(cy, {lines: false});
    await expect(cy.nodes().length).toBe(61);
    // In the order the host gave them.
    const [first, second] = [cy.getElementById("j0").position(), cy.getElementById("j1").position()];
    await expect(first.y).toBe(second.y);
    await expect(first.x).toBeLessThan(second.x);
  },
});
export const Table = story(LARGE, {
  play: async ({canvasElement}) => {
    await picture(canvasElement);
    await userEvent.click(button(canvasElement, "Table"));
    await waitFor(() => expect(deepElements(canvasElement).filter((element) => element.matches("tbody tr"))).toHaveLength(60));
    // Only the table scrolls.
    await expect(document.documentElement.scrollWidth).toBeLessThanOrEqual(document.documentElement.clientWidth);
  },
});

const nothing = {...JOBS, nodes: [], edges: [], counts: "", outline: {...JOBS.outline, nodes: []}};
export const Empty = story({...nothing, status: "empty", notices: [{text: "There is nothing here."}]}, {play: says("There is nothing here.")});
export const Failed = story(
  {...nothing, status: "failed", notices: [{text: "This graph could not be read."}]},
  {play: says("This graph could not be read.")},
);

/** A state that is not one is not drawn as an empty graph. */
export const Unreadable = story("nothing", {play: says("This graph could not be read.")});

const WORDS = "Reinforced stainless mounting bracket for the secondary fuel pump, as fitted after the refit";
const LONG = state(
  [
    node("a", WORDS, "A very long name for a kind of thing, Needs attention", {tone: "warning"}),
    node("b", "0123456789abcdef".repeat(6), "Job"),
    node("c", WORDS.toUpperCase(), "Unknown, Table, Not resolved", {unresolved: true, select: [], mark: "unknown"}),
  ],
  [edge("a", "b", WORDS), edge("b", "c", "Writes to", false)],
  {notices: [{text: "Only 500 of 602 nodes are shown."}]},
);
const fits = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  await picture(canvasElement);
  await expect(surface.scrollWidth).toBeLessThanOrEqual(surface.clientWidth);
};
export const LongText = story(LONG, {play: fits});
export const Narrow = story(LONG, {width: 360, play: fits});
