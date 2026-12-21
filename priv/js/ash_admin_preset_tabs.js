/**
 * The presets of a query drawn as tabs (3.90, `preset_display :tabs`): one tab for each option of the preset picker,
 * the chosen one marked, each with its count where the query counts its presets (`preset_counts`).
 *
 *   label    the name of the tablist
 *   options  [{label, value}], value the preset's name, or "" for All
 *   value    the chosen preset, `/query/preset`
 *   counts   {preset: count}, `/query/presetCounts`
 *   action   the query event, sent with the chosen preset at page 1; absent on a query that applies on change, whose
 *            hidden Apply button sends it when the preset changes, so that one choice is one query
 *
 * As WAI-ARIA tabs with manual activation: one tab is in the tab order, the chosen one; the arrow keys move the focus,
 * Home and End to the first and the last, and Enter or Space (a click) chooses. Choosing reads the records again, so the
 * focus moving alone does not.
 *
 * `tabsModel()` is what it draws and `choose(value)` chooses. A host that draws the tabs itself keeps both, and the
 * marks a test finds them by: `data-a2ui-preset-tabs` (the component's id) on the tablist and `data-a2ui-preset` (the
 * preset) on each tab.
 */

/** The chosen value of a bound preset: a string, or the first of a list, "" when none is. */
export function chosenPreset(value) {
  const chosen = Array.isArray(value) ? value[0] : value;
  return typeof chosen === "string" ? chosen : "";
}

/** The count of `value` in a bound `{preset: count}`, or null where there is none. */
export function presetCount(counts, value) {
  if (!counts || typeof counts !== "object" || Array.isArray(counts) || value === "") return null;
  const count = counts[value];
  return Number.isInteger(count) && count >= 0 ? count : null;
}

/** The tab that the key `key` moves the focus to from tab `index` of `length`, or null for any other key. */
export function nextTab(key, index, length) {
  switch (key) {
    case "ArrowRight":
    case "ArrowDown":
      return (index + 1) % length;
    case "ArrowLeft":
    case "ArrowUp":
      return (index - 1 + length) % length;
    case "Home":
      return 0;
    case "End":
      return length - 1;
    default:
      return null;
  }
}

export function definePresetTabsElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  shared,
  str,
  applyWeight,
  bindingPath,
  actionSpec,
  dispatchActionSpec,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css} = lit;

  class AshAdminPresetTabs extends A2uiLitElement {
    static styles = [
      shared,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        [role="tablist"] {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-2xs) var(--am-space-m);
          border-bottom: var(--am-border-width) solid var(--am-border);
        }
        [role="tab"] {
          display: inline-flex;
          align-items: center;
          gap: var(--am-space-xs);
          min-width: 0;
          overflow-wrap: anywhere;
          text-align: start;
          margin: 0 0 calc(-1 * var(--am-border-width));
          padding: var(--am-space-s) var(--am-space-2xs);
          border: 0;
          border-bottom: 2px solid transparent;
          background: none;
          color: var(--am-text-muted);
          font: inherit;
          font-size: var(--am-font-size-m);
          cursor: pointer;
        }
        [role="tab"]:hover {
          color: var(--am-text);
        }
        [role="tab"][aria-selected="true"] {
          border-bottom-color: var(--am-primary);
          color: var(--am-text);
          font-weight: var(--am-font-weight-semibold);
        }
        .count {
          padding: 0 var(--am-space-xs);
          border-radius: var(--am-radius-pill);
          background: var(--am-hover-tint);
          color: var(--am-text-muted);
          font-size: var(--am-font-size-xs);
          font-weight: var(--am-font-weight-medium);
          font-variant-numeric: tabular-nums;
        }
        [aria-selected="true"] .count {
          background: var(--am-primary-subtle);
          color: var(--am-primary);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    updated(changed) {
      super.updated(changed);
      const props = this.controller?.props;
      if (props) applyWeight(this, props);
    }

    /** `{label, tabs: [{label, value, count, selected}]}`, or null before the props are there. */
    tabsModel() {
      const props = this.controller?.props;
      if (!props) return null;
      const options = (Array.isArray(props.options) ? props.options : []).filter(
        (option) => option && typeof option.value === "string",
      );
      let chosen = chosenPreset(props.value);
      // An unset value chooses the empty one, All, where there is one.
      if (!options.some((option) => option.value === chosen)) chosen = options.some((option) => option.value === "") ? "" : null;
      return {
        label: str(props.label),
        tabs: options.map((option) => ({
          label: str(option.label),
          value: option.value,
          count: presetCount(props.counts, option.value),
          selected: option.value === chosen,
        })),
      };
    }

    /**
     * Chooses the preset `value`: it is written to the bound value and, where the tabs have an action, the query event is
     * sent with it at page 1. Without one the query's Apply button sends it, on the change of the preset.
     */
    choose(value) {
      const context = this.context;
      const props = this.controller?.props;
      if (!props || !context?.componentModel || chosenPreset(props.value) === value) return;
      const surface = context.dataContext?.surface;
      if (!surface) return;
      const path = bindingPath(context.componentModel.properties?.value);
      if (path) surface.dataModel.set(path, value);
      const spec = props.action ? actionSpec(props.action) : null;
      if (!spec) return;
      dispatchActionSpec(context, spec, {
        update: (resolved) => ({...resolved, query: {...(resolved.query || {}), preset: value, page: 1}}),
      });
    }

    onKeydown(event) {
      const tabs = [...this.renderRoot.querySelectorAll('[role="tab"]')];
      const index = tabs.indexOf(event.target);
      if (index === -1) return;
      const next = nextTab(event.key, index, tabs.length);
      if (next === null) return;
      event.preventDefault();
      tabs[next].focus();
    }

    render() {
      const model = this.tabsModel();
      if (!model) return lit.nothing;
      const roving = model.tabs.some((tab) => tab.selected) ? (tab) => tab.selected : (_tab, index) => index === 0;
      return html`<div
        role="tablist"
        aria-label=${model.label}
        data-a2ui-preset-tabs=${this.context?.componentModel?.id ?? ""}
        @keydown=${(event) => this.onKeydown(event)}
      >
        ${model.tabs.map(
          (tab, index) =>
            html`<button
              type="button"
              role="tab"
              aria-selected=${tab.selected ? "true" : "false"}
              tabindex=${roving(tab, index) ? "0" : "-1"}
              data-a2ui-preset=${tab.value}
              @click=${() => this.choose(tab.value)}
            >
              <span class="label">${tab.label}</span>${tab.count === null
                ? lit.nothing
                : html` <span class="count">${tab.count}</span>`}
            </button>`,
        )}
      </div>`;
    }
  }

  customElements.define(tag, AshAdminPresetTabs);
}
