/**
 * The admin catalog's splitView (catalog 3.13): a work surface `layout`
 * drawn as two or three columns of the surface's sections side by side.
 *
 * The declared shape is on the wire: `columns` of
 * `{id, name, label, weight, min, expanded, collapse, childIds}` and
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
 * `activateOn` binds `/context/<name>/value`: when it turns from empty to
 * a value while the container is below the wide breakpoint, the active
 * column becomes the expanded one and focus moves into that panel, so a
 * person who selects a queue row on a narrow surface lands on the record.
 * `listColumn` (3.22) names the column the element rests on while
 * `activateOn` is empty — the list beside the record; below the wide
 * breakpoint a cleared selection returns to it.
 */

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
      };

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
          .panes section {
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
          .panes section[hidden] {
            display: none;
          }
          /* Narrow and medium: the tab strip names the columns. */
          :host([data-mode="narrow"]) .tabs,
          :host([data-mode="medium"]) .tabs {
            display: flex;
            gap: var(--am-space-2xs);
            margin-bottom: var(--am-space-s);
            border-bottom: var(--am-border-width) solid var(--am-border);
          }
          .tabs button {
            appearance: none;
            background: none;
            border: var(--am-border-width) solid transparent;
            border-bottom: 0;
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
      }

      disconnectedCallback() {
        this._observer?.disconnect();
        super.disconnectedCallback();
      }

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

        const template = columns
          .filter((_, index) => shown[index])
          .map((column) => `minmax(${Number(column.min) || 0}px, ${Number(column.weight) || 1}fr)`)
          .join(" ");

        return html`
          <div class="tabs" role="tablist" aria-label=${str(props.label) || nothing} @keydown=${(event) => this.onKeys(event)}>
            ${columns.map((column, index) => this.renderTab(column, column.name === active))}
          </div>
          <div class="panes" style=${template ? `grid-template-columns: ${template}` : nothing}>
            ${columns.map((column, index) => this.renderPane(column, refs, ranges[index], shown[index]))}
          </div>
        `;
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

        return html`<section
          role="tabpanel"
          tabindex="-1"
          id=${column.id}
          data-a2ui-tabpanel=${str(column.name)}
          aria-labelledby=${`${column.id}_tab`}
          ?hidden=${!shown}
          class=${shown ? "active" : ""}
        >
          ${refs.slice(from, to).map((ref) => this.renderNode(ref))}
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
