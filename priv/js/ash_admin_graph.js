/**
 * The admin catalog's `graphView` element: a `:graph` component, things and what
 * connects them.
 *
 * The whole state is bound at `graph` (`/graph/<name>`, see `AshA2ui.Graph`), and the
 * server has put everything there is to say in words. This file draws it three ways from
 * that one state: the picture, a table of which node connects to which, and the outline,
 * which is the component's `child`, a `treeView` of the same state.
 *
 * The picture is hidden from assistive technology and takes no keys: the outline beside it
 * has everything in it, and is all there is when the engine cannot be loaded. The engine
 * (ash_a2ui_graph.js) comes through `loadGraph`, the first time there is a graph to draw.
 */

import {interactionStyles, paintColor, watchTheme} from "./ash_a2ui_graph_engine.js";

const DEFAULT_STRINGS = {
  unavailable: "This graph could not be read.",
  unresolved: "Not resolved",
  observed: "Observed",
  declared: "Declared, not observed",
  contains: "Contains",
  layout: "How it is drawn",
  drawing: "Drawing",
  matrix: "Table",
  from: "From",
  to: "To",
  zoomIn: "Zoom in",
  zoomOut: "Zoom out",
  fit: "Show all of it",
};

const STATUSES = ["ok", "empty", "failed"];
const GROUP = "unresolved";
// What fits a node: all of it is in the outline.
const LABEL_LENGTH = 44;
const SAID_LENGTH = 34;

const text = (value) => (typeof value === "string" ? value.trim() : "");
const list = (entries) =>
  Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object" && !Array.isArray(entry)) : [];
const texts = (entries) => list(entries).map((entry) => text(entry.text)).filter(Boolean);
// A word that is wider than a node may break, after a space that has no width.
const short = (words, length) =>
  (words.length > length ? `${words.slice(0, length - 1).trimEnd()}…` : words).replace(/\S{20}/g, "$&\u200b");

/** The bound state with only what can be drawn left in it, or null. */
export function readGraph(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  if (!STATUSES.includes(value.status)) return null;
  const seen = new Set();
  const nodes = list(value.nodes)
    .filter(({key}) => typeof key === "string" && !seen.has(key) && seen.add(key))
    .map((node) => {
      const [select] = list(node.select);
      return {
        key: node.key,
        label: text(node.label),
        said: text(node.said),
        tone: text(node.tone) || "neutral",
        // One that does not say is not drawn as one that is known.
        unresolved: node.unresolved !== false,
        // 3.109: how far it is settled. One that is not resolved is unknown.
        mark: node.unresolved !== false ? "unknown" : MARKS.includes(node.mark) ? node.mark : null,
        id: typeof select?.id === "string" ? select.id : null,
      };
    });
  const keys = (names) => (Array.isArray(names) ? names.filter((key) => seen.has(key)) : []);
  return {
    status: value.status,
    notices: texts(value.notices),
    counts: text(value.counts),
    nodes,
    edges: list(value.edges)
      .filter(({from, to}) => seen.has(from) && seen.has(to))
      .map((edge) => ({
        from: edge.from,
        to: edge.to,
        label: text(edge.label),
        said: text(edge.said),
        contains: edge.contains === true,
        observed: edge.observed === true,
      })),
    matrix: {
      rows: keys(value.matrix?.rows),
      columns: keys(value.matrix?.columns),
      notices: texts(value.matrix?.notices),
    },
  };
}

/** What the engine is given to draw: every node, the unresolved ones in their group. */
export function drawingElements(state, words) {
  const unresolved = state.nodes.filter((node) => node.unresolved);
  return [
    ...(unresolved.length > 0
      ? [{data: {id: GROUP, label: `${words.unresolved}: ${unresolved.length}`}, classes: "group"}]
      : []),
    ...state.nodes.map((node) => ({
      data: {
        id: node.key,
        label: [short(node.label, LABEL_LENGTH), short(node.said, SAID_LENGTH)].filter(Boolean).join("\n"),
        tone: node.tone,
        ...(node.mark ? {mark: node.mark} : {}),
        ...(node.unresolved ? {parent: GROUP} : {}),
      },
      classes: node.unresolved ? "unresolved" : "",
    })),
    ...state.edges.map((edge, index) => ({
      data: {
        id: `edge ${index}`,
        source: edge.from,
        target: edge.to,
        label: edge.label,
        contains: edge.contains,
        observed: edge.observed,
      },
    })),
  ];
}

