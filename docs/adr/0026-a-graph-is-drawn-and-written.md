# 0026. A graph is drawn and written from one answer, by one engine

- Status: proposed
- Date: 2026-12-12
- Builds on: [0001](0001-custom-component-catalogs.md) (the admin catalog, and the rules for adding
  to its wire), [0006](0006-the-js-elixir-boundary.md) (what the server sends and what the
  renderer decides), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md) (a message from the browser names things
  and proves nothing), [0025](0025-a-world-is-part-of-the-address.md) (a source is told of the world)
- Issue: [#169](https://github.com/lukegalea/ash_a2ui/issues/169)

## Context

A `diagram` draws Mermaid text. Mermaid suits a process of a few steps. A graph of some hundred
jobs and tables comes out unreadable, and its nodes cannot be chosen. Hosts with such a graph wrote
a page of their own around Cytoscape, and this package had a second drawing of that kind for its
object canvas.

A drawn graph also hides things that a list would show. Nodes that could not be resolved are left
out because they have no good place. A connection somebody declared looks like one that was seen. A
canvas has nothing in it for a screen reader or a keyboard.

## Decision

1. **A `:graph` is a component of its own, not a second answer of `AshA2ui.Diagram.Source`.** A
   diagram source answers with text of a process and its markers, a graph source with nodes and
   edges. One callback with two shapes would make every reader of it check which one it has.
   Mermaid diagrams are unchanged.
2. **The host answers with the whole graph** (`AshA2ui.Graph.Source`), as the surface's actor and
   tenant. It is given the selected contexts, and is asked again when one changes.
3. **The server writes both forms from that one answer**: what the drawing needs, and an outline,
   which is the state of a tree ([`AshA2ui.Tree`](../../lib/ash_a2ui/tree.ex)). What the drawing says of a node is taken
   from its entry in the outline, so the two cannot differ. The canvas is hidden from assistive
   technology. The outline is what a keyboard, a screen reader and a test of the page read, and
   the basic catalog draws it alone.
4. **The server decides what is never hidden.** No option turns these off:
   - A node that is not resolved is drawn in a group that says how many there are. So is the end of
     an edge that no node describes, under its id. When a graph is too large such nodes are the last
     to be left out.
   - `observed: true` is a solid line, anything else a dashed one, and the words say which of the
     three it is: observed, declared, or not known.
   - What is left out of a graph that is too large is said, with the number.
5. **The renderer decides where a node stands.** Containment comes first: where `:contains` edges
   exist they place the nodes, and other edges are drawn over them. A source has no field for a
   position: no host has asked for its own yet. Where nothing else decides, nodes stand in the
   order the source gave them. A line that would pass behind a node it has nothing to do with is bent
   around it where there is a way, since it would read as two lines.
6. **Past 45 connections a table is offered**, of which node connects to which. The server decides
   when. The reader chooses.
7. **Choosing a node is `context_select`** with the node's id, as for a tree or a table. There is no
   new event.
8. **There is one engine.** `priv/js/ash_a2ui_graph_engine.js` is the only Cytoscape drawing in the
   package: the camera, the selection, the placing of levels and the reading of theme colours.
   `<ash-canvas-graph>` draws through it too. It imports nothing: who draws passes `cytoscape`.
9. **The host owns the npm packages** (`cytoscape`, `@dagrejs/dagre`), like `lit` and `mermaid`.
   `priv/js/ash_a2ui_graph.js` is the one module that imports both, and the catalog loads it through
   `loadGraph` when the first graph appears. It needs no `unsafe-eval`, no `blob:` and no worker, so
   a host's content security policy stays as it is. (Cytoscape adds one inline style rule. A strict
   `style-src` refuses it, and the graph is drawn without it.)

## Consequences

- A page without a graph loads nothing new, and its wire is the same bytes as before.
- A host that does not add the packages has the outline, with everything in it.
- The whole graph goes to the page on every change of a context. That is why it is bounded, and why
  a source should answer with the part that matters for what is selected.
- A label is seen by everybody who sees the picture. The package cannot tell a name from a data
  value, so the rule that a label carries none is the host's to keep. It is stated in the usage
  rules and at the callback.
