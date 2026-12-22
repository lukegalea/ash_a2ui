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
2. **The name is query state.** The runner writes the selected preset's name to `<query>/tableLabel`, beside
   `emptyState` and `controlsHidden`, and the `dataGrid`'s `label` and the basic heading bind to it. A section is
   headed by its value and keeps it.
3. **Every state names the table.** Every preset of a query declares `table_label` or none does, and a query whose
   presets declare it needs a `default_preset`, so there is no state ("All") without a name. The verifier says so.
4. **Nothing changes for a query without it**: no `tableLabel`, and the label stays a literal.

## Consequences

- The admin catalog's `dataGrid` `label` is a `DynamicString` (3.97). The renderer already resolved it as one.
- A strict all-or-none rule is a choice. A fallback (a preset without a name keeps the table's own label) would allow
  naming one tab only, at the cost of a runner that knows the table's static label. It can be relaxed later without
  breaking a host that declares every preset.
- The manifest and the "No ... records yet." text keep the static name.
