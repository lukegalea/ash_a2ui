/**
 * The one Cytoscape drawing of a graph in this package. `<ash-canvas-graph>`
 * (ash_canvas_graph.js) and the admin catalog's `graphView` (ash_admin_graph.js) both
 * draw through it: the same camera, the same selection and the same placing of levels.
 *
 * It imports nothing. Whoever draws passes the `cytoscape` function, so a host bundles
 * it once and where it wants.
 *
 * The drawing decides nothing about a graph. What a node looks like is the caller's
 * stylesheet, and what there is to say of it is said beside the drawing, which is
 * hidden from assistive technology by whoever places it.
 */

// Fixed layout box: what a layout answers does not depend on the viewport, and
// every build of the same graph paints identically (fit rescales into view).
export const LAYOUT_BOX = {x1: 0, y1: 0, x2: 1280, y2: 800};

// Spacing for the level wrapping in `wrapLevels`. The band gap is larger than
// the row gap on purpose: rows within one depth should read as one block, and
// the space between depths is what makes containment legible.
const LEVEL_COLUMN_GAP = 28;
const LEVEL_ROW_GAP = 26;
const LEVEL_BAND_GAP = 48;

const FIT_PADDING = 48;

const STATES = "selected near dimmed edge-lit";

export class GraphDrawing {
  #cy;
  #resizeObserver = null;
  #selectedId = null;
  #onZoom;

