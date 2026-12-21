/**
 * The admin catalog's `matrixGrid` element (catalog 3.65): a `display :matrix` table whose
 * cells have something beside their text, a mark, how far they were tested, how far their
 * sources disagree or a receipt (`AshA2ui.Matrix`). A matrix without those is drawn with basic
 * components and does not use it.
 *
 * The grid is bound whole at `matrix` (`/_matrix_<table>`), and `beside` names what every cell
 * of it has. The server decides what is known. This file does not draw more than it says: a
 * cell that is not there, has no text, or is the value of no record and comes without a mark,
 * is drawn as unknown, and so is a cell of a marked matrix that comes without its mark.
 *
 * It is one `<table>` with a header for each column and each row, which stay in sight while
 * the cells scroll under them. It is a WAI-ARIA grid (3.78, before only with receipts): one cell
 * is in the tab order, the arrows, Home and End move between the cells, and Control with Home or
 * End goes to the first or the last. With receipts, Enter or Space opens that of the cell that has
 * the focus. One that has no cells yet has nothing to move between, and what scrolls is in the
 * tab order.
 *
 * The marks are drawn small, their words being their names and tooltips, so the ones that are
 * in the matrix are said once more under it, for paper and for fingers.
 *
 * A matrix of yes and no (3.68) shows the sign of each value in the place of its word, so that its
 * columns are even. The word is the cell's name and tooltip, and is under the table beside its
 * sign, apart from the marks: the one is what the value is, the other how it is known.
 *
 * The heading over the headings of the rows may be left undrawn (3.83, `hideCorner`), where what they are is plain. A
 * screen reader reads it as before.
 *
 * Tokens (3.69): `--ash-admin-matrix-header-font`, `-font-size`, `-font-weight`, `-transform` and
 * `-tracking`, for the headings of the columns. `--ash-admin-matrix-height`, how high the matrix gets before it scrolls.
 * 3.76: `--ash-admin-matrix-header-align` and `--ash-admin-matrix-cell-align`, `start`, `center` or `end`, for the
 * headings of the columns and for the cells, and `--ash-admin-matrix-row-font-weight`, for the headings of the rows.
 * 3.80: `--ash-admin-matrix-line-width` and `-line-color`, for every line of it; `-cell-height`, the least height of
 * what is in a cell, its mark included; `-row-width`, for the headings of the rows, and `-column-width`, for each of
 * the other columns, which are then as wide as each other whatever is in them, and leave the rest to the headings.
 */

import {GAUGE_KINDS, gaugeEntry, markEntry} from "./ash_admin_marks.js";

const DEFAULT_STRINGS = {unknown: "Not known"};

const isObject = (value) => Boolean(value) && typeof value === "object" && !Array.isArray(value);
const list = (value) => (Array.isArray(value) ? value : []);
const text = (value) => (typeof value === "string" ? value.trim() : "");
const heading = (value, unknown) => text(value?.text) || unknown;

const SIGNS = ["yes", "no"];

function readCell(cell, {marked, signed, gauges, unknown}) {
  const said = isObject(cell) ? text(cell.text) : "";
  const known = said !== "" ? cell : {};
  const bare = !marked && known.recorded === true && known.mark === undefined;
  const address = list(known.receipt)[0]?.address;
  return {
    text: said || unknown,
    mark: bare ? null : markEntry(known.mark),
    gauges: gauges.map((kind) => [kind, gaugeEntry(kind, known[kind])]),
    address: text(address) === "" ? "" : address,
    // Only the value of a record is a yes or a no. Where nothing is known the mark says so alone, and any other
    // words are written out: they say more than it does.
    sign: signed && known.recorded === true && SIGNS.includes(known.sign) ? known.sign : null,
    wordless: signed && known.recorded !== true && (said === "" || said === unknown),
  };
}

/**
 * The bound grid with only what can be drawn left in it: the headings, and for each row its
 * heading and a cell for every column, whatever came.
 */
export function readMatrix(value, beside = [], unknown = DEFAULT_STRINGS.unknown) {
  const has = list(beside);
  const how = {marked: has.includes("mark"), signed: has.includes("sign"), gauges: GAUGE_KINDS.filter((kind) => has.includes(kind)), unknown};
  const [corner, ...columns] = list(value?.columns).map((column) => heading(column, unknown));
  const rows = list(value?.rows).map((row) => {
    const [head, ...cells] = list(row?.cells);
    // With more or fewer cells than columns, nothing says which is whose.
    const paired = cells.length === columns.length;
    return {heading: heading(head, unknown), cells: columns.map((_, index) => readCell(paired ? cells[index] : null, how))};
  });
  return {corner: corner ?? "", columns, rows, signed: how.signed};
}

