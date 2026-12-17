/**
 * The admin catalog's splitView (catalog 3.13): a work surface `layout`
 * drawn as two or three columns of the surface's sections side by side, and
 * from 3.50 a second row of columns below them.
 *
 * The declared shape is on the wire: `columns` of
 * `{id, name, label, weight, min, expanded, collapse, childIds, row?}` and
 * `children` (the placed sections in column order). The element slices
 * `children` by `childIds` into one `section[role=tabpanel]` per column —
 * no suffix matching, the exact key-to-root mapping the encoder builds.
 *
 * Breakpoints are by container width, not viewport (`container-type:
 * inline-size`), with the thresholds as public tokens: one column below
 * `--ash-admin-split-medium` (48rem), two to `--ash-admin-split-wide`
 * (64rem), all three at and above it. State is one attribute,
 * `data-active`, naming the shown column; the default is the expanded
 * column. Nothing is persisted: a reload resets the active column to the
 * expanded one (selection itself lives in the address, `?ctx[...]`).
 *
 * A column may carry `row` (3.50). Each row is a grid of its own columns,
 * stacked in row order; columns without it are in row 1. The tab strip and
 * the widths above stay per element, not per row: below the wide
 * breakpoint there is one strip over every column, in declared order.
 *
 * `activateOn` binds `/context/<name>/value`: when it turns from empty to
 * a value while the container is below the wide breakpoint, the active
 * column becomes the expanded one and focus moves into that panel, so a
 * person who selects a queue row on a narrow surface lands on the record.
 * `listColumn` (3.22) names the column the element rests on while
 * `activateOn` is empty — the list beside the record; below the wide
 * breakpoint a cleared selection returns to it.
 *
 * A component in a column can ask for its column with `REVEAL_EVENT` (3.53, a
 * receipt): below the wide breakpoint the column is shown, and left again for
 * the one the reader came from.
 *
 * A column may carry `purpose` (3.72): `act`, `evidence` or `watch`, as
 * `data-purpose` on its panel, with the tokens
 * `--ash-admin-pane-<purpose>-ground`, `-padding`, `-edge` and `-edge-color`.
 * `flow` is the page's (ash_admin_page.js): in one that fits its window the
 * columns scroll, and the keyboard reaches them.
 */

import {pageFlow} from "./ash_admin_page.js";
import {REVEAL_EVENT} from "./ash_admin_receipt.js";
import {PENDING_ROOT, SLOT_SKELETON_MARKUP} from "./ash_a2ui_protocol.js";
import {unsafeSVG} from "lit/directives/unsafe-svg.js";

// 3.86: a column with `preset: retained_inspector` is a slot. Its box is
// reserved and its children stay mounted in every state: `empty` (nothing
// selected), `loading` (a context_select for the record it will show is in
// flight — the slot draws a header with the row's title and the skeleton
// bars over children hidden but mounted, so nothing remounts), `ready`.
const SLOT_EVENT = "ash-a2ui:slot-open";

// What a column can be for (3.72). One that this version does not know is drawn as a column that does not say.
const PURPOSES = ["act", "evidence", "watch"];

