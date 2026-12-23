/**
 * The rows of an admin dataGrid that a person ticks for the actions over it (catalog
 * 3.84, `bulkSelect`): a checkbox on each row, in the table and in every other layout.
 *
 * A tick is kept where the encoder keeps it for a list drawn from basic components, at
 * the row itself (`_selected`). The buttons over the grid send the rows as they are, and
 * the server reads the ticked ones again. Rows that the server writes come without a
 * tick, so none outlasts the page it was made on.
 *
 * The grid stays the owner of a row: its identity and what a cell holds come from the
 * element, passed as `grid`.
 */
export function bulkSelection({html, css, nothing, str, getByPath}) {
  const styles = css`
    .row-check {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      gap: var(--am-space-xs);
      /* A target of 24px, which is the line of the densest row. */
      min-width: 1.5rem;
      min-height: 1.5rem;
      cursor: pointer;
    }
    .row-check input,
    .grid-table tbody .row-check input {
      flex: none;
      width: 1rem;
      height: 1rem;
      min-height: 0;
      margin: 0;
      padding: 0;
      accent-color: var(--am-primary);
      cursor: inherit;
    }
    .row-check input:focus-visible {
      outline: 2px solid var(--am-focus);
      outline-offset: 2px;
    }
    .grid-table :is(th, td).cell-check {
      width: 1.5rem;
      padding-inline: var(--am-space-m) 0;
      white-space: nowrap;
    }
    .card > .row-check {
      justify-content: flex-start;
      min-height: 2.75rem;
      font-size: var(--am-font-size-s);
    }
    .card-head > .row-check,
    .list-row-line > .row-check {
      flex: none;
    }
    .card-head > .row-check {
      align-self: center;
    }
    .card-head > .row-check + .card-title {
      flex: 1 1 8rem;
    }
  `;

  /** What the grid's rows are ticked with ({path, label}), or null. */
  const choice = (grid) => {
    const select = grid.controller?.props?.bulkSelect;
    return select && typeof select === "object" && typeof select.path === "string" && select.path !== "" ? select : null;
  };

  // The row as the surface has it now, which is what a button over the grid sends. What the grid draws is a copy that a
  // tick does not change. Null where the row is another by now, or gone: the server has written the rows and they are
  // not drawn yet.
  const rowNow = (grid, row, index) => {
    const now = grid.rowsBasePath ? grid.surface?.dataModel?.get(grid.rowBasePath(index)) : null;
    return now && typeof now === "object" && grid.rowIdentity(now, index) === grid.rowIdentity(row, index) ? now : null;
  };

  const isTicked = (grid, row, index) => {
    const select = choice(grid);
    return select !== null && getByPath(rowNow(grid, row, index), select.path) === true;
  };

  // The tick was for the record that was shown, so it is not given to what is in its place.
  const tick = (grid, row, index, event) => {
    if (rowNow(grid, row, index))
      grid.surface.dataModel.set(`${grid.rowBasePath(index)}/${choice(grid).path}`, event.target.checked);
    else event.target.checked = false;
    grid.requestUpdate();
  };

  /** Draws the grid again when a row is ticked, and when the server writes rows that differ in their ticks alone. */
  const watch = (grid) => {
    const path = choice(grid) === null ? null : grid.rowsBasePath;
    const dataModel = path ? grid.surface?.dataModel : null;
    if (!dataModel) return unwatch(grid);
    if (grid._amTicks?.path === path && grid._amTicks.dataModel === dataModel) return;
    unwatch(grid);
    grid._amTicks = {path, dataModel, subscription: dataModel.subscribe(path, () => grid.requestUpdate())};
  };

  const unwatch = (grid) => {
    grid._amTicks?.subscription?.unsubscribe();
    grid._amTicks = null;
  };

  // "Select: Annual policy review". A screen reader that goes from box to box hears no cell of the row.
  const nameOf = (grid, row, columns) => {
    const title = columns.find((column) => !column.placement);
    const value = title ? getByPath(row, title.path) : null;
    const words = str(choice(grid).label) || "Select";
    return value === null || value === undefined || value === "" || typeof value === "object" ? words : `${words}: ${grid.cellValue(row, title)}`;
  };

  /** The checkbox of a row; `worded` where nothing heads the place it is in. */
  const box = (grid, row, index, columns, {worded = false} = {}) =>
    choice(grid) === null
      ? nothing
      : html`<label class="row-check"
          ><input
            type="checkbox"
            data-a2ui-bulk-select
            aria-label=${nameOf(grid, row, columns)}
            .checked=${isTicked(grid, row, index)}
            @change=${(event) => tick(grid, row, index, event)}
          />${worded ? html`<span aria-hidden="true">${str(choice(grid).label) || "Select"}</span>` : nothing}</label
        >`;

  const headCell = (grid) =>
    choice(grid) === null
      ? nothing
      : html`<th scope="col" class="cell-check"><span class="sr-only">${str(choice(grid).label) || "Select"}</span></th>`;

  // A click that misses the box by a little opens no row.
  const cell = (grid, row, index, columns) =>
    choice(grid) === null
      ? nothing
      : html`<td class="cell-check" @click=${(event) => event.stopPropagation()}>${box(grid, row, index, columns)}</td>`;

  return {styles, isTicked, watch, unwatch, box, headCell, cell};
}
