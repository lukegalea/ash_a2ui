/**
 * The admin dataGrid's two layouts that are no table: `rows` (a list of rows, each with
 * its title, its values at the end and the rest behind a disclosure) and `cards` (one
 * card per row, headed by its title and badge).
 *
 * The grid stays the owner of a row: its identity, its click, its actions and what a
 * cell holds come from the element, passed as `grid`. Only the arrangement is here.
 */

/** The icon of a place, which heads a group and marks no cell. */
const HOME = ["M3 9.5L10 3.5l7 6", "M5 8v8.5h10V8", "M8.5 16.5v-4.5h3v4.5"];

/** How the columns of a row layout are placed, whatever order they came in. */
export function arrange(columns) {
  const placed = (name) => columns.filter((column) => column.placement === name);
  const [title, ...body] = columns.filter((column) => !column.placement);
  // The badge is the row layout's own, which the encoder sends right after the title.
  const badge = body[0]?.badge ? body[0] : null;
  return {
    title,
    badge,
    meta: badge ? body.slice(1) : body,
    leading: placed("leading"),
    trailing: placed("trailing"),
    expand: placed("expand"),
    group: placed("group")[0],
    groupSubtitle: placed("groupSubtitle")[0],
  };
}

/**
 * 3.87: whether `row` leaves out `column`, which says so (`hideEmpty`) and has no value there: no caption and no dash.
 * A value that does not apply and says why (3.82) is not left out, since the reason is something to read.
 */
export function leftOut(row, column, getByPath) {
  if (column?.hideEmpty !== true) return false;
  const value = getByPath(row, column.path);
  const empty = value === null || value === undefined || value === "" || (Array.isArray(value) && value.length === 0);
  const reason = typeof column.emptyReason?.path === "string" ? getByPath(row, column.emptyReason.path) : "";
  return empty && (reason === null || reason === undefined || reason === "");
}

/** Each run of consecutive rows with the same value of the group's column. */
export function runs(rows, valueOf) {
  const result = [];
  rows.forEach((row, index) => {
    const value = valueOf(row);
    const last = result.at(-1);
    if (last && last.value === value) last.rows.push({row, index});
    else result.push({value, rows: [{row, index}]});
  });
  return result;
}

