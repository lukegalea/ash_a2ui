/**
 * The admin catalog's `treeView` element: a `:tree` component, entries with
 * entries below them, read when they are opened.
 *
 * The whole state is bound at `tree` (`/tree/<name>`, see `AshA2ui.Tree`), all of
 * it in words. The server decides what an entry is and what can be done with
 * it. This file does not draw more than it says: an entry is an end only when
 * the server says so, one whose branch could not be read can be tried again,
 * and a state it cannot read is said to be one.
 *
 * It is a WAI-ARIA tree, drawn as one list: each entry says its level, its place and
 * how many there are beside it, and its name is what can be read in it. So: one entry is in the tab order, the arrows move and
 * open, Home and End go to the ends, letters find an entry by its name, and
 * Enter or Space chooses it, or opens it when it cannot be chosen. What an entry
 * has beside that (its page, trying again) is in the tab order while the entry is.
 *
 * Opening asks the server (`openAction`, with the entries that are open).
 * Closing does not: the branch is only left out, and is there at once when it is
 * opened again. Choosing an entry sends `selectAction` with its id as `value`.
 */

import {rowLinkHref} from "./ash_admin_tokens.js";

const DEFAULT_STRINGS = {unavailable: "This tree could not be read.", reading: "Reading"};

const STATUSES = ["ok", "empty", "failed"];
const STATES = ["closed", "open", "leaf", "failed", "shut"];
const TYPE_AHEAD_MS = 600;

const text = (value) => (typeof value === "string" ? value.trim() : "");
const list = (entries) =>
  Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object" && !Array.isArray(entry)) : [];
const texts = (entries) => list(entries).map((entry) => text(entry.text)).filter(Boolean);
const isPath = (path) => Array.isArray(path) && path.length > 0 && path.every((id) => typeof id === "string");

function readNode(node) {
  const [toggle] = list(node.toggle);
  const [select] = list(node.select);
  const [link] = list(node.link);
  const href = rowLinkHref(link?.href);
  const state = STATES.includes(node.state) ? node.state : "shut";
  return {
    key: node.key,
    path: node.path,
    label: text(node.label),
    badge: {text: text(node.badge?.text), tone: text(node.badge?.tone) || "neutral"},
    assurance: text(node.assurance),
    stale: text(node.stale),
    meta: list(node.meta)
      .map((fact) => ({label: text(fact.label), text: text(fact.text)}))
      .filter((fact) => fact.text !== ""),
    notes: texts(node.notes),
    state,
    again: state === "failed" ? text(toggle?.text) : "",
    id: typeof select?.id === "string" ? select.id : null,
    link: href === "" ? null : {href, text: text(link.text) || href},
    nodes: state === "open" ? readNodes(node.nodes) : [],
  };
}

// A key is what an entry is known by here, so two are never the same.
function readNodes(nodes, seen = new Set()) {
  return list(nodes)
    .filter((node) => {
      if (typeof node.key !== "string" || !isPath(node.path) || seen.has(node.key)) return false;
      seen.add(node.key);
      return true;
    })
    .map(readNode);
}

/** The bound state with only what can be drawn left in it, or null. */
export function readTree(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  if (!STATUSES.includes(value.status)) return null;
  return {
    status: value.status,
    notices: texts(value.notices),
    open: Array.isArray(value.open) ? value.open.filter(isPath) : [],
    nodes: value.status === "ok" ? readNodes(value.nodes) : [],
  };
}

/** The entries in view, top to bottom: `{node, level, parent, position, size}`. */
export function visibleNodes(nodes, closed = new Set(), level = 1, parent = null) {
  return nodes.flatMap((node, index) => {
    const shown = node.state === "open" && !closed.has(node.key);
    return [
      {node, level, parent, position: index + 1, size: nodes.length, shown},
      ...(shown ? visibleNodes(node.nodes, closed, level + 1, node) : []),
    ];
  });
}

/** The open entries as they are drawn: without those closed here, and what is below them. */
export function openPaths(nodes, closed = new Set()) {
  return nodes.flatMap((node) => {
    if (closed.has(node.key)) return [];
    if (node.state === "failed") return [node.path];
    return node.state === "open" ? [node.path, ...openPaths(node.nodes, closed)] : [];
  });
}

/** The entry that `typed` finds, looking from the one after `from` and round. */
export function findByName(rows, from, typed) {
  const wanted = typed.toLocaleLowerCase();
  const start = rows.findIndex((row) => row.node.key === from);
  // A second letter narrows the entry that the first one found.
  const first = typed.length > 1 ? start : start + 1;
  const round = [...rows.slice(Math.max(first, 0)), ...rows.slice(0, Math.max(first, 0))];
  return round.find((row) => row.node.label.toLocaleLowerCase().startsWith(wanted)) ?? null;
}

