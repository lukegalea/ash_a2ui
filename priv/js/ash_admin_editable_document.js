/**
 * Admin catalog 3.22: the editable document (`editableDocument`).
 *
 * A template's text, sent by the server as blocks of runs, with each value
 * an action input edited where it sits. The element draws; the server
 * decides. Every word is the server's (labels, the pending tag, the
 * buttons' names), every value's state starts from the server's drafts,
 * and every value is parsed on the server: the element never works a
 * value out.
 *
 * The drafts live in the surface's data model at the `draft` binding
 * (`/ui/document/<name>`), written whole, never a path inside it:
 *
 *     {values: {<field>: {text, state}},
 *      rows: {<rows>: [{key, cells: {<column>: {text, state}}}]}}
 *
 * A value's state is `filled` (the system filled it in: waiting for a
 * review), `missing` (the system could not find it: waiting too, drawn as
 * its label), `reviewed`, `typed` or `empty`. Confirming a waiting value
 * reviews it (a missing one stays blank) and moves focus to the next one; keeping a changed text
 * makes it typed (or empty) and sends the `checkAction` envelope
 * (document_check, quiet), for the server to write each value's message
 * and the rows' totals to the `check` binding. `submitAction`
 * (document_submit) sends the drafts; the server parses them again and runs
 * the action. 3.23: with `submitWhilePending: false` the submit is disabled
 * while any value waits; the server hands the action the values still
 * waiting, from the same drafts, and the action is the rule.
 *
 * The pure helpers below are the whole of that state, shared by the stock
 * element and a host's swap (ADR 0001, section 6): a swap subclasses the
 * stock element, draws from `documentView(props, editing)` and calls the
 * element's `startEdit`, `keepEdit`, `cancelEdit`, `confirm`, `removeRow`,
 * `addRow` and `submit`. A drawn value carries `data-a2ui-hole` (its
 * address key) so focus can move to it; its value control carries
 * `data-a2ui-hole-value`.
 */

/** The states a value can be in. */
export const HOLE_STATES = Object.freeze(["filled", "missing", "reviewed", "typed", "empty"]);

/** The states waiting for a person: filled in, or not found, by the system. */
export const PENDING_STATES = Object.freeze(["filled", "missing"]);

/** Whether a value waits for a person to review it. */
export function pendingHole(hole) {
  return PENDING_STATES.includes(hole?.state);
}

/** The attribute a drawn value carries: its address key (`holeKey`). */
export const HOLE_ATTRIBUTE = "data-a2ui-hole";

/** The attribute the focusable control of a drawn value carries. */
export const HOLE_VALUE_ATTRIBUTE = "data-a2ui-hole-value";

const obj = (value) => (value && typeof value === "object" && !Array.isArray(value) ? value : {});
const list = (value) => (Array.isArray(value) ? value : []);
const str = (value) => (value === null || value === undefined ? "" : String(value));

/** A plain JSON copy of a draft map; an empty draft for anything else. */
export function copyDraft(draft) {
  const copy = obj(draft) === draft ? JSON.parse(JSON.stringify(draft)) : {};
  return {values: obj(copy.values), rows: obj(copy.rows)};
}

/**
 * A value's address: `{field}` for a value in the text, `{rows, key,
 * column}` for a cell of a rows table (the row by its draft key).
 */
export function holeKey(address) {
  if (!address) return "";
  return address.rows !== undefined
    ? `rows:${address.rows}:${address.key}:${address.column}`
    : `field:${address.field}`;
}

/** The address a `holeKey` names, or null. */
export function holeAddress(key) {
  const parts = str(key).split(":");
  if (parts[0] === "field" && parts.length === 2) return {field: parts[1]};
  if (parts[0] === "rows" && parts.length === 4) return {rows: parts[1], key: parts[2], column: parts[3]};
  return null;
}

/** A value's `{text, state}` in `draft`; empty when it holds none. */
export function holeOf(draft, address) {
  const cell = address?.rows !== undefined
    ? obj(obj(list(obj(obj(draft).rows)[address.rows]).find((row) => row?.key === address.key)).cells)[address.column]
    : obj(obj(draft).values)[address?.field];
  const text = str(obj(cell).text);
  const state = HOLE_STATES.includes(obj(cell).state) ? obj(cell).state : text === "" ? "empty" : "typed";
  return {text, state};
}