export function defineSplitElement({A2uiLitElement, A2uiController, apis, lit, styles, childRefs, str}) {
  const {html, css, nothing} = lit;

  const REM = () => parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;

  const columnsOf = (props) => (Array.isArray(props?.columns) ? props.columns : []);

  const expandedName = (props) => {
    const expanded = columnsOf(props).find((column) => column.expanded);
    return str(expanded?.name) || str(columnsOf(props)[0]?.name);
  };

  // The column a person opens on while activateOn is empty (3.22
  // listColumn): the list beside the record. Falls back to the expanded
  // column when the layout names none or the name is not a column.
  const restingName = (props) => {
    const name = str(props?.listColumn);
    const known = columnsOf(props).some((column) => str(column.name) === name);
    return name && known ? name : expandedName(props);
  };

  // [{column, index}] per row, top row first. `row` is optional, and
  // anything that is not a whole number from 1 up means the first row, so a
  // column is never lost.
  const rowsOf = (columns) => {
    const rows = new Map();
    columns.forEach((column, index) => {
      const row = Number.isInteger(column.row) && column.row > 0 ? column.row : 1;
      if (!rows.has(row)) rows.set(row, []);
      rows.get(row).push({column, index});
    });
    return [...rows.entries()].sort(([a], [b]) => a - b).map(([, entries]) => entries);
  };

  const tabIndex = (props) => {
    const lengths = columnsOf(props).map((column) => (column.childIds || []).length);
    let offset = 0;
    return lengths.map((length) => {
      const at = offset;
      offset += length;
      return [at, at + length];
    });
  };

  function defineSplitView() {
    const tag = apis.splitView?.tagName;
    if (!tag || customElements.get(tag)) return;

    class AshAdminSplitView extends A2uiLitElement {
      static properties = {
        _active: {state: true},
        _mode: {state: true},
        _slotOpen: {state: true},
      };

      get surface() {
        return this.context?.dataContext?.surface;
      }

      static styles = [
        styles.shared,
        css`
          :host {
            display: block;
            container-type: inline-size;
          }
          .tabs {
            display: none;
          }
          .panes {
            display: grid;
            gap: var(--am-space-l);
            align-items: start;
            min-width: 0;
          }
          .panes:not([hidden]) ~ .panes {
            margin-top: var(--am-space-xl);
          }
          .panes[hidden] {
            display: none;
          }
          .panes > section {
            min-width: 0;
            overflow-wrap: anywhere;
            display: flex;
            flex-direction: column;
            gap: var(--am-space-l);
            border: 0;
            margin: 0;
            padding: 0;
            background: none;
          }
          .panes > section[hidden] {
            display: none;
          }
          /* 3.86: a retained inspector slot — the box is reserved and its
           * children stay mounted in every state; the loading header carries
           * the row's title over the skeleton bars. */
          .panes > section[data-slot] {
            min-height: var(--ash-admin-slot-min-height, 24rem);
          }
          .am-slot-header {
            margin: 0 0 var(--am-space-l);
            display: flex;
            flex-direction: column;
            gap: var(--am-space-m);
          }
          .am-slot-title {
            margin: 0;
            font: inherit;
            font-weight: 600;
          }
          .am-slot-children {
            min-height: 0;
          }
          /* A part that has left the page, with the gap that it had. */
          .panes > section > a2ui-list:not(:has(> .a2ui-list > *)) {
            display: none;
          }
          /* 3.72: what a column is for. The defaults draw a column that does not say. */
          .panes > section[data-purpose="act"] {
            --am-pane-ground: var(--ash-admin-pane-act-ground, transparent);
            --am-pane-padding: var(--ash-admin-pane-act-padding, 0px);
            --am-pane-edge: var(--ash-admin-pane-act-edge, 0px);
            --am-pane-edge-color: var(--ash-admin-pane-act-edge-color, var(--am-border));
          }
          .panes > section[data-purpose="evidence"] {
            --am-pane-ground: var(--ash-admin-pane-evidence-ground, transparent);
            --am-pane-padding: var(--ash-admin-pane-evidence-padding, 0px);
            --am-pane-edge: var(--ash-admin-pane-evidence-edge, 0px);
            --am-pane-edge-color: var(--ash-admin-pane-evidence-edge-color, var(--am-border));
          }
          .panes > section[data-purpose="watch"] {
            --am-pane-ground: var(--ash-admin-pane-watch-ground, transparent);
            --am-pane-padding: var(--ash-admin-pane-watch-padding, 0px);
            --am-pane-edge: var(--ash-admin-pane-watch-edge, 0px);
            --am-pane-edge-color: var(--ash-admin-pane-watch-edge-color, var(--am-border));
          }
          .panes > section[data-purpose] {
            background: var(--am-pane-ground);
            padding: var(--am-pane-padding);
            border-style: solid;
            border-width: var(--am-pane-edge);
            border-color: var(--am-pane-edge-color);
          }
          /* 3.72: in a page that fits its window the columns share its height, and each scrolls. The page sets these
           * while it fits (ash_admin_page.js); until then the columns are drawn as in any other page. */
          :host([data-flow="fit"]) {
            display: var(--am-fit-display, block);
            flex-direction: column;
            flex: var(--am-fit-columns, 0 1 auto);
          }
          :host([data-flow="fit"]) .tabs {
            flex: none;
          }
          :host([data-flow="fit"]) .panes {
            flex: var(--am-fit-row, 0 1 auto);
            min-height: 0;
            grid-template-rows: var(--am-fit-track, none);
            align-items: var(--am-fit-align, start);
          }
          :host([data-flow="fit"]) .panes > section {
            position: relative;
            min-height: 0;
            overflow-y: var(--am-fit-scroll, visible);
            padding: max(var(--am-pane-padding, 0px), var(--am-fit-room, 0px));
          }
          :host([data-flow="fit"]) .panes > section > * {
            flex: none;
          }
          /* Narrow and medium: the tab strip names the columns. */
          :host([data-mode="narrow"]) .tabs,
          :host([data-mode="medium"]) .tabs {
            display: flex;
            flex-wrap: wrap;
            gap: var(--am-space-2xs);
            margin-bottom: var(--am-space-s);
            border-bottom: var(--am-border-width) solid var(--am-border);
          }
          .tabs button {
            appearance: none;
            background: none;
            /* Longhands: where the renderer scopes these rules to the light
             * DOM it reads them back, and a shorthand with a variable that a
             * later line overrides in part reads back as nothing. */
            border-width: var(--am-border-width) var(--am-border-width) 0;
            border-style: solid;
            border-color: transparent;
            border-radius: var(--am-radius-s) var(--am-radius-s) 0 0;
            padding: var(--am-space-2xs) var(--am-space-s);
            font: inherit;
            font-size: var(--am-font-size-s);
            font-weight: var(--am-font-weight-medium);
            color: var(--am-text-muted);
            cursor: pointer;
          }
          .tabs button[aria-selected="true"] {
            color: var(--am-text);
            background: var(--am-surface);
            border-color: var(--am-border);
          }
          .tabs button:focus-visible {
            outline: var(--am-border-width) solid var(--am-focus, var(--am-accent));
            outline-offset: 1px;
          }
        `,
      ];

      createController() {
        return new A2uiController(this, apis.splitView);
      }

      get props() {
        return this.controller?.props;
      }

      connectedCallback() {
        super.connectedCallback();
        this._observer = new ResizeObserver(() => this.remode());
        this._observer.observe(this);
        this.remode();
        this.addEventListener(REVEAL_EVENT, this.onReveal);
        // 3.86: a row opened its own record (the grid raises slot-open
        // before it dispatches the context_select): the slot's `loading`
        // header shows the row's title while the read is in flight.
        this.addEventListener(SLOT_EVENT, this.onSlotOpen);
        this.watchSlots();
      }

      disconnectedCallback() {
        this._observer?.disconnect();
        this.removeEventListener(REVEAL_EVENT, this.onReveal);
        this.removeEventListener(SLOT_EVENT, this.onSlotOpen);
        this.unwatchSlots();
        super.disconnectedCallback();
      }

      onSlotOpen = (event) => {
        const {context, recordId, title} = event.detail || {};
        if (!context) return;
        this._slotOpen = {context, recordId, title};
        this.requestUpdate();
      };

      // The renderer gives the element its context after it is connected (the
      // upstream renderer after 0.15.0 does), so the watchers are put up
      // again from the first update that has one.
      willUpdate(changedProperties) {
        super.willUpdate?.(changedProperties);
        if (!this._slotUnwatch) this.watchSlots();
      }

      // Redraw the slot states on writes to the pending entries and to each
      // preset column's context value.
      watchSlots() {
        if (this._slotUnwatch) return;
        const dataModel = this.surface?.dataModel;
        if (!dataModel || typeof dataModel.subscribe !== "function") return;
        this._slotUnwatch = [
          dataModel.subscribe(PENDING_ROOT, () => this.requestUpdate()),
          dataModel.subscribe("/context", () => this.requestUpdate()),
        ];
      }

      unwatchSlots() {
        for (const subscription of this._slotUnwatch || []) {
          try {
            subscription?.unsubscribe();
          } catch {
            // The surface may be torn down already.
          }
        }
        this._slotUnwatch = null;
      }

      // The slot state of a preset column: `loading` while a context_select
      // for the record it will show is pending, `ready` when the context's
      // value is in and nothing is loading, `empty` otherwise.
      slotState(column) {
        const dataModel = this.surface?.dataModel;
        if (!dataModel || typeof dataModel.get !== "function") return "empty";
        const context = str(column.context);
        const value = dataModel.get(`/context/${context}/value`);
        const wanted = this._slotOpen?.recordId ?? value;
        const pending = dataModel.get(PENDING_ROOT);

        if (pending && typeof pending === "object") {
          const loading = Object.values(pending).some(
            (entry) =>
              entry &&
              entry.action === "context_select" &&
              String(entry.recordId) === String(wanted ?? ""),
          );
          if (loading) return "loading";
        }

        return value && value !== "" ? "ready" : "empty";
      }

      slotTitle(column) {
        const dataModel = this.surface?.dataModel;
        const context = str(column.context);
        const value = dataModel?.get?.(`/context/${context}/value`);
        const open = this._slotOpen;
        if (open && String(open.recordId) === String(value ?? "")) return open.title;
        return open?.title || "";
      }

      // 3.53: a section asks to be shown, or to be left. `preventDefault` says
      // that it was behind a tab and that this element moves the focus.
      onReveal = (event) => {
        const {shown, focus} = event.detail;
        const panel = event.composedPath().find((node) => node.dataset?.a2uiTabpanel !== undefined);
        const name = panel?.dataset.a2uiTabpanel;
        if (!name || this._mode === "wide") return;
        if (shown && panel.hidden) {
          event.preventDefault();
          this._cameFrom = this._active;
          this.activate(name);
        } else if (!shown && this._cameFrom && this._active === name) {
          event.preventDefault();
          this.activate(this._cameFrom);
          this._cameFrom = null;
          if (focus) this.updateComplete.then(() => focus.isConnected && focus.focus());
        }
      };

      // The active column follows the container: the expanded column is the
      // default, and it stays default until a tab click or an activateOn
      // edge changes it. Nothing is persisted.
      remode() {
        const style = getComputedStyle(this);
        const wideRem = parseFloat(style.getPropertyValue("--ash-admin-split-wide")) || 64;
        const mediumRem = parseFloat(style.getPropertyValue("--ash-admin-split-medium")) || 48;
        const px = this.clientWidth;
        const mode = px >= wideRem * REM() ? "wide" : px >= mediumRem * REM() ? "medium" : "narrow";

        if (mode !== this._mode) {
          this._mode = mode;
          this.setAttribute("data-mode", mode);
        }
      }

      updated(changed) {
        super.updated(changed);
        const flow = pageFlow(this.props);
        if (flow) this.setAttribute("data-flow", flow);
        else this.removeAttribute("data-flow");
        this.remode();

        // An activateOn edge (empty -> a value): on a narrow or medium
        // container the active column becomes the expanded one and focus
        // moves into that panel itself, so focus lands inside it whatever
        // it contains.
        const activate = str(this.props?.activateOn ?? "");
        const was = this._lastActivate ?? "";
        if (activate !== was) {
          const had = was !== "";
          this._lastActivate = activate;
          if (activate && !had && this._mode !== "wide") {
            this._active = expandedName(this.props);
            this.focusPanel(this._active);
          }
          // A value that clears: below the wide breakpoint the element
          // returns to the list column — the record pane's selection gone.
          if (!activate && had && this._mode !== "wide") {
            this._active = restingName(this.props);
            this.focusPanel(this._active);
          }
        }

        if (!this._active || !columnsOf(this.props).some((column) => str(column.name) === this._active)) {
          this._active = activate ? expandedName(this.props) : restingName(this.props);
        }
        this.setAttribute("data-active", this._active);
      }

      render() {
        const props = this.props;
        if (!props) return nothing;
        const columns = columnsOf(props);
        if (columns.length === 0) return nothing;
        const refs = childRefs(props.children);
        const ranges = tabIndex(props);
        const active = this._active || expandedName(props);
        const mode = {active, medium: this._mode === "medium", narrow: this._mode === "narrow"};
        const shown = columns.map((column) => visible(column, mode));

        return html`
          <div class="tabs" role="tablist" aria-label=${str(props.label) || nothing} @keydown=${(event) => this.onKeys(event)}>
            ${columns.map((column, index) => this.renderTab(column, column.name === active))}
          </div>
          ${rowsOf(columns).map((row) => this.renderRow(row, refs, ranges, shown))}
        `;
      }

      // One row: its own tracks, from the columns shown in it. A row with
      // none shown (below the wide breakpoint) takes no space.
      renderRow(row, refs, ranges, shown) {
        const template = row
          .filter(({index}) => shown[index])
          .map(({column}) => `minmax(${Number(column.min) || 0}px, ${Number(column.weight) || 1}fr)`)
          .join(" ");

        return html`<div
          class="panes"
          style=${template ? `grid-template-columns: ${template}` : nothing}
          ?hidden=${template === ""}
        >
          ${row.map(({column, index}) => this.renderPane(column, refs, ranges[index], shown[index]))}
        </div>`;
      }

      renderTab(column, selected) {
        return html`<button
          role="tab"
          id=${`${column.id}_tab`}
          data-a2ui-tab=${str(column.name)}
          aria-selected=${selected ? "true" : "false"}
          aria-controls=${column.id}
          tabindex=${selected ? "0" : "-1"}
          @click=${() => this.activate(str(column.name))}
        >
          ${str(column.label)}
        </button>`;
      }

      renderPane(column, refs, range, shown) {
        const [from, to] = range;
        const slot = column.preset === "retained_inspector";

        if (!slot) {
          return html`<section
            role="tabpanel"
            tabindex=${pageFlow(this.props) === "fit" ? "0" : "-1"}
            data-purpose=${PURPOSES.includes(column.purpose) ? column.purpose : nothing}
            id=${column.id}
            data-a2ui-tabpanel=${str(column.name)}
            aria-labelledby=${`${column.id}_tab`}
            ?hidden=${!shown}
            class=${shown ? "active" : ""}
          >
            ${refs.slice(from, to).map((ref) => this.renderNode(ref))}
          </section>`;
        }

        // 3.86: a retained inspector. The box is reserved (min-height), the
        // children stay mounted in every state — hidden but present while
        // the record it will show is read.
        const state = this.slotState(column);
        const title = this.slotTitle(column);

        return html`<section
          role="tabpanel"
          tabindex=${pageFlow(this.props) === "fit" ? "0" : "-1"}
          data-purpose=${PURPOSES.includes(column.purpose) ? column.purpose : nothing}
          id=${column.id}
          data-a2ui-tabpanel=${str(column.name)}
          aria-labelledby=${`${column.id}_tab`}
          ?hidden=${!shown}
          class=${shown ? "active" : ""}
          data-slot=${str(column.name)}
          data-slot-state=${state}
        >
          ${state === "loading"
            ? html`<header class="am-slot-header" part="slot-header">
                ${title ? html`<h2 class="am-slot-title">${title}</h2>` : nothing}
                ${unsafeSVG(SLOT_SKELETON_MARKUP)}
              </header>`
            : nothing}
          <div
            class="am-slot-children"
            aria-busy=${state === "loading" ? "true" : "false"}
            style=${state === "loading" ? "visibility: hidden" : nothing}
          >
            ${refs.slice(from, to).map((ref) => this.renderNode(ref))}
          </div>
        </section>`;
      }

      activate(name, focusWhat = "panel") {
        this._active = name;
        this.setAttribute("data-active", name);
        this.focusPanel(name, focusWhat);
      }

      focusPanel(name, what = "panel") {
        this.updateComplete.then(() => {
          if (what === "tab") {
            this.renderRoot.querySelector(`button[data-a2ui-tab="${name}"]`)?.focus();
            return;
          }
          const panel = this.renderRoot.querySelector(`section[data-a2ui-tabpanel="${name}"]`);
          if (panel && !panel.hidden) panel.focus({preventScroll: true});
        });
      }

      // Roving tabindex on the tabs (the same shape NbTab uses): Arrow keys
      // move selection, Home and End jump to the ends, wrapping.
      onKeys(event) {
        const names = columnsOf(this.props).map((column) => str(column.name));
        const at = names.indexOf(this._active);
        if (at < 0) return;
        const to =
          event.key === "ArrowRight"
            ? (at + 1) % names.length
            : event.key === "ArrowLeft"
              ? (at - 1 + names.length) % names.length
              : event.key === "Home"
                ? 0
                : event.key === "End"
                  ? names.length - 1
                  : null;
        if (to === null) return;
        event.preventDefault();
        this.activate(names[to], "tab");
      }
    }

    const visible = (column, {active, medium, narrow}) => {
      if (narrow) return str(column.name) === active;
      // Medium: the active one and the expanded one — the same column
      // counts once, so an active expanded column fills the row alone.
      if (medium) return column.expanded || str(column.name) === active;
      return true;
    };

    customElements.define(tag, AshAdminSplitView);
  }

  defineSplitView();
}
