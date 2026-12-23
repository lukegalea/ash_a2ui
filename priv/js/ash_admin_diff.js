/**
 * The admin catalog's `diffView` element: a `:diff` component, two sides of
 * one thing line by line.
 *
 * The whole state is bound at `diff` (`/diff/<name>`, see `AshA2ui.Diff`). The
 * server decides what a line is, and has put everything there is to say in words.
 * This file draws the lines as text, side by side or one below the other, and
 * never draws one whose kind it cannot read as the same on both sides.
 *
 * The reader chooses the layout. Until then it goes by the width the element has.
 */

import {rowLinkHref} from "./ash_admin_tokens.js";

const DEFAULT_STRINGS = {
  unavailable: "This could not be compared.",
  unknown: "Not known whether it differs",
  layout: "How it is drawn",
  sideBySide: "Side by side",
  unified: "One below the other",
};

const STATUSES = ["none", "ok", "same", "failed"];
const KINDS = ["context", "added", "removed", "unknown"];
const SIGNS = {context: "", added: "+", removed: "−", unknown: "?"};
const NARROW = 560;

const text = (value) => (typeof value === "string" ? value.trim() : "");
const list = (entries) =>
  Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object" && !Array.isArray(entry)) : [];
const texts = (entries) => list(entries).map((entry) => text(entry.text)).filter(Boolean);
const side = (value) => (typeof value === "string" ? value : null);

function readLine(line, unknown) {
  const left = side(line.left);
  const right = side(line.right);
  const sound =
    (line.kind === "context" && left !== null && left === right) ||
    (line.kind === "added" && left === null && right !== null) ||
    (line.kind === "removed" && left !== null && right === null);
  const kind = sound ? line.kind : "unknown";
  return {
    kind,
    said: kind === line.kind && text(line.said) !== "" ? line.said : kind === "unknown" ? unknown : "",
    left,
    right,
    notes: texts(line.notes),
    address: text(list(line.receipt)[0]?.address) === "" ? "" : list(line.receipt)[0].address,
  };
}

function readSide(value) {
  const [link] = list(value?.link);
  return {label: text(value?.label), href: link?.href, link: text(link?.text)};
}

/** The bound state with only what can be drawn left in it, or null. */
export function readDiff(value, unknown = DEFAULT_STRINGS.unknown) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  if (!STATUSES.includes(value.status)) return null;
  return {
    status: value.status,
    notices: texts(value.notices),
    title: text(value.title),
    left: readSide(value.left),
    right: readSide(value.right),
    counts: text(value.counts),
    hunks: list(value.hunks).map((hunk) => ({
      header: text(hunk.header),
      notes: texts(hunk.notes),
      lines: (Array.isArray(hunk.lines) ? hunk.lines : []).map((line) =>
        readLine(line && typeof line === "object" ? line : {}, unknown),
      ),
    })),
  };
}

/**
 * The rows of the two columns. Lines taken out and the ones put in right after them
 * stand beside each other: `{left, right}`, each a line or null.
 */
export function pairLines(lines) {
  const rows = [];
  let index = 0;
  while (index < lines.length) {
    const removed = [];
    const added = [];
    while (lines[index]?.kind === "removed") removed.push(lines[index++]);
    while (lines[index]?.kind === "added") added.push(lines[index++]);
    for (let at = 0; at < Math.max(removed.length, added.length); at++)
      rows.push({left: removed[at] ?? null, right: added[at] ?? null});
    if (removed.length + added.length === 0) {
      rows.push({left: lines[index], right: lines[index]});
      index++;
    }
  }
  return rows;
}