  /**
   * @param cytoscape the function of that name
   * @param container the element that is drawn in. Nothing else may be in it.
   * @param frame the element whose size the drawing follows, `container` by default
   * @param style the Cytoscape stylesheet (see `interactionStyles`)
   * @param wheelZoom whether the wheel zooms; without it the page scrolls
   * @param onSelect called with the id of a node that is clicked
   * @param onClear called when the ground is clicked
   * @param onZoom called after the camera changes
   *
   * Throws where there is no 2D canvas: what is beside the drawing has to stand alone.
   */
  constructor(cytoscape, {container, frame = container, style, wheelZoom = true, onSelect, onClear, onZoom}) {
    this.#onZoom = onZoom;
    const cy = cytoscape({
      container,
      autoungrabify: true, // the layout is authoritative; dragging fights the DAG story
      autounselectify: true, // selection is managed via classes, not cytoscape's own
      boxSelectionEnabled: false,
      userZoomingEnabled: wheelZoom,
      minZoom: 0.15,
      maxZoom: 2.5,
      layout: {name: "null"},
      style,
      elements: [],
    });
    this.#cy = cy;

    cy.on("tap", "node", (event) => onSelect?.(event.target.id()));
    cy.on("tap", (event) => {
      if (event.target === cy) onClear?.();
    });
    for (const group of ["node", "edge"]) {
      cy.on("mouseover", group, (event) => event.target.addClass("peek"));
      cy.on("mouseout", group, (event) => event.target.removeClass("peek"));
    }
    cy.on("zoom", () => this.#onZoom?.());

    // Container-driven resizes flow through the ResizeObserver (the single fit
    // authority): cy's own resize event would double-fit.
    if (typeof ResizeObserver === "function") {
      this.#resizeObserver = new ResizeObserver(() => {
        this.#cy?.resize();
        this.fit();
      });
      this.#resizeObserver.observe(frame);
    }
  }

  /** The live Cytoscape instance, null once destroyed. */
  get cy() {
    return this.#cy;
  }

  /**
   * Draws other elements. `arrange(cy)` places them. No animation, ever:
   * determinism and reduced motion both demand it.
   */
  draw(elements, arrange) {
    const cy = this.#cy;
    if (!cy) return;
    cy.elements().remove();
    cy.add(elements);
    if (cy.nodes().length > 0) arrange(cy);
    this.fit();
    this.select(this.#selectedId);
  }

  restyle(style) {
    this.#cy?.style(style);
  }

  fit() {
    // A drawing that is hidden has no size to fit into.
    if (!this.#cy || this.#cy.width() === 0) return;
    this.#cy.fit(undefined, FIT_PADDING);
    this.#onZoom?.();
  }

  zoomBy(factor) {
    const cy = this.#cy;
    if (!cy) return;
    cy.zoom({
      level: Math.min(Math.max(cy.zoom() * factor, cy.minZoom()), cy.maxZoom()),
      renderedPosition: {x: cy.width() / 2, y: cy.height() / 2},
    });
    this.#onZoom?.();
  }

  /**
   * Focus treatment: the selected node keeps full opacity with an accent
   * ring; its first-degree neighborhood (adjacent nodes + incident edges)
   * stays lit while everything else recedes. Null selects nothing.
   */
  select(nodeId) {
    this.#selectedId = nodeId ?? null;
    const cy = this.#cy;
    if (!cy) return;

    cy.batch(() => {
      cy.elements().removeClass(STATES);
      if (!nodeId) return;

      const selected = cy.getElementById(nodeId);
      if (selected.empty()) return;
      const litEdges = selected.connectedEdges();
      const nearNodes = litEdges.connectedNodes().not(selected);
      const lit = selected.union(nearNodes).union(litEdges);

      selected.addClass("selected");
      nearNodes.addClass("near");
      litEdges.addClass("edge-lit");
      // What a lit node stands in is lit too: dimming a group dims what is in it.
      cy.elements().not(lit).not(lit.ancestors()).addClass("dimmed");
    });
  }

  /** Pans the camera only when the node falls outside the viewport. */
  reveal(nodeId) {
    const cy = this.#cy;
    const node = cy?.getElementById(nodeId);
    if (!node || node.empty()) return;
    const box = node.renderedBoundingBox();
    if (box.x1 < 0 || box.y1 < 0 || box.x2 > cy.width() || box.y2 > cy.height()) cy.center(node);
  }

  destroy() {
    this.#resizeObserver?.disconnect();
    this.#resizeObserver = null;
    this.#cy?.destroy();
    this.#cy = null;
  }
}

/**
 * Stacks levels of nodes top-down. A level that is wider than the layout box is
 * wrapped into rows.
 *
 * A layered layout puts every node of one depth on a single row, and a containment
 * graph is short and very wide: 50 nodes at one depth came out 16,478px across, so
 * `fit()` asked for zoom 0.055, got clamped at `minZoom` 0.15, and drew nodes small and
 * faint enough that the canvas read as empty.
 *
 * `levels` is a list, the top one first, of `{nodes, at}`. The order of `nodes` is kept:
 * it puts siblings next to each other, so wrapping keeps them together. `at` are the x
 * positions a layout gave them, kept by a level that is no wider than the box. Without
 * it a level is centred.
 */
export function wrapLevels(cy, levels) {
  const width = LAYOUT_BOX.x2 - LAYOUT_BOX.x1;
  let y = LAYOUT_BOX.y1;

  cy.batch(() => {
    for (const {nodes: level, at} of levels) {
      const columnWidth = Math.max(...level.map((node) => node.width())) + LEVEL_COLUMN_GAP;
      const rowHeight = Math.max(...level.map((node) => node.height())) + LEVEL_ROW_GAP;
      const columns = Math.max(1, Math.min(level.length, Math.floor(width / columnWidth)));

      const rows = Math.ceil(level.length / columns);
      const fits = at && rows === 1 && Math.min(...at) >= LAYOUT_BOX.x1 && Math.max(...at) <= LAYOUT_BOX.x2;

      level.forEach((node, index) => {
        const row = Math.floor(index / columns);
        const column = index % columns;
        // Centre each row, including a short final one, so a wrapped level
        // reads as a block rather than as a ragged left edge.
        const inThisRow = Math.min(columns, level.length - row * columns);
        const rowWidth = inThisRow * columnWidth;

        node.position({
          x: fits ? at[index] : LAYOUT_BOX.x1 + (width - rowWidth) / 2 + column * columnWidth + columnWidth / 2,
          y: y + row * rowHeight + rowHeight / 2,
        });
      });

      y += rows * rowHeight + LEVEL_BAND_GAP;
    }
  });
}

/**
 * Any CSS colour as Cytoscape reads it: it knows the old notations, not `var()`,
 * `light-dark()` or `oklch()`. `root` is the shadow root whose variables and colour
 * scheme count.
 */
export function paintColor(root, color) {
  const probe = document.createElement("span");
  probe.hidden = true;
  probe.style.color = color;
  root.append(probe);
  const resolved = getComputedStyle(probe).color;
  probe.remove();

  // One pixel says what any notation is.
  const context = document.createElement("canvas").getContext?.("2d", {willReadFrequently: true});
  if (!context) return resolved;
  context.fillStyle = resolved;
  context.fillRect(0, 0, 1, 1);
  const [red, green, blue, alpha] = context.getImageData(0, 0, 1, 1).data;
  return `rgba(${red}, ${green}, ${blue}, ${alpha / 255})`;
}

/**
 * Calls `change` when the page may have another theme: a canvas takes no part in the
 * cascade, so it has to be painted again. Returns what ends it.
 */
export function watchTheme(change) {
  const scheme = globalThis.matchMedia?.("(prefers-color-scheme: dark)");
  scheme?.addEventListener?.("change", change);
  const themes = typeof MutationObserver === "function" ? new MutationObserver(change) : null;
  for (const element of [document.documentElement, document.body])
    if (element) themes?.observe(element, {attributes: true, attributeFilter: ["class", "style", "data-theme"]});
  return () => {
    scheme?.removeEventListener?.("change", change);
    themes?.disconnect();
  };
}

/** How a node or an edge looks while it is pointed at, selected or out of focus. */
export function interactionStyles({primary}) {
  return [
    {
      selector: "node.peek",
      style: {
        "border-color": primary,
        "overlay-color": primary,
        "overlay-opacity": 0.06,
        "overlay-padding": 6,
      },
    },
    {
      selector: "node.selected",
      style: {
        "border-color": primary,
        "border-width": 2.5,
        "overlay-color": primary,
        "overlay-opacity": 0.14,
        "overlay-padding": 8,
      },
    },
    {selector: "node.dimmed", style: {opacity: 0.3, "text-opacity": 0.2}},
    {selector: "node.label-hidden", style: {"text-opacity": 0}},
    {selector: "node.label-hidden.peek, node.peek", style: {"text-opacity": 1}},
    {selector: "edge.peek", style: {opacity: 1, width: 2.25, "text-opacity": 1}},
    {selector: "edge.label-shown", style: {"text-opacity": 1}},
    {selector: "edge.dimmed", style: {opacity: 0.12}},
    {selector: "edge.edge-lit", style: {opacity: 1, width: 2.25}},
  ];
}