const nameOf = ({mark, evidence, label}) => `${mark} ${evidence ?? ""} ${label}`;

/** One of each mark that is in the grid, in the order it is met. */
export function marksIn({rows}) {
  const found = new Map();
  for (const {cells} of rows)
    for (const {mark} of cells) if (mark) found.set(nameOf(mark), mark);
  return [...found.values()];
}

/** Those of them that are round a no somewhere in the grid. */
export function marksOfNo({rows}) {
  return new Set(rows.flatMap(({cells}) => cells.filter(({mark, sign}) => mark && sign === "no").map(({mark}) => nameOf(mark))));
}

/** The signs that are in the grid, a yes before a no, each with its word. */
export function signsIn({rows}) {
  const words = Object.fromEntries(rows.flatMap(({cells}) => cells.filter(({sign}) => sign).map((cell) => [cell.sign, cell.text])));
  return SIGNS.filter((sign) => words[sign]).map((sign) => [sign, words[sign]]);
}

const MOVES = {
  ArrowUp: ([row, column]) => [row - 1, column],
  ArrowDown: ([row, column]) => [row + 1, column],
  ArrowLeft: ([row, column]) => [row, column - 1],
  ArrowRight: ([row, column]) => [row, column + 1],
  Home: ([row], _last, all) => [all ? 0 : row, 0],
  End: ([row], [lastRow, lastColumn], all) => [all ? lastRow : row, lastColumn],
};
const MIRRORED = {ArrowLeft: "ArrowRight", ArrowRight: "ArrowLeft"};