function withHole(draft, address, hole) {
  const next = copyDraft(draft);
  if (address.rows !== undefined) {
    const rows = list(next.rows[address.rows]);
    const row = rows.find((candidate) => candidate?.key === address.key);
    if (!row) return next;
    row.cells = {...obj(row.cells), [address.column]: hole};
  } else {
    next.values[address.field] = hole;
  }
  return next;
}

/** The rows of a rows field in `draft`, each `{key, cells}`. */
export function draftRows(draft, rows) {
  return list(obj(obj(draft).rows)[rows]).filter((row) => row && typeof row.key === "string");
}

/**
 * Every value's address in document order: the text's values as their
 * runs place them, each rows table's cells row by row. A field placed
 * twice is listed once, where it first appears.
 */
export function holeOrder(document, draft) {
  const seen = new Set();
  const out = [];
  const push = (address) => {
    const key = holeKey(address);
    if (seen.has(key)) return;
    seen.add(key);
    out.push(address);
  };
  for (const block of list(obj(document).blocks)) {
    if (block?.kind === "rows") {
      const columns = list(obj(obj(obj(document).rows)[block.field]).columns);
      for (const row of draftRows(draft, block.field)) {
        for (const column of columns) push({rows: block.field, key: row.key, column: column.field});
      }
    } else {
      for (const run of list(block?.runs)) if (typeof run?.field === "string") push({field: run.field});
    }
  }
  return out;
}

/** How many values still wait for a person (filled or missing). */
export function pendingCount(document, draft) {
  return holeOrder(document, draft).filter((address) => pendingHole(holeOf(draft, address))).length;
}

/**
 * 3.23: whether the submit is disabled: the document says it waits
 * (`submitWhilePending: false`) and some value still waits. The server's
 * action refuses too; this only keeps the button from being pressed.
 */
export function submitBlocked(props, pending) {
  return props?.submitWhilePending === false && pending > 0;
}

/**
 * The draft with `text` kept at `address`: unchanged (the same object) when
 * the text is the one it holds; otherwise the value is typed, or empty for
 * a blank text. Typing a value reviews it.
 */
export function keepText(draft, address, text) {
  const current = holeOf(draft, address);
  const kept = str(text).trim();
  if (kept === current.text.trim()) return draft;
  return withHole(draft, address, {text: kept, state: kept === "" ? "empty" : "typed"});
}

/**
 * The draft with a waiting value at `address` reviewed (the same object
 * otherwise): a filled one keeps its text, a missing one stays blank.
 */
export function reviewHole(draft, address) {
  const current = holeOf(draft, address);
  if (!pendingHole(current)) return draft;
  return withHole(draft, address, {text: current.text, state: "reviewed"});
}

/**
 * The next waiting value after `address` in document order, wrapping round
 * to the first; null when none waits.
 */
export function nextPending(document, draft, address) {
  const order = holeOrder(document, draft);
  const from = order.findIndex((candidate) => holeKey(candidate) === holeKey(address));
  for (let step = 1; step <= order.length; step++) {
    const candidate = order[(from + step) % order.length];
    if (pendingHole(holeOf(draft, candidate))) return candidate;
  }
  return null;
}

/** The draft without the row `key` of the rows field `rows`. */
export function removeRow(draft, rows, key) {
  const next = copyDraft(draft);
  next.rows[rows] = draftRows(next, rows).filter((row) => row.key !== key);
  return next;
}

let rowCounter = 0;

/** The draft with an empty row added at the end of the rows field `rows`. */
export function addRow(document, draft, rows) {
  const next = copyDraft(draft);
  const columns = list(obj(obj(obj(document).rows)[rows]).columns);
  const keys = new Set(draftRows(next, rows).map((row) => row.key));
  let key;
  do key = `n${++rowCounter}`;
  while (keys.has(key));
  const cells = Object.fromEntries(columns.map((column) => [column.field, {text: "", state: "empty"}]));
  next.rows[rows] = [...draftRows(next, rows), {key, cells}];
  return next;
}