export function defineTreeElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  adminActionSpec,
  dispatchActionSpec,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminTreeView extends A2uiLitElement {
    static properties = {
      _active: {state: true},
      _closed: {state: true},
      _reading: {state: true},
      _said: {state: true},
    };

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        .tree {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-s);
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .title {
          margin: 0;
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
        }
        .notices {
          margin: 0;
          padding: 0;
          list-style: none;
          color: var(--am-text-muted);
        }
        .tree[data-status="failed"] .notices {
          padding: var(--am-space-s) var(--am-space-m);
          border-radius: var(--am-radius-s);
          background: var(--am-error-subtle);
          color: var(--am-text);
        }
        .entries {
          container-type: inline-size;
        }
        [role="tree"] {
          --step: min(1.25rem, calc(50cqi / var(--levels)));
          margin: 0;
          padding: 0;
          list-style: none;
        }
        /* The deeper it goes the smaller the steps: the half of the width is for the
           entries. */
        .entry {
          display: grid;
          grid-template-columns: calc(var(--step) * (var(--level) - 1)) 1.5rem minmax(0, 1fr);
          padding-inline-end: var(--am-space-xs);
          border-radius: var(--am-radius-s);
          outline: none;
          cursor: pointer;
        }
        .entry[data-inert] {
          cursor: default;
        }
        .indent {
          background: repeating-linear-gradient(
            to right,
            transparent 0 calc(var(--step) / 2),
            var(--am-border) calc(var(--step) / 2) calc(var(--step) / 2 + 1px),
            transparent calc(var(--step) / 2 + 1px) var(--step)
          );
        }
        .twist,
        .said {
          padding-block: var(--am-space-2xs);
        }
        .said {
          min-width: 0;
        }
        .entry:hover:not([data-inert]) {
          background: var(--am-hover-tint);
        }
        .entry:focus-visible {
          outline: 2px solid var(--am-focus);
          outline-offset: -2px;
        }
        .entry[aria-selected="true"] {
          background: color-mix(in srgb, var(--am-primary) 12%, transparent);
          box-shadow: inset 3px 0 0 var(--am-primary);
        }
        .twist {
          display: grid;
          place-items: center;
          align-self: start;
          height: calc(1em * var(--am-line-height-body));
          box-sizing: content-box;
          color: var(--am-text-muted);
        }
        .twist svg {
          transition: transform 120ms;
        }
        [aria-expanded="true"] > .twist svg {
          transform: rotate(90deg);
        }
        @media (prefers-reduced-motion: reduce) {
          .twist svg {
            transition: none;
          }
        }
        .line {
          display: flex;
          flex-wrap: wrap;
          align-items: baseline;
          gap: 0 var(--am-space-s);
          min-width: 0;
        }
        .label {
          min-width: 0;
        }
        .entry[aria-selected="true"] .label {
          font-weight: var(--am-font-weight-semibold);
        }
        .fact,
        .note,
        .facts {
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
        }
        .entry[aria-selected="true"] :is(.fact, .note, .facts, .am-link, .am-btn-quiet) {
          color: var(--am-text);
        }
        .stale {
          border-bottom: 1px dotted currentColor;
        }
        .facts {
          display: flex;
          flex-wrap: wrap;
          gap: 0 var(--am-space-m);
          margin: 0;
        }
        .facts div {
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .facts :is(dt, dd) {
          display: inline;
          margin: 0;
        }
        .facts dt::after {
          content: ": ";
        }
        .line .am-badge {
          max-width: 100%;
          box-sizing: border-box;
          white-space: normal;
        }
        .note {
          margin: 0;
        }
        [data-state="failed"] .note {
          color: var(--am-error);
        }
        [data-state="failed"][aria-selected="true"] .note {
          color: var(--am-text);
        }
        @media (forced-colors: active) {
          .entry[aria-selected="true"] {
            outline: 1px solid Highlight;
          }
        }
      `,
    ];

    constructor() {
      super();
      this._active = null;
      this._closed = new Set();
      this._reading = new Map();
      this._said = "";
      this._typed = {text: "", at: 0};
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

    baseId() {
      return this.context?.componentModel?.id ?? "tree";
    }

    // --- the state ----------------------------------------------------------

    willUpdate(changed) {
      super.willUpdate?.(changed);
      const bound = this.props?.tree;
      if (bound === this._bound) return;
      this._bound = bound;
      const before = this._state;
      this._state = readTree(bound);
      this.settle(before);
    }

    // What a new state leaves of what was done here: what it has closed is no
    // longer closed here only, and the focus stays where it was, or near it.
    settle(before) {
      const all = visibleNodes(this._state?.nodes ?? []);
      const of = new Map(all.map((row) => [row.node.key, row.node]));
      this._closed = new Set([...this._closed].filter((key) => of.get(key)?.state === "open"));

      if (this._active !== null && !of.has(this._active)) this._active = this.nearest(before, of);
      if (this._active === null) {
        const chosen = all.find((row) => row.node.id !== null && row.node.id === this.props?.selected);
        this._active = (chosen ?? all[0])?.node.key ?? null;
      }
    }

    // The entry that had the focus is gone: the closest one above it that is not.
    nearest(before, of) {
      let row = visibleNodes(before?.nodes ?? []).find(({node}) => node.key === this._active);
      const rows = new Map(visibleNodes(before?.nodes ?? []).map((each) => [each.node.key, each]));
      while (row?.parent) {
        if (of.has(row.parent.key)) return row.parent.key;
        row = rows.get(row.parent.key);
      }
      return null;
    }

    rows() {
      return visibleNodes(this._state?.nodes ?? [], this._closed);
    }

    updated() {
      super.updated();
      if (!this.props) return;
      applyWeight(this, this.props);
      // Entries are drawn by their place: after a new state the one that has the
      // focus may be another.
      const focused = this.renderRoot.activeElement ?? this.ownerDocument.activeElement;
      const item = focused?.closest?.('[role="treeitem"]');
      if (this._move || (item && this.renderRoot.contains(item) && item.dataset.key !== this._active)) {
        this._move = false;
        this.item(this._active)?.focus();
      }
    }

    item(key) {
      return [...this.renderRoot.querySelectorAll('[role="treeitem"]')].find((item) => item.dataset.key === key);
    }

    // --- acting ---------------------------------------------------------------

    moveTo(node) {
      if (!node) return;
      this._active = node.key;
      this._move = true;
      this.requestUpdate();
    }

    send(entry, context) {
      const spec = adminActionSpec(entry);
      if (!spec || !this.context?.componentModel) return null;
      return dispatchActionSpec(this.context, {...spec, context: {...spec.context, ...context}});
    }

    // Asks for what is below an entry. The answer replaces the whole state, so the
    // question names every entry that is open, and those that are being read.
    read(node) {
      if (this._reading.has(node.key)) return;
      const sent = this.send(this.props.openAction, {
        open: [...openPaths(this._state.nodes, this._closed), ...this._reading.values()],
        path: node.path,
        to: "open",
      });
      if (!sent) return;
      this._reading = new Map([...this._reading, [node.key, node.path]]);
      this._said = "";
      const answered = () => this.answered(node.key);
      sent.then(answered, answered);
    }

    async answered(key) {
      this._reading = new Map([...this._reading].filter(([reading]) => reading !== key));
      await this.updateComplete;
      // That it is open is said by the entry itself.
      const node = visibleNodes(this._state?.nodes ?? []).find((row) => row.node.key === key)?.node;
      if (node && node.state !== "open") this._said = [node.label, ...node.notes].join(". ");
    }

    open(node) {
      if (node.state === "open") {
        this._closed = new Set([...this._closed].filter((key) => key !== node.key));
      } else if (node.state === "closed" || node.state === "failed") {
        this.read(node);
      }
    }

    close(node) {
      this._closed = new Set([...this._closed, node.key]);
    }

    toggle(row) {
      if (row.shown) this.close(row.node);
      else this.open(row.node);
    }

    choose(row) {
      if (row.node.id === null) this.toggle(row);
      else if (row.node.id !== this.props.selected) this.send(this.props.selectAction, {value: row.node.id});
    }

    onClick(event, row) {
      this.moveTo(row.node);
      if (event.target.closest("a, button")) return;
      if (event.target.closest(".twist")) this.toggle(row);
      else this.choose(row);
    }

    onKeydown(event) {
      if (event.altKey || event.ctrlKey || event.metaKey) return;
      const rows = this.rows();
      const index = rows.findIndex((row) => row.node.key === this._active);
      const row = rows[index];
      if (!row) return;
      const control = event.target.closest("a, button");

      switch (event.key) {
        case "ArrowDown":
          this.moveTo(rows[index + 1]?.node);
          break;
        case "ArrowUp":
          this.moveTo(rows[index - 1]?.node);
          break;
        case "Home":
          this.moveTo(rows[0].node);
          break;
        case "End":
          this.moveTo(rows[rows.length - 1].node);
          break;
        case "ArrowRight":
          if (row.shown) this.moveTo(rows[index + 1]?.node);
          else this.open(row.node);
          break;
        case "ArrowLeft":
          if (row.shown) this.close(row.node);
          else this.moveTo(row.parent);
          break;
        case "Enter":
        case " ":
          if (control) return;
          this.choose(row);
          break;
        default:
          if (control || event.key.length !== 1) return;
          this.typeAhead(rows, event);
      }
      event.preventDefault();
      event.stopPropagation();
    }

    typeAhead(rows, event) {
      const going = event.timeStamp - this._typed.at < TYPE_AHEAD_MS;
      const typed = (going ? this._typed.text : "") + event.key;
      this._typed = {text: typed, at: event.timeStamp};
      // The same letter again goes on to the next.
      const same = [...typed].every((letter) => letter === typed[0]);
      this.moveTo(findByName(rows, this._active, same ? typed[0] : typed)?.node);
    }

    // --- drawing ----------------------------------------------------------------

    render() {
      const props = this.props;
      if (!props) return nothing;
      const state = this._state;
      const words = this.words();
      const notices = state ? state.notices : [words.unavailable];
      const label = text(props.label);
      const title = `${this.baseId()}_title`;
      return html`<section class="tree" data-status=${state?.status ?? "failed"} aria-labelledby=${label ? title : nothing}>
        ${label ? html`<h2 class="title" id=${title}>${label}</h2>` : nothing}
        ${notices.length > 0
          ? html`<ul class="notices">
              ${notices.map((notice) => html`<li>${notice}</li>`)}
            </ul>`
          : nothing}
        ${state && state.nodes.length > 0
          ? this.renderTree(label ? title : nothing, words)
          : nothing}
        <span class="sr-only" role="status">${this._said}</span>
      </section>`;
    }

    renderTree(title, words) {
      const rows = this.rows();
      const levels = Math.max(...rows.map((row) => row.level));
      return html`<div class="entries">
        <ul role="tree" aria-labelledby=${title} style=${`--levels: ${levels}`} @keydown=${this.onKeydown}>
          ${rows.map((row, index) => this.renderRow(row, words, `${this.baseId()}_${index}_label`))}
        </ul>
      </div>`;
    }

    renderRow(row, words, labelId) {
      const {node, level, position, size, shown} = row;
      const opens = node.state === "closed" || node.state === "open" || node.state === "failed";
      const reading = this._reading.has(node.key);
      const tab = node.key === this._active ? "0" : "-1";
      return html`<li
        role="treeitem"
        class="entry"
        style=${`--level: ${level}`}
        data-key=${node.key}
        data-state=${node.state}
        ?data-inert=${node.id === null && !opens}
        tabindex=${tab}
        aria-level=${level}
        aria-posinset=${position}
        aria-setsize=${size}
        aria-expanded=${opens ? String(shown) : nothing}
        aria-selected=${node.id === null ? nothing : String(node.id === this.props.selected)}
        aria-busy=${reading ? "true" : nothing}
        @focus=${() => {
          this._active = node.key;
        }}
        @click=${(event) => this.onClick(event, row)}
      >
        <span class="indent" aria-hidden="true"></span>
        <span class="twist" aria-hidden="true"
          >${opens
            ? html`<svg viewBox="0 0 20 20" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2">
                <path d="M7 4l6 6-6 6"></path>
              </svg>`
            : nothing}</span
        >
        <div class="said">
          <div class="line">
            <span class="label" id=${labelId}>${node.label}</span>
            ${node.badge.text
              ? html`<span class="am-badge" data-tone=${node.badge.tone}>${node.badge.text}</span>`
              : nothing}
            ${node.stale ? html`<span class="fact stale">${node.stale}</span>` : nothing}
            ${node.assurance ? html`<span class="fact">${node.assurance}</span>` : nothing}
            ${reading ? html`<span class="fact">${words.reading}</span>` : nothing}
          </div>
          ${node.meta.length > 0
            ? html`<dl class="facts">
                ${node.meta.map((fact) => html`<div><dt>${fact.label}</dt><dd>${fact.text}</dd></div>`)}
              </dl>`
            : nothing}
          ${node.notes.map((note) => html`<p class="note">${note}</p>`)}
          ${node.link
            ? html`<a class="am-link" href=${node.link.href} tabindex=${tab} aria-describedby=${labelId}>${node.link.text}</a>`
            : nothing}
          ${node.again
            ? renderActionButton({
                label: node.again,
                tone: "quiet",
                size: "sm",
                onClick: () => this.open(node),
              })
            : nothing}
        </div>
      </li>`;
    }
  }

  customElements.define(tag, AshAdminTreeView);
}