export function defineMatrixElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderMark,
  renderSign,
  renderSignedMark,
  renderGauged,
  renderReceiptButton,
  adminActionSpec,
  dispatchActionSpec,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminMatrixGrid extends A2uiLitElement {
    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
          container-type: inline-size;
        }
        .region {
          max-height: var(--ash-admin-matrix-height, 40rem);
          border: var(--ash-admin-matrix-line-width, var(--am-border-width)) solid var(--ash-admin-matrix-line-color, var(--am-border));
          border-radius: var(--am-radius-s);
          overflow: auto;
        }
        .region:focus-visible {
          outline: 2px solid var(--am-focus);
          outline-offset: 2px;
        }
        /* Not collapsed: a line that two cells share does not move with a header that stays. */
        table {
          min-width: 100%;
          width: max-content;
          border-collapse: separate;
          border-spacing: 0;
          font-size: var(--am-font-size-s);
        }
        th,
        td {
          /* What only a screen reader gets is placed, and stays in its cell. */
          position: relative;
          padding: var(--am-space-2xs) var(--am-space-xs);
          border: 0 solid var(--ash-admin-matrix-line-color, var(--am-border));
          border-block-end-width: var(--ash-admin-matrix-line-width, var(--am-border-width));
          border-inline-end-width: var(--ash-admin-matrix-line-width, var(--am-border-width));
          text-align: start;
          vertical-align: middle;
        }
        tbody tr:last-child > * {
          border-block-end: 0;
        }
        tr > :last-child {
          border-inline-end: 0;
        }
        th {
          position: sticky;
          z-index: 1;
          background: var(--am-surface);
          font-weight: var(--am-font-weight-medium);
        }
        thead th {
          inset-block-start: 0;
          vertical-align: bottom;
          font-family: var(--ash-admin-matrix-header-font, inherit);
          font-size: var(--ash-admin-matrix-header-font-size, inherit);
          font-weight: var(--ash-admin-matrix-header-font-weight, var(--am-font-weight-medium));
          text-transform: var(--ash-admin-matrix-header-transform, inherit);
          letter-spacing: var(--ash-admin-matrix-header-tracking, inherit);
        }
        thead th:not(:first-child) {
          text-align: var(--ash-admin-matrix-header-align, start);
        }
        tbody th {
          font-weight: var(--ash-admin-matrix-row-font-weight, var(--am-font-weight-medium));
        }
        tr > th:first-child {
          inset-inline-start: 0;
          --am-matrix-words: var(--ash-admin-matrix-row-width);
        }
        tr > :not(:first-child) {
          width: var(--ash-admin-matrix-column-width, auto);
        }
        thead th:first-child {
          z-index: 2;
        }
        .words {
          display: block;
          width: max-content;
          min-width: var(--am-matrix-words, 0px);
          max-width: var(--am-matrix-words, 12rem);
          overflow-wrap: anywhere;
        }
        td .words {
          max-width: 16rem;
        }
        /* In line, so that the alignment of its heading moves it. 3.86: a theme sets how wide it gets before its
         * words wrap. */
        thead th:not(:first-child) .words {
          display: inline-block;
          max-width: var(--ash-admin-matrix-header-width, 12rem);
          vertical-align: top;
          text-align: start;
        }
        .cell {
          display: flex;
          align-items: center;
          justify-content: var(--ash-admin-matrix-cell-align, start);
          gap: var(--am-space-2xs);
          min-height: var(--ash-admin-matrix-cell-height, 0px);
          text-align: start;
        }
        .cell .am-mark {
          display: inline-grid;
          align-content: center;
          min-height: var(--ash-admin-matrix-cell-height, 0px);
        }
        .cell .am-btn {
          margin-inline-start: auto;
        }
        td:focus-visible {
          outline: 2px solid var(--am-focus);
          outline-offset: -2px;
        }
        .legend {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-xs);
          margin: var(--am-space-xs) 0 0;
          padding: 0;
          list-style: none;
        }
        .legend-sign {
          display: flex;
          align-items: center;
          gap: var(--am-space-2xs);
          font-size: var(--am-font-size-s);
        }
        /* 3.80: a no, where a theme has one look another than a yes. */
        .legend-no {
          display: none;
        }
        @container style(--ash-admin-mark-no-ink) or style(--ash-admin-mark-no-ground) {
          :host .legend-no {
            display: list-item;
          }
        }
        /* A mark round its word alone. */
        .legend .am-mark-chip {
          display: flex;
        }
        .legend .am-mark-value {
          display: none;
        }
        /* With :host, or the rules above are the stronger ones: in a document's own tree they get the element's
         * name, and those in here do not. */
        @container (max-width: 30rem) {
          :host tbody th .words,
          :host thead th:first-child .words {
            min-width: 0;
            max-width: 6.5rem;
          }
          :host td .words {
            max-width: 9rem;
          }
        }
        @media print {
          .region {
            min-width: 100%;
            width: max-content;
            max-height: none;
            overflow: visible;
          }
          th {
            position: static;
          }
          tr {
            break-inside: avoid;
          }
          .cell .am-btn {
            display: none;
          }
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    willUpdate(changed) {
      super.willUpdate?.(changed);
      const {matrix, beside} = this.props ?? {};
      if (this._state && matrix === this._bound && beside === this._beside) return;
      this._bound = matrix;
      this._beside = beside;
      this._state = readMatrix(matrix, beside, text(this.props?.strings?.unknown) || undefined);
    }

    updated(changed) {
      super.updated(changed);
      if (this.props) applyWeight(this, this.props);
      this.rest();
    }

    get receipts() {
      return Boolean(this.props?.receipt);
    }

    get cells() {
      return [...this.renderRoot.querySelectorAll("tbody tr")].map((row) => [...row.querySelectorAll("td")]);
    }

    // One cell is in the tab order, the last one that had the focus.
    rest() {
      for (const button of this.renderRoot.querySelectorAll("td [data-am-button]")) button.tabIndex = -1;
      const {cells} = this;
      const [row, column] = this._at ?? [0, 0];
      const cell = cells[row]?.[column] ?? cells[0]?.[0];
      for (const other of this.renderRoot.querySelectorAll('td[tabindex="0"]')) other.tabIndex = -1;
      if (cell) cell.tabIndex = 0;
    }

    placeOf(event) {
      const cell = event.composedPath().find((element) => element.localName === "td");
      return cell ? [cell.parentElement.sectionRowIndex, cell.cellIndex - 1] : null;
    }

    onFocusIn(event) {
      const at = this.placeOf(event);
      if (!at) return;
      this._at = at;
      this.rest();
    }

    onKeyDown(event) {
      const at = this.placeOf(event);
      if (!at || event.altKey || event.metaKey || event.shiftKey) return;
      if (event.key === "Enter" || event.key === " ") {
        // On the button the browser presses it. Without one, Space scrolls.
        if (!this.receipts || event.target.localName !== "td") return;
        event.preventDefault();
        this.openReceipt(this._state.rows[at[0]]?.cells[at[1]]?.address);
        return;
      }
      const mirrored = getComputedStyle(this).direction === "rtl";
      const move = MOVES[(mirrored && MIRRORED[event.key]) || event.key];
      if (!move) return;
      event.preventDefault();
      const {cells} = this;
      const [row, column] = move(at, [cells.length - 1, cells[0].length - 1], event.ctrlKey);
      const next = cells[row]?.[column];
      if (!next) return;
      next.focus({preventScroll: true});
      // Out from under the headers, which stay where they are.
      const [head] = this.renderRoot.querySelectorAll("thead th");
      const region = this.renderRoot.querySelector(".region");
      region.style.scrollPaddingBlockStart = `${head.offsetHeight}px`;
      region.style.scrollPaddingInlineStart = `${head.offsetWidth}px`;
      next.scrollIntoView?.({block: "nearest", inline: "nearest"});
    }

    openReceipt(address) {
      const spec = address ? adminActionSpec(this.props.receipt) : null;
      if (spec && this.context?.componentModel)
        dispatchActionSpec(this.context, {...spec, context: {...spec.context, value: address}});
    }

    render() {
      const {props, _state: state} = this;
      if (!props || state.rows.length === 0) return nothing;
      const label = text(props.label) || nothing;
      const grid = state.rows.some((row) => row.cells.length > 0);
      return html`<div
          class="region"
          role=${grid ? nothing : "region"}
          tabindex=${grid ? nothing : "0"}
          aria-label=${grid ? nothing : label}
        >
          <table
            role=${grid ? "grid" : nothing}
            aria-label=${label}
            @focusin=${grid ? this.onFocusIn : nothing}
            @keydown=${grid ? this.onKeyDown : nothing}
          >
            <thead>
              <tr>
                ${[state.corner, ...state.columns].map(
                  (name, index) => html`<th scope="col"><span class=${index === 0 && props.hideCorner === true ? "sr-only" : "words"}>${name}</span></th>`,
                )}
              </tr>
            </thead>
            <tbody>
              ${state.rows.map(
                (row) =>
                  html`<tr>
                    <th scope="row"><span class="words">${row.heading}</span></th>
                    ${row.cells.map((cell, index) => this.renderCell(cell, row.heading, state.columns[index]))}
                  </tr>`,
              )}
            </tbody>
          </table>
        </div>
        ${this.renderLegend(state)}`;
    }

    renderCell(cell, row, column) {
      const value = this.renderValue(cell, this._state);
      return html`<td tabindex="-1">
        <div class="cell">
          ${renderGauged(cell.gauges, value, {inline: true})}${this.receipts && cell.address !== ""
            ? renderReceiptButton({...this.props.receipt, label: `${text(this.props.receipt.label)}: ${row}, ${column}`}, () =>
                this.openReceipt(cell.address),
              )
            : nothing}
        </div>
      </td>`;
    }

    renderValue({sign, wordless, mark, text: said}, {signed}) {
      if (mark && (sign || wordless)) return renderSignedMark(mark, sign, said);
      if (sign) return renderSign(sign, said);
      const words = html`<span class="words">${said}</span>`;
      return mark ? renderMark(mark, words, {inline: true, signed}) : words;
    }

    // Each cell says its own value and its own mark to a screen reader.
    renderLegend(state) {
      const [signs, marks, ofNo] = [signsIn(state), marksIn(state), marksOfNo(state)];
      const entries = (items) => (items.length === 0 ? nothing : html`<ul class="legend" aria-hidden="true">${items}</ul>`);
      return [
        entries(signs.map(([sign, word]) => html`<li class="legend-sign">${renderSign(sign, nothing)}${word}</li>`)),
        entries(
          marks.map(
            (mark) => html`<li>${renderMark(mark, nothing, {signed: state.signed})}</li>
              ${ofNo.has(nameOf(mark))
                ? html`<li class="legend-no">${renderMark({...mark, sign: "no"}, nothing, {signed: true, answer: "no"})}</li>`
                : nothing}`,
          ),
        ),
      ];
    }
  }

  customElements.define(tag, AshAdminMatrixGrid);
}
