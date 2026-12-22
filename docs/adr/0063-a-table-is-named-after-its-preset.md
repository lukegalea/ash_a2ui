# 0063. A table is named after the preset it shows

- Status: proposed
- Date: 2026-12-22
- Builds on: [0061](0061-presets-are-tabs-with-their-counts.md)

## Context

A table's accessible name (the admin `dataGrid`'s `label`, the basic heading) is the resource's name, or the table
component's `label`. Presets drawn as tabs (0061) change which records the table holds, but not its name: on an
"Archived" tab a screen reader still hears "Order", and a reader of the page's accessibility tree cannot tell the
archived list from the main one. Choosing a tab only writes the `/query` state; the components are not sent again, so a
literal label cannot follow it.

## Decision

1. **A preset may name the table**: `table_label "Archived orders"`, translated like a label and extracted as metadata.
   It is not blank.
2. **The name is query state.** The runner writes the selected preset's name to `<query>/tableLabel`, beside
   `emptyState` and `controlsHidden`, and `""` under a preset without one.
3. **The wire stays additive.** The `dataGrid`'s `label` stays the table's own literal name. A new optional prop,
   `presetLabel` (3.97), binds `<query>/tableLabel`; the renderer names the table by it when it resolves to words, and
   by `label` otherwise. Changing `label`'s type would have been a major (0001 section 8, 0004 point 1).
4. **A preset without a name keeps the table's own** (fallback). Because `label` is always on the wire, a host may name
   one tab only. The basic catalog's heading is one `Text` with no fallback between a binding and a literal, so it binds
   only when every state has a name: every preset declares `table_label` and the query has a `default_preset`.
   Otherwise it keeps its literal heading. The same holds for an admin table drawn with basic components (a timeline,
   an `editable` table, bulk actions off the grid).
5. **One table, drawn as a grid.** A query whose presets declare `table_label` is the query of one table: two tables
   would share one name. It is not the query of a calendar, matrix, board or sectioned table, whose names (the
   `calendarView`, the `matrixGrid`, lanes and sections) the preset would not reach. The verifier says so.

## Consequences

- A renderer that does not know `presetLabel` names the table by `label`, as before.
- A strict rule (every preset or none) was considered and dropped: with the static name always sent, a fallback costs
  nothing on the wire, and only the basic heading needs every state named.
- The manifest's table label and the "No ... records yet." text keep the static name.
- The name follows the server's answer, as `emptyState` does: it lags the clicked tab until the read returns.
- Two tables that share a named query are refused, even when only one of them shows at a time.