/** The edges by the ends they have: `get(from)?.get(to)` is a list. */
export function edgesByEnds(edges) {
  const byEnds = new Map();
  for (const edge of edges) {
    if (!byEnds.has(edge.from)) byEnds.set(edge.from, new Map());
    const to = byEnds.get(edge.from);
    to.set(edge.to, [...(to.get(edge.to) ?? []), edge]);
  }
  return byEnds;
}

const TONES = {success: "success", warning: "warning", danger: "error", info: "primary", accent: "primary"};

/** The marks a node may carry (3.109). `authorized` and `observed` say their word only. */
const MARKS = ["proposed", "observed", "admitted", "authorized", "unknown", "conflicting", "stale"];

// Hatching means unknown and nothing else: diagonal lines in the muted colour, repeated.
const hatch = (color) =>
  `data:image/svg+xml;utf8,${encodeURIComponent(
    `<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><path d="M-2 2l4-4M0 8l8-8M6 10l4-4" stroke="${color}" stroke-width="1"/></svg>`,
  )}`;

function stylesheet(palette) {
  return [
    {
      selector: "node",
      style: {
        label: "data(label)",
        width: 156,
        height: 60,
        shape: "round-rectangle",
        "background-color": palette.surface,
        "border-width": 1,
        "border-color": palette.strong,
        color: palette.text,
        "font-family": palette.font,
        "font-size": 11,
        "font-weight": 500,
        "line-height": 1.25,
        "text-valign": "center",
        "text-halign": "center",
        "text-wrap": "wrap",
        "text-max-width": 144,
        "z-index": 10,
      },
    },
    ...Object.entries(TONES).map(([tone, color]) => ({
      selector: `node[tone = "${tone}"]`,
      style: {"border-width": 2.5, "border-color": palette[color]},
    })),
    {selector: "node.unresolved", style: {"border-style": "dashed", "border-width": 1.5, "border-color": palette.muted}},
    {selector: 'node[mark = "admitted"]', style: {"border-style": "solid"}},
    {selector: 'node[mark = "proposed"]', style: {"border-style": "dashed"}},
    {selector: 'node[mark = "stale"]', style: {"border-style": "dotted"}},
    {selector: 'node[mark = "conflicting"]', style: {"border-style": "double", "border-width": 4}},
    {
      selector: 'node[mark = "unknown"]',
      style: {
        "border-style": "dashed",
        "border-width": 1.5,
        "border-color": palette.muted,
        "background-image": hatch(palette.muted),
        "background-repeat": "repeat",
        "background-fit": "none",
        "background-width": 8,
        "background-height": 8,
        "background-image-opacity": 0.6,
        // Words never lie on hatching: they sit on a solid chip.
        "text-background-color": palette.surface,
        "text-background-opacity": 1,
        "text-background-padding": 2,
      },
    },
    {
      selector: "node.group",
      style: {
        "background-color": palette.surface,
        "background-opacity": 0.5,
        "border-style": "dashed",
        "border-color": palette.muted,
        padding: 18,
        // Lines come to the group from above.
        "text-valign": "bottom",
        "text-margin-y": 6,
        "text-max-width": 400,
        "z-index": 0,
      },
    },
    {
      selector: "edge",
      style: {
        width: 1.75,
        "line-color": palette.muted,
        "target-arrow-color": palette.muted,
        "target-arrow-shape": "triangle",
        "arrow-scale": 0.8,
        "curve-style": "bezier",
        label: "data(label)",
        "font-family": palette.font,
        "font-size": 10,
        color: palette.text,
        "text-wrap": "ellipsis",
        "text-max-width": 140,
        "text-background-color": palette.ground,
        "text-background-opacity": 1,
        "text-background-padding": 2,
        "z-index": 2,
      },
    },
    // What contains is seen from where the nodes stand.
    {
      selector: "edge[?contains]",
      style: {"target-arrow-shape": "none", width: 1.25, "line-color": palette.strong, "text-opacity": 0},
    },
    {selector: "edge[!observed]", style: {"line-style": "dashed", "line-dash-pattern": [6, 4]}},
    {
      selector: "edge[bend]",
      style: {
        "curve-style": "unbundled-bezier",
        "control-point-distances": "data(bend)",
        "control-point-weights": 0.5,
        "edge-distances": "node-position",
      },
    },
    ...interactionStyles(palette),
    // What is out of focus steps back, and can still be read.
    {selector: "node.dimmed", style: {opacity: 0.6, "text-opacity": 1}},
    {selector: "edge.dimmed", style: {opacity: 0.3}},
  ];
}

