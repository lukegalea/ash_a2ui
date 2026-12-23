/**
 * The graph engine of the admin catalog's `graphView`, as its own bundle.
 *
 * It is the one place Cytoscape and dagre are imported for a `graphView`, which loads
 * it only when a graph appears on a surface, through the `loadGraph` dependency of
 * `createAshAdminCatalog`. The host owns both npm dependencies (`cytoscape` and
 * `@dagrejs/dagre`, MIT, like `lit` and `mermaid`), and bundles this file separately from
 * app.js:
 *
 *   1. An ESM bundle with code splitting (`esbuild --format=esm --splitting`):
 *        loadGraph: () => import("../../deps/ash_a2ui/priv/js/ash_a2ui_graph.js")
 *
 *   2. A classic (IIFE) app.js: a second esbuild entry point, its URL external:
 *        loadGraph: () => import("/assets/js/ash_a2ui_graph.js").then(() => window.AshA2uiGraph)
 *
 * It needs no `unsafe-eval`, no `blob:` and no worker. Cytoscape adds one inline style rule, which a strict
 * `style-src` refuses; the graph is drawn without it.
 */

import dagre from "@dagrejs/dagre";
import cytoscape from "cytoscape";

import {GraphDrawing, LAYOUT_BOX, wrapLevels} from "./ash_a2ui_graph_engine.js";

// Room for the words of a line between two nodes beside each other.
const NODE_GAP = 72;
const RANK_GAP = 56;

// How far a line is bent to go around a node, tried in this order.
const BEND = 44;
const BENDS = [0, ...Array.from({length: 8}, (_, index) => [(index + 1) * BEND, -(index + 1) * BEND]).flat()];
const CLEARANCE = 8;
// With more lines than this there is no way around everything.
const MOST_BENT = 200;

/**
 * Places the nodes: containment first. Where nodes are contained by others, that
 * decides where they stand, and their other edges are drawn over it. Nodes without
 * containment are placed by the edges they have. A level that is too wide is wrapped, and
 * what stands in a group (the unresolved nodes) comes below everything else.
 */
export function layered(cy) {
  const grouped = cy.nodes().filter((node) => node.isChild());
  const placed = cy.nodes().filter((node) => !node.isChild() && !node.isParent());
  const levels = ranks(placed);
  if (grouped.length > 0) levels.push({nodes: grouped.toArray()});
  wrapLevels(cy, levels);
  bendAround(cy);
}

/**
 * A line that passes behind a node reads as two lines, one to it and one from it. Such
 * a line is bent around what it has nothing to do with, where there is a way: its `bend`
 * is the distance of the control point (see `edge[bend]` in the stylesheet).
 */
function bendAround(cy) {
  const edges = cy.edges().filter((edge) => !edge.data("contains") && !edge.isLoop());
  if (edges.length > MOST_BENT) return;
  const boxes = cy
    .nodes()
    .filter((node) => !node.isParent())
    .map((node) => {
      const {x, y} = node.position();
      const [w, h] = [node.width() / 2 + CLEARANCE, node.height() / 2 + CLEARANCE];
      return {id: node.id(), x1: x - w, x2: x + w, y1: y - h, y2: y + h};
    });
  const taken = new Set();

  cy.batch(() => {
    edges.forEach((edge) => {
      const ends = [edge.source().id(), edge.target().id()];
      const others = boxes.filter(({id}) => !ends.includes(id));
      const bend = BENDS.find((each) => {
        if (each !== 0 && taken.has([...ends, each].join())) return false;
        const points = curve(edge.source().position(), edge.target().position(), each);
        return points.every(({x, y}) => others.every((box) => x < box.x1 || x > box.x2 || y < box.y1 || y > box.y2));
      });
      if (!bend) return;
      taken.add([...ends, bend].join());
      edge.data("bend", bend);
    });
  });
}

// Points on the line that Cytoscape draws from `a` to `b` with one control point.
function curve(a, b, bend) {
  const [dx, dy] = [b.x - a.x, b.y - a.y];
  const length = Math.hypot(dx, dy) || 1;
  const control = {x: (a.x + b.x) / 2 - (dy / length) * bend, y: (a.y + b.y) / 2 + (dx / length) * bend};
  const steps = Math.ceil(length / 12);
  return Array.from({length: steps + 1}, (_, index) => {
    const t = index / steps;
    const at = (from, over, to) => (1 - t) ** 2 * from + 2 * t * (1 - t) * over + t ** 2 * to;
    return {x: at(a.x, control.x, b.x), y: at(a.y, control.y, b.y)};
  });
}

function ranks(placed) {
  if (placed.length === 0) return [];
  const graph = new dagre.graphlib.Graph({multigraph: true});
  graph.setGraph({nodesep: NODE_GAP, ranksep: RANK_GAP});
  graph.setDefaultEdgeLabel(() => ({}));
  placed.forEach((node) => graph.setNode(node.id(), {width: node.width(), height: node.height()}));

  const among = placed.edgesWith(placed).filter((edge) => !edge.isLoop());
  const containment = among.filter("[?contains]");
  const inside = containment.connectedNodes();
  among.forEach((edge) => {
    const [from, to] = [edge.source(), edge.target()];
    if (!edge.data("contains") && inside.contains(from) && inside.contains(to)) return;
    graph.setEdge(from.id(), to.id(), {}, edge.id());
  });
  dagre.layout(graph);
  const width = graph.graph().width || 0;

  const byRank = new Map();
  placed.forEach((node) => {
    const at = graph.node(node.id());
    const key = Math.round(at.y);
    if (!byRank.has(key)) byRank.set(key, []);
    // Where nothing else decides, dagre puts what came first to the right. Its mirror
    // image has the order of the host.
    byRank.get(key).push({node, x: width - at.x});
  });
  const offset = (LAYOUT_BOX.x1 + LAYOUT_BOX.x2 - width) / 2;
  return [...byRank.entries()]
    .sort(([a], [b]) => a - b)
    .map(([, row]) => {
      row.sort((a, b) => a.x - b.x);
      // Where dagre put them, if they fit: under what they belong to.
      return {nodes: row.map(({node}) => node), at: row.map(({x}) => x + offset)};
    });
}

/** What `graphView` draws with. */
const engine = {create: (options) => new GraphDrawing(cytoscape, options), layered};

if (typeof window !== "undefined") window.AshA2uiGraph = engine;

export default engine;