export function defineDiffElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  renderReceiptButton,
  adminActionSpec,
  dispatchActionSpec,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminDiffView extends A2uiLitElement {
    static properties = {
      _unified: {state: true},
      _narrow: {state: true},
    };

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        .diff {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-s);
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .top {
          display: flex;
          flex-wrap: wrap;
          align-items: start;
          justify-content: space-between;
          gap: var(--am-space-s);
        }
        .title,
        .subject {
          margin: 0;
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
        }
        .subject {
          font-size: var(--am-font-size-m);
        }
        .counts,
        .note {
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
        .diff[data-status="failed"] .notices {
          background: var(--am-error-subtle);
        }
        .modes {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-2xs);
        }
        .frame {
          border: var(--am-border-width) solid var(--am-border);
          border-radius: var(--am-radius-s);
          overflow: hidden;
        }
        table {
          width: 100%;
          border-collapse: collapse;
          table-layout: fixed;
        }
        th {
          padding: var(--am-space-2xs) var(--am-space-s);
          background: var(--am-hover-tint);
          font-weight: var(--am-font-weight-medium);
          text-align: start;
          vertical-align: top;
        }
        th .am-link {
          margin-inline-start: var(--am-space-xs);
        }
        .part th {
          border-block: var(--am-border-width) solid var(--am-border);
          background: none;
          color: var(--am-text-muted);
          font-family: var(--am-font-mono);
          font-size: var(--am-font-size-s);
        }
        tbody:first-of-type .part th {
          border-block-start: 0;
        }
        td {
          padding: 0;
          vertical-align: top;
        }
        td + td,
        th + th {
          border-inline-start: var(--am-border-width) solid var(--am-border);
        }
        .line {
          display: grid;
          grid-template-columns: 1.25rem minmax(0, 1fr) auto;
          align-items: start;
          padding: 1px var(--am-space-xs);
          font-family: var(--am-font-mono);
          font-size: var(--am-font-size-s);
        }
        td[data-kind="added"] {
          background: var(--am-success-subtle);
        }
        td[data-kind="removed"] {
          background: var(--am-error-subtle);
        }
        td[data-kind="unknown"] {
          background: var(--am-warning-subtle);
        }
        td[data-kind="none"] {
          background: var(--am-hover-tint);
        }
        .sign {
          user-select: none;
        }
        /* One line of the comparison may be several here, and is drawn as it is. */
        .text {
          display: block;
          min-width: 0;
          margin: 0;
          font: inherit;
          white-space: pre-wrap;
          overflow-wrap: anywhere;
          unicode-bidi: isolate;
          tab-size: 4;
        }
        .said,
        td .note {
          display: block;
          color: var(--am-text);
          font-family: inherit;
          font-style: italic;
        }
      `,
    ];

    constructor() {
      super();
      this._unified = null;
      this._narrow = false;
    }

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    connectedCallback() {
      super.connectedCallback();
      if (typeof ResizeObserver !== "function") return;
      this._resize = new ResizeObserver(([entry]) => {
        const width = entry?.contentRect?.width ?? 0;
        if (width > 0) this._narrow = width < NARROW;
      });
      this._resize.observe(this);
    }

    disconnectedCallback() {
      super.disconnectedCallback();
      this._resize?.disconnect();
    }

    willUpdate(changed) {
      super.willUpdate?.(changed);
      // What is drawn can be 2000 lines: it is read when it is another.
      const bound = this.props?.diff;
      if (bound === this._bound) return;
      this._bound = bound;
      this._state = readDiff(bound, this.words().unknown);
    }

    updated(changed) {
      super.updated(changed);
      if (this.props) applyWeight(this, this.props);
    }

    words() {
      const said = Object.entries(this.props?.strings ?? {}).filter(([, words]) => text(words) !== "");
      return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
    }

    openReceipt(address) {
      const spec = adminActionSpec(this.props.receiptAction);
      if (spec && this.context?.componentModel)
        dispatchActionSpec(this.context, {...spec, context: {...spec.context, value: address}});
    }

    render() {
      const props = this.props;
      if (!props) return nothing;
      const words = this.words();
      const state = this._state;
      const unified = this._unified ?? this._narrow;
      const label = text(props.label);
      const id = this.context?.componentModel?.id ?? "diff";
      const notices = state ? state.notices : [words.unavailable];
      const drawn = Boolean(state) && state.hunks.length > 0;
      return html`<section
        class="diff"
        data-status=${state?.status ?? "failed"}
        data-unified=${String(unified)}
        aria-labelledby=${label ? `${id}_title` : nothing}
      >
        <div class="top">
          <div>
            ${label ? html`<h2 class="title" id=${`${id}_title`}>${label}</h2>` : nothing}
            ${state?.title ? html`<p class="subject">${state.title}</p>` : nothing}
            ${state?.counts ? html`<p class="counts">${state.counts}</p>` : nothing}
          </div>
          ${drawn
            ? html`<div class="modes" role="group" aria-label=${words.layout}>
                ${[
                  [false, words.sideBySide],
                  [true, words.unified],
                ].map(([mode, name]) =>
                  renderActionButton({
                    label: name,
                    size: "sm",
                    pressed: unified === mode,
                    onClick: () => {
                      this._unified = mode;
                    },
                  }),
                )}
              </div>`
            : nothing}
        </div>
        <div role="status">
          ${notices.length > 0
            ? html`<ul class="notices">
                ${notices.map((notice) => html`<li>${notice}</li>`)}
              </ul>`
            : nothing}
        </div>
        ${drawn ? html`<div class="frame">${this.renderTable(state, unified, label)}</div>` : nothing}
      </section>`;
    }

    renderTable(state, unified, label) {
      const columns = unified ? 1 : 2;
      return html`<table aria-label=${state.title || label || nothing}>
        <thead>
          ${unified
            ? html`<tr>
                <th scope="col">
                  <div><span aria-hidden="true">${SIGNS.removed} </span>${this.renderSide(state.left)}</div>
                  <div><span aria-hidden="true">${SIGNS.added} </span>${this.renderSide(state.right)}</div>
                </th>
              </tr>`
            : html`<tr>
                <th scope="col">${this.renderSide(state.left)}</th>
                <th scope="col">${this.renderSide(state.right)}</th>
              </tr>`}
        </thead>
        ${state.hunks.map(
          (hunk) =>
            html`<tbody>
              ${hunk.header || hunk.notes.length > 0
                ? html`<tr class="part">
                    <th scope="rowgroup" colspan=${columns}>
                      ${hunk.header}${hunk.notes.map((note) => html`<p class="note">${note}</p>`)}
                    </th>
                  </tr>`
                : nothing}
              ${unified
                ? hunk.lines.map((line) => html`<tr>${this.renderUnified(line, state)}</tr>`)
                : pairLines(hunk.lines).map(
                    (row) => html`<tr>${this.renderCell(row.left, "left")}${this.renderCell(row.right, "right")}</tr>`,
                  )}
            </tbody>`,
        )}
      </table>`;
    }

    renderSide(side) {
      const href = rowLinkHref(side.href);
      return html`${side.label}${href ? html` <a class="am-link" href=${href}>${side.link || href}</a>` : nothing}`;
    }

    // A line that both columns have has one button, in the last.
    renderCell(line, name) {
      if (!line) return html`<td data-kind="none"></td>`;
      const last = name === "right" || line.kind === "removed";
      return this.renderLine(line, [[line[name]]], last);
    }

    // What could not be compared has what is known of either side, and says of which.
    renderUnified(line, state) {
      if (line.kind !== "unknown") return this.renderLine(line, [[line.left ?? line.right]], true);
      return this.renderLine(line, [[line.left, state.left.label], [line.right, state.right.label]], true);
    }

    renderLine(line, known, last) {
      return html`<td data-kind=${line.kind}>
        <div class="line">
          <span class="sign" aria-hidden="true">${SIGNS[line.kind]}</span>
          <div>
            ${line.kind === "unknown"
              ? html`<span class="said">${line.said}</span>`
              : line.kind === "context" || !line.said
                ? nothing
                : html`<span class="sr-only">${line.said}: </span>`}
            ${known
              .filter(([words]) => words !== null)
              .map(([words, of]) => html`${of ? html`<span class="note">${of}</span>` : nothing}<pre class="text">${words}</pre>`)}
            ${last ? line.notes.map((note) => html`<span class="note">${note}</span>`) : nothing}
          </div>
          ${last && line.address !== "" && this.props.receiptAction
            ? renderReceiptButton(this.props.receiptAction, () => this.openReceipt(line.address))
            : nothing}
        </div>
      </td>`;
    }
  }

  customElements.define(tag, AshAdminDiffView);
}