const ICONS = {zoomIn: "M10 4v12M4 10h12", zoomOut: "M4 10h12", fit: "M3 7V3h4M13 3h4v4M17 13v4h-4M7 17H3v-4"};

export function defineGraphElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  loadGraph,
  renderActionButton,
  adminActionSpec,
  dispatchActionSpec,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  let loading = null;
  const loadEngine = () => {
    loading ??= Promise.resolve()
      .then(() => (typeof loadGraph === "function" ? loadGraph() : null))
      .then((loaded) => {
        const engine = loaded?.default ?? loaded ?? globalThis.AshA2uiGraph;
        if (typeof engine?.create !== "function") throw new Error("pass loadGraph to createAshAdminCatalog");
        return engine;
      });
    return loading;
  };

  class AshAdminGraphView extends A2uiLitElement {
    static properties = {
      _table: {state: true},
      _undrawn: {state: true},
    };

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
          container-type: inline-size;
        }
        .graph {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-s);
          min-width: 0;
        }
        .top {
          display: flex;
          flex-wrap: wrap;
          align-items: start;
          justify-content: space-between;
          gap: var(--am-space-s);
        }
        .title {
          margin: 0;
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
          overflow-wrap: anywhere;
        }
        .counts {
          margin: 0;
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
        }
        .notices {
          margin: 0;
          padding: var(--am-space-s) var(--am-space-m);
          border-radius: var(--am-radius-s);
          background: var(--am-hover-tint);
          list-style: none;
        }
        .graph[data-status="failed"] .notices {
          background: var(--am-error-subtle);
        }
        .modes {
          display: flex;
          gap: var(--am-space-2xs);
        }
        .body {
          display: grid;
          grid-template-columns: minmax(0, 1fr);
          gap: var(--am-space-m);
        }
        @container (min-width: 48rem) {
          :host .body[data-drawn="true"] {
            grid-template-columns: minmax(0, 1fr) minmax(16rem, 22rem);
          }
        }
        .drawing {
          position: relative;
          height: var(--ash-admin-graph-height, 30rem);
          border: var(--am-border-width) solid var(--am-border);
          border-radius: var(--am-radius-s);
          background: var(--am-surface-sunken);
          overflow: hidden;
        }
        [hidden] {
          display: none !important;
        }
        .canvas {
          position: absolute;
          inset: 0;
        }
        .tools {
          position: absolute;
          inset-block-start: var(--am-space-xs);
          inset-inline-end: var(--am-space-xs);
          display: flex;
          gap: var(--am-space-2xs);
        }
        .tool {
          display: grid;
          place-items: center;
          width: 1.75rem;
          height: 1.75rem;
          padding: 0;
          /* An .am-btn's tokens, over the defaults of a small square one. */
          border: var(--ash-admin-button-border-width, var(--am-border-width)) solid
            var(--ash-admin-button-border, var(--am-border-strong));
          border-radius: var(
            --ash-admin-button-radius-sm,
            var(--ash-admin-button-radius, var(--am-radius-s))
          );
          box-shadow: var(--ash-admin-button-shadow, none);
          background: var(--ash-admin-button-background, var(--am-surface));
          color: var(--am-text);
          cursor: pointer;
        }
        .tool:hover {
          background: var(--ash-admin-button-hover-background, var(--am-hover-tint));
        }
        .tool:active {
          box-shadow: var(--ash-admin-button-press-shadow, var(--ash-admin-button-shadow, none));
          transform: var(--ash-admin-button-press-transform, none);
        }
        @media (prefers-reduced-motion: reduce) {
          .tool:active {
            transform: none;
          }
        }
        .legend {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-2xs) var(--am-space-m);
          margin: var(--am-space-2xs) 0 0;
          padding: 0;
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
          list-style: none;
        }
        .legend li {
          display: flex;
          align-items: center;
          gap: var(--am-space-2xs);
        }
        .legend span {
          width: 1.5rem;
          border-block-start: 2px solid var(--am-text-muted);
        }
        .legend .declared {
          border-block-start-style: dashed;
        }
        .legend .contains {
          border-block-start-width: 1px;
        }
        .table {
          position: relative;
          max-height: var(--ash-admin-graph-scroll-height, var(--ash-admin-graph-height, 30rem));
          border: var(--am-border-width) solid var(--am-border);
          border-radius: var(--am-radius-s);
          overflow: auto;
        }
        table {
          border-collapse: collapse;
          font-size: var(--am-font-size-s);
        }
        th {
          background: var(--am-surface);
          font-weight: var(--am-font-weight-medium);
          text-align: start;
        }
        th,
        td {
          padding: var(--am-space-2xs) var(--am-space-xs);
          border: var(--am-border-width) solid var(--am-border);
        }
        thead th {
          position: sticky;
          inset-block-start: 0;
          min-width: 4rem;
          max-width: 8rem;
          vertical-align: bottom;
          overflow-wrap: anywhere;
        }
        tbody th {
          min-width: 8rem;
          max-width: 16rem;
          overflow-wrap: anywhere;
        }
        td {
          text-align: center;
        }
        .outline {
          min-width: 0;
        }
        @container (min-width: 48rem) {
          :host .body[data-drawn="true"] .outline {
            max-height: calc(var(--ash-admin-graph-scroll-height, var(--ash-admin-graph-height, 30rem)) + 2rem);
            overflow: auto;
          }
        }
      `,
    ];

    constructor() {
      super();
      this._table = false;
      this._undrawn = false;
      this._lit = null;
    }

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    words() {
      const said = Object.entries(this.props?.strings ?? {}).filter(([, words]) => text(words) !== "");
      return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
    }

    connectedCallback() {
      super.connectedCallback();
      this._unwatch = watchTheme(() => this._drawing?.restyle(this.paint()));
    }

    disconnectedCallback() {
      super.disconnectedCallback();
      this._unwatch?.();
      this._drawing?.destroy();
      this._drawing = null;
      this._drawn = null;
    }

    willUpdate(changed) {
      super.willUpdate?.(changed);
      const bound = this.props?.graph;
      if (bound === this._bound) return;
      this._bound = bound;
      this._state = readGraph(bound);
      this._lit = null;
      if ((this._state?.matrix.rows.length ?? 0) === 0) this._table = false;
    }

    updated(changed) {
      super.updated(changed);
      if (!this.props) return;
      applyWeight(this, this.props);
      if ((this._state?.nodes.length ?? 0) > 0 && !this._undrawn) this.draw();
    }

    // --- the picture ----------------------------------------------------------

    async draw() {
      let engine;
      try {
        engine = await loadEngine();
        const canvas = this.renderRoot.querySelector(".canvas");
        if (!this.isConnected || !canvas) return;
        this._drawing ??= engine.create({
          container: canvas,
          style: this.paint(),
          // The page scrolls; there are buttons to zoom.
          wheelZoom: false,
          onSelect: (key) => this.choose(key),
          onClear: () => this.light(null),
        });
        // The same answer again leaves the picture as the reader has it.
        const elements = drawingElements(this._state, this.words());
        const drawn = JSON.stringify(elements);
        if (drawn !== this._drawn) {
          this._drawn = drawn;
          this._drawing.draw(elements, engine.layered);
        }
        this.light(this._lit);
      } catch (error) {
        // The outline has everything.
        console.warn("graphView: the graph is not drawn.", error);
        this._drawing?.destroy();
        this._drawing = null;
        this._undrawn = true;
      }
    }

    // `key` is a node that cannot be chosen and was pointed at; else the chosen one is lit.
    light(key) {
      this._lit = key;
      const chosen = this._state?.nodes.find((node) => node.id !== null && node.id === this.props?.selected);
      this._drawing?.select(key ?? chosen?.key ?? null);
    }

    choose(key) {
      const node = this._state?.nodes.find((each) => each.key === key);
      if (!node) return;
      const spec = node.id === null ? null : adminActionSpec(this.props.selectAction);
      if (!spec || !this.context?.componentModel) return this.light(key);
      if (node.id === this.props.selected) return this.light(null);
      dispatchActionSpec(this.context, {...spec, context: {...spec.context, value: node.id}});
    }

    paint() {
      const color = (name) => paintColor(this.renderRoot, `var(${name})`);
      return stylesheet({
        font: getComputedStyle(this).fontFamily || "sans-serif",
        text: color("--am-text"),
        muted: color("--am-text-muted"),
        strong: color("--am-border-strong"),
        surface: color("--am-surface"),
        ground: color("--am-surface-sunken"),
        primary: color("--am-primary"),
        success: color("--am-success"),
        warning: color("--am-warning"),
        error: color("--am-error"),
      });
    }

    // --- drawing --------------------------------------------------------------

    render() {
      const props = this.props;
      if (!props) return nothing;
      const words = this.words();
      const state = this._state;
      const label = text(props.label);
      const title = `${this.context?.componentModel?.id ?? "graph"}_title`;
      const notices = state ? state.notices : [words.unavailable];
      const some = (state?.nodes.length ?? 0) > 0;
      const drawn = some && (!this._undrawn || this._table);
      return html`<section class="graph" data-status=${state?.status ?? "failed"} aria-labelledby=${label ? title : nothing}>
        <div class="top">
          <div>
            ${label ? html`<h2 class="title" id=${title}>${label}</h2>` : nothing}
            ${state?.counts ? html`<p class="counts">${state.counts}</p>` : nothing}
          </div>
          ${some && state.matrix.rows.length > 0 ? this.renderModes(words) : nothing}
        </div>
        <div role="status">
          ${notices.length > 0
            ? html`<ul class="notices">
                ${notices.map((notice) => html`<li>${notice}</li>`)}
              </ul>`
            : nothing}
        </div>
        ${some
          ? html`<div class="body" data-drawn=${String(drawn)}>
              <div ?hidden=${!drawn}>
                <div ?hidden=${this._table}>${this.renderDrawing(state, words)}</div>
                ${this._table ? this.renderTable(state, words) : nothing}
              </div>
              ${props.child ? html`<div class="outline">${this.renderNode(props.child)}</div>` : nothing}
            </div>`
          : nothing}
      </section>`;
    }

    renderModes(words) {
      return html`<div class="modes" role="group" aria-label=${words.layout}>
        ${[
          [false, words.drawing],
          [true, words.matrix],
        ].map(([table, name]) =>
          renderActionButton({
            label: name,
            size: "sm",
            pressed: this._table === table,
            onClick: () => {
              this._table = table;
            },
          }),
        )}
      </div>`;
    }

    renderDrawing(state, words) {
      const tool = (name, act) => html`<button
        type="button"
        class="tool"
        aria-label=${words[name]}
        title=${words[name]}
        @click=${act}
      >
        <svg viewBox="0 0 20 20" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">
          <path d=${ICONS[name]}></path>
        </svg>
      </button>`;
      const some = (edges) => (edges.length > 0 ? (edges.some((edge) => edge.observed) ? "" : "declared") : null);
      const kinds = [
        ["observed", state.edges.some((edge) => edge.observed && !edge.contains) ? "" : null],
        ["declared", some(state.edges.filter((edge) => !edge.observed))],
        ["contains", some(state.edges.filter((edge) => edge.contains))],
      ];
      return html`<div class="drawing">
          <div class="canvas" aria-hidden="true"></div>
          <div class="tools">
            ${tool("zoomIn", () => this._drawing?.zoomBy(1.25))}
            ${tool("zoomOut", () => this._drawing?.zoomBy(0.8))} ${tool("fit", () => this._drawing?.fit())}
          </div>
        </div>
        <ul class="legend" aria-hidden="true">
          ${kinds.map(([kind, how]) => (how === null ? nothing : html`<li><span class="${kind} ${how}"></span>${words[kind]}</li>`))}
        </ul>`;
    }

    // Which node connects to which, a row for each that something starts at.
    renderTable(state, words) {
      const named = new Map(state.nodes.map((node) => [node.key, node.label]));
      const byEnds = edgesByEnds(state.edges);
      return html`${state.matrix.notices.map((notice) => html`<p class="counts">${notice}</p>`)}
        <div class="table" tabindex="0" role="region" aria-label=${words.matrix}>
          <table>
            <thead>
              <tr>
                <th scope="col">${words.from} \\ ${words.to}</th>
                ${state.matrix.columns.map((key) => html`<th scope="col">${named.get(key)}</th>`)}
              </tr>
            </thead>
            <tbody>
              ${state.matrix.rows.map(
                (from) =>
                  html`<tr>
                    <th scope="row">${named.get(from)}</th>
                    ${state.matrix.columns.map((to) => {
                      const edges = byEnds.get(from)?.get(to) ?? [];
                      return html`<td>
                        ${edges.map(
                          (edge) =>
                            html`<span aria-hidden="true" title=${edge.said}>${edge.observed ? "●" : "○"}</span
                              ><span class="sr-only">${edge.said} </span>`,
                        )}
                      </td>`;
                    })}
                  </tr>`,
              )}
            </tbody>
          </table>
        </div>
        <p class="counts" aria-hidden="true">● ${words.observed} ○ ${words.declared}</p>`;
    }
  }

  customElements.define(tag, AshAdminGraphView);
}