/** A value's message from the server's check, "" for none. */
export function holeError(check, draft, address) {
  if (address.rows === undefined) return str(obj(obj(check).errors)[address.field]);
  const index = draftRows(draft, address.rows).findIndex((row) => row.key === address.key);
  const messages = list(obj(obj(check).rowErrors)[address.rows])[index];
  return str(obj(messages)[address.column]);
}

/**
 * Everything a document draws, from its props and the value being edited
 * (an address key, or null): `label`, `hint`, `error` (the unavailable
 * message), `pages` (a list of pages, each a list of blocks: `{kind,
 * runs}` with each run `{text}` or `{hole}`, or `{kind: "rows", rows}`),
 * `pending`, `pendingText`, `submitLabel`, `submitDisabled` (3.23: the
 * submit waits until no value does). A hole is `{address, key, label,
 * kind, text, state, source, error, editing, placeholder}`; a rows view is
 * `{field, label, columns, rows: [{key, cells: [hole]}], total, totalLabel,
 * totalNote, addable, addLabel}`.
 */
export function documentView(props, editing = null) {
  const document = obj(props?.document);
  const draft = obj(props?.draft);
  const check = obj(props?.check);
  const fields = obj(document.fields);

  const hole = (address, meta, source) => {
    const {text, state} = holeOf(draft, address);
    const label = str(meta.label);
    return {
      address,
      key: holeKey(address),
      label,
      kind: str(meta.kind) || "text",
      text,
      state,
      source: PENDING_STATES.includes(state) ? str(source) : "",
      error: holeError(check, draft, address),
      editing: editing === holeKey(address),
      placeholder: `[${label}]`,
    };
  };

  const rowsView = (field) => {
    const meta = obj(obj(document.rows)[field]);
    const columns = list(meta.columns);
    return {
      field,
      label: str(meta.label),
      columns: columns.map((column) => ({field: str(column.field), label: str(column.label), kind: str(column.kind)})),
      rows: draftRows(draft, field).map((row) => ({
        key: row.key,
        cells: columns.map((column) => hole({rows: field, key: row.key, column: column.field}, column, meta.source)),
      })),
      total: meta.total ? str(obj(check.totals)[field]) : null,
      totalLabel: str(meta.totalLabel),
      totalNote: str(meta.totalNote),
      addable: meta.addable === true,
      addLabel: str(meta.addLabel),
    };
  };

  const pages = [[]];
  for (const block of list(document.blocks)) {
    if (block?.kind === "page_break") {
      pages.push([]);
    } else if (block?.kind === "rows") {
      pages[pages.length - 1].push({kind: "rows", rows: rowsView(block.field)});
    } else {
      const runs = list(block?.runs).map((run) =>
        typeof run?.field === "string"
          ? {hole: hole({field: run.field}, obj(fields[run.field]), obj(fields[run.field]).source)}
          : {text: str(run?.text)},
      );
      pages[pages.length - 1].push({kind: str(block?.kind) || "paragraph", runs});
    }
  }

  const pending = pendingCount(document, draft);
  const one = props?.pendingStatusOne;
  const pendingText =
    pending === 0 ? "" : str(pending === 1 && one ? one : props?.pendingStatus).replaceAll("%{count}", String(pending));

  return {
    label: str(props?.label),
    hint: str(props?.hint),
    error: str(document.error),
    pages: pages.filter((page, index) => page.length > 0 || index === 0),
    pending,
    pendingText,
    submitLabel: str(props?.submitLabel),
    submitDisabled: submitBlocked(props, pending),
    confirmLabel: str(props?.confirmLabel),
    removeRowLabel: str(props?.removeRowLabel),
  };
}

/** The envelope the element sends for `kind` ("checkAction" or "submitAction"), or null. */
export function documentSpec(props, kind, catalogId) {
  const action = props?.[kind];
  if (!action || typeof action.action !== "string") return null;
  return {name: action.action, context: {...(action.context || {})}, catalogId};
}