export function gridLayouts({html, css, nothing, str, getByPath, cellIcon}) {
  const styles = css`
    .grid-rows,
    .grid-rows ul,
    .grid-cards {
      list-style: none;
      margin: 0;
      padding: 0;
    }
    .grid-rows {
      border: var(--am-border-width) solid var(--am-border);
      border-radius: var(--am-grid-radius);
      background: var(--am-surface);
      box-shadow: var(--am-grid-shadow);
    }
    .list-row {
      padding: var(--am-space-s) var(--am-space-l);
    }
    .grid-rows > li + li,
    .row-group .list-row {
      border-top: var(--am-border-width) solid var(--am-border);
    }
    .list-row.is-clickable {
      cursor: pointer;
    }
    .list-row.is-clickable:hover {
      background: var(--am-hover-tint);
    }
    .list-row:is(.is-current, .is-selected) {
      background: var(--am-grid-row-active);
    }
    .list-row.is-selected {
      box-shadow: inset 3px 0 0 var(--am-primary);
    }
    /* 3.77: the edge of the open row, which has no width until a theme gives it one. A border, since forced
     * colours draw that and no ground. */
    .list-row.is-current {
      position: relative;
    }
    .list-row.is-current::before {
      content: "";
      position: absolute;
      inset-block: 0;
      inset-inline-start: 0;
      border-inline-start: var(--ash-admin-row-open-edge-width, 0px) solid var(--ash-admin-row-open-edge-ink, var(--am-primary));
      pointer-events: none;
    }
    .list-row-line {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: var(--am-space-xs) var(--am-space-m);
    }
    .list-row-leading {
      flex: none;
      color: var(--am-text-muted);
      font-size: var(--am-font-size-s);
      font-weight: var(--am-font-weight-semibold);
    }
    .row-title,
    .card-title {
      min-width: 0;
      font-weight: var(--am-font-weight-semibold);
      overflow-wrap: anywhere;
    }
    .row-title {
      flex: 1 1 12rem;
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: var(--am-space-2xs) var(--am-space-s);
    }
    .list-row-trailing {
      display: flex;
      flex-wrap: wrap;
      justify-content: flex-end;
      gap: var(--am-space-2xs) var(--am-space-m);
      margin-inline-start: auto;
      text-align: end;
      font-variant-numeric: tabular-nums;
    }
    .list-row .card-actions {
      margin-top: 0;
    }
    .list-row .card-fields {
      margin-top: var(--am-space-xs);
    }
    .row-group-head {
      display: flex;
      align-items: center;
      gap: var(--am-space-s);
      padding: var(--am-space-s) var(--am-space-l);
      background: var(--am-surface-sunken);
    }
    .row-group-head svg {
      flex: none;
      color: var(--am-text-muted);
    }
    .row-group-title {
      font-weight: var(--am-font-weight-bold);
      overflow-wrap: anywhere;
    }
    .row-group-subtitle {
      color: var(--am-text-muted);
      font-size: var(--am-font-size-s);
      overflow-wrap: anywhere;
    }
    .card-head {
      display: flex;
      flex-wrap: wrap;
      align-items: baseline;
      justify-content: space-between;
      gap: var(--am-space-2xs) var(--am-space-m);
      margin-bottom: var(--am-space-s);
    }
    .card-title {
      font-size: var(--am-font-size-l);
    }
    .row-more {
      margin-top: var(--am-space-s);
    }
    .row-more > summary {
      width: fit-content;
      cursor: pointer;
      color: var(--am-link);
      font-size: var(--am-font-size-s);
    }
    .row-more > summary:focus-visible {
      outline: 2px solid var(--am-focus);
      outline-offset: 2px;
    }
    .row-more > .card-fields {
      margin-top: var(--am-space-xs);
    }
    .am-empty-text {
      color: var(--am-text-muted);
    }
    .grid-sorts {
      display: flex;
      flex-wrap: wrap;
      gap: var(--am-space-xs) var(--am-space-m);
      margin-bottom: var(--am-space-s);
    }
    .grid-footer {
      display: flex;
      flex-wrap: wrap;
      gap: var(--am-space-2xs) var(--am-space-m);
      margin: 0;
      padding: var(--am-space-s) var(--am-space-l);
      border-top: var(--am-border-width) solid var(--am-border);
      color: var(--am-text-muted);
      font-size: var(--am-font-size-s);
    }
    .grid-card > .grid-rows {
      border: 0;
      border-top: var(--am-border-width) solid var(--am-border);
      border-radius: 0;
      box-shadow: none;
    }
  `;

  // A value that is not there is said in the field's own words, when it has some.
  const cell = (grid, row, column) => {
    const value = getByPath(row, column.path);
    const empty = value === null || value === undefined || value === "" || (Array.isArray(value) && value.length === 0);
    return empty && str(column.emptyText) !== "" && !column.receipt && !column.action
      ? grid.renderMarked(row, column, html`<span class="am-empty-text">${str(column.emptyText)}</span>`)
      : grid.renderCell(row, column);
  };

  const fields = (grid, row, all) => {
    const columns = all.filter((column) => !leftOut(row, column, getByPath));
    return columns.length === 0
      ? nothing
      : html`<dl class="card-fields">
          ${columns.map(
            (column) => html`<div class="card-field">
              <dt>${str(column.label)}${grid.renderColumnHelp(column)}</dt>
              <dd data-a2ui-column=${column.path || nothing}>${cell(grid, row, column)}</dd>
            </div>`,
          )}
        </dl>`;
  };

  // A value beside the title has no caption to see, so its label is there to be heard.
  const bare = (grid, row, column, name) =>
    html`<span class=${name} data-a2ui-column=${column.path || nothing}
      ><span class="sr-only">${str(column.label)}: </span>${cell(grid, row, column)}</span
    >`;

  const foot = (grid, row, title) => (title ? grid.renderFootGauges(row, title) : nothing);

  const more = (grid, row, all) => {
    const columns = all.filter((column) => !leftOut(row, column, getByPath));
    return columns.length === 0
      ? nothing
      : html`<details class="row-more">
          <summary>${str(grid.controller?.props?.expandLabel) || "Show more"}</summary>
          ${fields(grid, row, columns)}
        </details>`;
  };

  const listRow = (grid, {row, index}, columns, rowActions, places) =>
    html`<li
      class=${grid.rowClass("list-row", row, index)}
      aria-current=${grid.isCurrentRow(row) ? "true" : nothing}
      data-a2ui-row-id=${grid.rowIdentity(row, index)}
      data-a2ui-region=${grid.rowRegion(row, columns)}
      @click=${grid.rowClickable() ? (event) => grid.onRowClick(event, index) : nothing}
    >
      <div class="list-row-line">
        ${grid.renderBulkBox(row, index, columns)}
        ${places.leading.map((column) => bare(grid, row, column, "list-row-leading"))}
        <div class="row-title">
          ${places.title
            ? html`<span data-a2ui-column=${places.title.path || nothing}>${cell(grid, row, places.title)}</span>`
            : nothing}
          ${places.badge ? bare(grid, row, places.badge, "row-badge") : nothing}
        </div>
        ${places.trailing.length > 0
          ? html`<div class="list-row-trailing">
              ${places.trailing.filter((column) => !leftOut(row, column, getByPath)).map((column) => bare(grid, row, column, "list-row-value"))}
            </div>`
          : nothing}
        ${grid.renderCardActions(row, index, rowActions)}
      </div>
      ${fields(grid, row, places.meta)} ${foot(grid, row, places.title)} ${more(grid, row, places.expand)}
    </li>`;

  const groupHead = (grid, row, places) => {
    const name = grid.controller?.props?.groupIcon;
    const icon = name === "home" ? HOME : cellIcon(name);
    return html`<div class="row-group-head">
      ${icon
        ? html`<svg viewBox="0 0 20 20" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.75"
            stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d=${icon.join(" ")}></path></svg>`
        : nothing}
      <div>
        <div class="row-group-title" data-a2ui-column=${places.group.path || nothing}>${cell(grid, row, places.group)}</div>
        ${places.groupSubtitle && str(getByPath(row, places.groupSubtitle.path)) !== ""
          ? html`<div class="row-group-subtitle" data-a2ui-column=${places.groupSubtitle.path || nothing}>
              ${cell(grid, row, places.groupSubtitle)}
            </div>`
          : nothing}
      </div>
    </div>`;
  };

  const renderRows = (grid, columns, rows, rowActions, label) => {
    const places = arrange(columns);
    const item = (entry) => listRow(grid, entry, columns, rowActions, places);
    if (!places.group)
      return html`<ul class="grid-rows" aria-label=${label || "Records"}>${rows.map((row, index) => item({row, index}))}</ul>`;
    return html`<ul class="grid-rows" aria-label=${label || "Records"}>
      ${runs(rows, (row) => str(getByPath(row, places.group.path))).map(
        (run) => html`<li class="row-group">
          ${groupHead(grid, run.rows[0].row, places)}
          <ul aria-label=${run.value || nothing}>${run.rows.map(item)}</ul>
        </li>`,
      )}
    </ul>`;
  };

  const renderCards = (grid, columns, rows, rowActions, label) => {
    const places = arrange(columns);
    const rest = columns.filter((column) => ![places.title, places.badge, ...places.expand].includes(column));
    return html`<ul class="grid-cards" aria-label=${label || "Records"}>
      ${rows.map(
        (row, index) => html`<li
          class=${grid.rowClass("card", row, index)}
          aria-current=${grid.isCurrentRow(row) ? "true" : nothing}
          data-a2ui-row-id=${grid.rowIdentity(row, index)}
          data-a2ui-region=${grid.rowRegion(row, columns)}
          @click=${grid.rowClickable() ? (event) => grid.onRowClick(event, index) : nothing}
        >
          <div class="card-head">
            ${grid.renderBulkBox(row, index, columns)}
            ${places.title
              ? html`<div class="card-title" data-a2ui-column=${places.title.path || nothing}>${cell(grid, row, places.title)}</div>`
              : nothing}
            ${places.badge ? bare(grid, row, places.badge, "row-badge") : nothing}
          </div>
          ${fields(grid, row, rest)} ${foot(grid, row, places.title)} ${more(grid, row, places.expand)} ${grid.renderCardActions(row, index, rowActions)}
        </li>`,
      )}
    </ul>`;
  };

  // Neither layout has a header to sort by, so the columns that sort are buttons above it.
  const renderSorts = (grid, columns) => {
    const sortable = grid.controller?.props?.sort ? columns.filter((column) => column.sortable) : [];
    return sortable.length === 0
      ? nothing
      : html`<div class="grid-sorts">${sortable.map((column) => grid.renderSortButton(column, true))}</div>`;
  };

  return {styles, renderRows, renderCards, renderSorts};
}