/**
 * Defines `ash-admin-editable-document`. Takes the admin catalog's shared
 * pieces (see `defineAdminElements` in ash_admin_catalog.js).
 */
export function defineEditableDocumentElement({
  A2uiLitElement,
  A2uiController,
  lit,
  api,
  tag,
  styles,
  renderActionButton,
  dispatchActionSpec,
  markActionBusy,
  applyWeight,
  bindingPath,
  catalogId,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminEditableDocument extends A2uiLitElement {
    static styles = [
      ...styles,
      css`
        :host {
          display: block;
        }
        .doc-bar {
          margin: 0;
          padding: var(--am-space-s) var(--am-space-m);
          font-weight: var(--am-font-weight-semibold);
        }
        .pages {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-l);
          padding: var(--am-space-l);
          background: var(--am-surface-muted, #e5e7eb);
        }
        .page {
          max-width: 55rem;
          width: 100%;
          margin: 0 auto;
          padding: var(--am-space-xl, 3rem);
          background: var(--am-surface, #fff);
          box-sizing: border-box;
          line-height: 1.8;
        }
        .page h2 {
          text-align: center;
          font-size: var(--am-font-size-m, 1rem);
        }
        .page h3 {
          font-size: var(--am-font-size-m, 1rem);
        }
        .hole {
          display: inline;
          white-space: normal;
        }
        .hole-value {
          font: inherit;
          color: inherit;
          border: none;
          padding: 0 0.125rem;
          background: transparent;
          text-decoration: underline;
          cursor: text;
        }
        .hole[data-state="filled"] .hole-value,
        .hole[data-state="missing"] .hole-value {
          background: var(--am-warning-surface, #fef3c7);
        }
        .hole[data-state="missing"] .hole-value {
          color: var(--am-text-muted, #6b7280);
        }
        .hole[data-state="reviewed"] .hole-value {
          background: var(--am-success-surface, #dcfce7);
        }
        .hole[data-state="empty"] .hole-value {
          color: var(--am-text-muted, #6b7280);
        }
        .hole-confirm {
          font: inherit;
          border: none;
          background: transparent;
          cursor: pointer;
        }
        .hole-input {
          font: inherit;
          min-width: 6ch;
        }
        .hole-error {
          color: var(--am-danger, #b91c1c);
          font-size: var(--am-font-size-s, 0.875rem);
          margin-inline-start: 0.25rem;
        }
        table.rows {
          width: 100%;
          border-collapse: collapse;
        }
        table.rows th,
        table.rows td {
          text-align: start;
          vertical-align: top;
          padding: 0.25rem;
        }
        .hint {
          margin: var(--am-space-s) var(--am-space-m);
          color: var(--am-text-muted, #6b7280);
        }
        .doc-actions {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          justify-content: flex-end;
          gap: var(--am-space-s);
          padding: var(--am-space-s) var(--am-space-m);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get surface() {
      return this.context?.dataContext?.surface;
    }

    willUpdate(changedProperties) {
      super.willUpdate(changedProperties);
      applyWeight(this, this.controller?.props);
    }

    /** The address key of the value being edited, or null. */
    editing() {
      return this._amEditing ?? null;
    }

    /** Whether a submit is on its way. */
    busy() {
      return Boolean(this._amSubmitBusy);
    }

    /** Writes the drafts whole at the `draft` binding's path. */
    writeDraft(next) {
      const dataModel = this.surface?.dataModel;
      const path = this.draftPath();
      if (!dataModel || !path || !next) return false;
      dataModel.set(path, next);
      return true;
    }

    /** The data-model path of the drafts (the `draft` binding's). */
    draftPath() {
      return bindingPath(this.context?.componentModel?.properties?.draft);
    }

    draft() {
      return copyDraft(this.controller?.props?.draft);
    }

    send(kind) {
      const spec = documentSpec(this.controller?.props, kind, catalogId);
      if (!spec || !this.context?.componentModel) return null;
      return dispatchActionSpec(this.context, spec);
    }

    /** Opens the value at `address` as an input. */
    startEdit(address) {
      if (this._amSubmitBusy) return;
      this._amEditing = holeKey(address);
      this.requestUpdate();
      this.updateComplete.then(() => {
        const input = this.renderRoot?.querySelector?.(`[${HOLE_ATTRIBUTE}="${this._amEditing}"] input`);
        if (input) {
          input.focus();
          if (typeof input.select === "function") input.select();
        }
      });
    }

    /**
     * Keeps `text` at `address` and closes the input: a changed text is
     * typed (or empty), written to the drafts, and checked by the server.
     */
    keepEdit(address, text) {
      const key = holeKey(address);
      if (this._amEditing === key) this._amEditing = null;
      const draft = this.draft();
      const next = keepText(draft, address, text);
      if (next !== draft && this.writeDraft(next)) this.send("checkAction");
      this.requestUpdate();
      this.focusHole(key);
    }

    /** Closes the input with nothing kept. */
    cancelEdit() {
      const key = this._amEditing;
      this._amEditing = null;
      this.requestUpdate();
      if (key) this.focusHole(key);
    }

    /** Reviews the filled value at `address` and moves focus to the next one waiting. */
    confirm(address) {
      const draft = this.draft();
      const next = reviewHole(draft, address);
      if (next === draft) return;
      this.writeDraft(next);
      const following = nextPending(this.controller?.props?.document, next, address);
      this.focusHole(holeKey(following || address));
    }

    /** Removes a row of a rows table. */
    removeRow(rows, key) {
      if (this.writeDraft(removeRow(this.draft(), rows, key))) this.send("checkAction");
    }

    /** Adds an empty row to a rows table and opens its first cell. */
    addRow(rows) {
      const next = addRow(this.controller?.props?.document, this.draft(), rows);
      if (!this.writeDraft(next)) return;
      const added = draftRows(next, rows).at(-1);
      const column = list(obj(obj(obj(this.controller?.props?.document).rows)[rows]).columns)[0];
      if (added && column) this.startEdit({rows, key: added.key, column: column.field});
    }

    /** Sends the submit, with the drafts; nothing while it waits for reviews (3.23). */
    submit() {
      if (this._amSubmitBusy) return;
      const props = this.controller?.props;
      if (submitBlocked(props, pendingCount(props?.document, props?.draft))) return;
      if (!this.send("submitAction")) return;
      this._amSubmitBusy = true;
      markActionBusy(this);
      this.requestUpdate();
    }

    onActionSettled() {
      this._amSubmitBusy = false;
    }

    focusHole(key) {
      if (!key) return;
      this.updateComplete.then(() => {
        const target = this.renderRoot?.querySelector?.(`[${HOLE_ATTRIBUTE}="${key}"] [${HOLE_VALUE_ATTRIBUTE}]`);
        if (target && typeof target.focus === "function") target.focus();
      });
    }

    onInputKey(event, address) {
      if (event.key === "Enter") {
        event.preventDefault();
        this.keepEdit(address, event.currentTarget.value);
      } else if (event.key === "Escape") {
        event.preventDefault();
        this.cancelEdit();
      }
    }

    onInputBlur(event, address) {
      if (this._amEditing === holeKey(address)) this.keepEdit(address, event.currentTarget.value);
    }

    // --- drawing (seams for a swap) ------------------------------------------

    /** One value: its text (or label in brackets), its confirm and its message. */
    renderHole(hole, view) {
      const errorId = `${hole.key}-error`;
      const control = hole.editing
        ? html`<input
            class="hole-input"
            type="text"
            .value=${hole.text}
            aria-label=${hole.label}
            aria-invalid=${hole.error ? "true" : "false"}
            aria-describedby=${hole.error ? errorId : nothing}
            inputmode=${hole.kind === "number" || hole.kind === "money" ? "decimal" : nothing}
            size=${Math.max(hole.text.length, hole.label.length, 6)}
            @keydown=${(event) => this.onInputKey(event, hole.address)}
            @blur=${(event) => this.onInputBlur(event, hole.address)}
          />`
        : html`<button
            type="button"
            class="hole-value"
            data-a2ui-hole-value
            aria-label=${`${hole.label}: ${hole.text || hole.placeholder}`}
            aria-invalid=${hole.error ? "true" : "false"}
            aria-describedby=${hole.error ? errorId : nothing}
            title=${hole.source || nothing}
            @click=${() => this.startEdit(hole.address)}
          >${hole.text || hole.placeholder}</button>`;
      return html`<span class="hole" data-a2ui-hole=${hole.key} data-state=${hole.state}
        >${control}${pendingHole(hole) && !hole.editing
          ? html`<button type="button" class="hole-confirm" aria-label=${`${view.confirmLabel}: ${hole.label}`}
              @click=${() => this.confirm(hole.address)}>✓</button>`
          : nothing}${hole.error
          ? html`<span class="hole-error" id=${errorId}>${hole.error}</span>`
          : nothing}</span
      >`;
    }

    renderRuns(runs, view) {
      return runs.map((run) => (run.hole ? this.renderHole(run.hole, view) : run.text));
    }

    /** A rows table: a header, a row per draft row with its remove, the total, the add. */
    renderRows(rows, view) {
      return html`<table class="rows" aria-label=${rows.label}>
          <thead>
            <tr>
              ${rows.columns.map((column) => html`<th scope="col">${column.label}</th>`)}
              <th scope="col"><span class="sr-only">${view.removeRowLabel}</span></th>
            </tr>
          </thead>
          <tbody>
            ${rows.rows.map(
              (row) => html`<tr data-row=${row.key}>
                ${row.cells.map((cell) => html`<td>${this.renderHole(cell, view)}</td>`)}
                <td>${renderActionButton({
                  label: html`<span aria-hidden="true">×</span><span class="sr-only">${view.removeRowLabel}</span>`,
                  tone: "quiet",
                  size: "sm",
                  onClick: () => this.removeRow(rows.field, row.key),
                })}</td>
              </tr>`,
            )}
          </tbody>
          ${rows.total !== null
            ? html`<tfoot>
                <tr>
                  <th scope="row" colspan=${Math.max(rows.columns.length - 1, 1)}>
                    ${rows.totalLabel}${rows.totalNote ? html`<br /><small>${rows.totalNote}</small>` : nothing}
                  </th>
                  <td data-total>${rows.total}</td>
                </tr>
              </tfoot>`
            : nothing}
        </table>
        ${rows.addable
          ? renderActionButton({label: rows.addLabel, size: "sm", onClick: () => this.addRow(rows.field)})
          : nothing}`;
    }

    renderBlock(block, view) {
      if (block.kind === "rows") return this.renderRows(block.rows, view);
      const runs = this.renderRuns(block.runs, view);
      if (block.kind === "title") return html`<h2>${runs}</h2>`;
      if (block.kind === "heading") return html`<h3>${runs}</h3>`;
      return html`<p>${runs}</p>`;
    }

    /** The submit, with the tag counting the values still waiting. */
    renderBar(view) {
      return html`<div class="doc-actions">
        ${view.pendingText ? html`<span class="am-badge" data-tone="warning" aria-live="polite">${view.pendingText}</span>` : nothing}
        ${renderActionButton({
          label: view.submitLabel,
          tone: "primary",
          busy: this.busy(),
          disabled: view.submitDisabled,
          onClick: () => this.submit(),
        })}
      </div>`;
    }

    render() {
      const props = this.controller?.props;
      if (!props) return nothing;
      const view = documentView(props, this.editing());
      if (view.error) {
        return html`<section aria-label=${view.label}><p class="doc-bar">${view.label}</p><p role="alert">${view.error}</p></section>`;
      }
      return html`<section aria-label=${view.label} data-pending=${view.pending}>
        <p class="doc-bar">${view.label}</p>
        <div class="pages">
          ${view.pages.map((page) => html`<article class="page">${page.map((block) => this.renderBlock(block, view))}</article>`)}
        </div>
        ${view.hint ? html`<p class="hint">${view.hint}</p>` : nothing}
        ${this.renderBar(view)}
      </section>`;
    }
  }

  customElements.define(tag, AshAdminEditableDocument);
}
