# Timelines and Matrices

Two more ways to show a `:table`, beside a list, a board and a calendar:

- `display :timeline` reads the records in time order and leads each row
  with its moment;
- `display :matrix` lays the records out as a grid: one row per value of
  one attribute, one column per value of another, a third in each cell.

Both render a basic-catalog composition under every catalog, so a client
that advertises only the basic catalog renders them in full. A matrix with
marks or receipts in its cells is the exception: the admin catalog draws it
as a `matrixGrid` (see "Marks and receipts in the cells").

## Timelines

```elixir
query :history do
  page_size 50
end

component :table, :history do
  fields [:summary, :outcome, :seen_at]
  display :timeline
  date_field :seen_at
  query :history
end
```

- **Order.** With no declared `default_sort` and no requested sort, the
  table's query reads in `date_field` order, oldest first. A declared or
  requested sort still wins. A table without a `query` shows its records in
  the order the host passes them.
- **The moment.** Every row carries `_timeline_at` (the ISO 8601 value) and
  `_timeline_when` (the date, or the date and minute in
  `config :ash_a2ui, :calendar_time_zone`, as calendars write it). Both are
  `""` when the record has no value, so a missing moment never reads as a
  date. Each basic row starts with a `caption` Text bound to
  `_timeline_when`; with a `row_layout` it heads the card, above its title. On an admin surface that caption is bound to
  `_timeline_at` instead, and it and the row's date and datetime fields
  carry `format: "datetime"` in their `ash_a2ui` metadata: the stock
  renderer writes them as the page's other datetime fields are, in the
  reader's language and time zone (`Mar 2, 2026, 9:30 AM`,
  `2 mars 2026, 09:30`). A renderer that ignores it draws the ISO value.
- Everything a list does still works: queries, filters, presets, row
  actions, bulk actions, pagination, the empty state.
- Under the admin catalog a timeline stays the basic list rather than a
  `dataGrid`, whose columns would drop the leading moment.

Rules, checked at compile time and over composed surfaces: `:table` only;
a `date_field` that is a public `:date` or datetime attribute; no
`sections` block; `end_date_field`, `granularity` and `granularities`
stay calendar-only.

## Matrices

```elixir
query :results do
  page_size 200
  default_sort rank: :asc
end

component :table, :results do
  display :matrix
  row_field :case_name
  column_field :candidate
  cell_field :outcome
  query :results
end
```

The rows and columns vary with the data, so the server builds the grid and
serves it at the reserved root path `/_matrix_<table>`:

```json
{
  "columns": [{"text": "Case name"}, {"text": "v1"}, {"text": "v2"}],
  "rows": [
    {"cells": [
      {"text": "dosage check", "recorded": true},
      {"text": "Improved", "recorded": true},
      {"text": "Not recorded", "recorded": false}
    ]}
  ]
}
```

- **Rows** are the `row_field` values in the order the table reads them, so
  its sort applies. The first column heading is the `row_field` label and
  the first cell of each row is its value.
- **Columns** are the declared values of an enumerated `column_field`
  (`one_of` atoms, `Ash.Type.Enum`), in declaration order, kept even when
  no record has them. Any other `column_field` gives its values in read
  order.
- **Cells** hold the `cell_field` display text of the first record read at
  that row and column. A cell with no record, or whose record has no
  `cell_field` value, is `"recorded": false` with the text "Not recorded".
  A missing result is never shown as a value, nor as an empty string that
  reads like one. Renderers that style cells should key on `recorded`, not
  on the text.
- Rows always carry the three fields, whatever `fields` lists.
- The composition is a `Column` holding a header `Row` templated over
  `columns` and a `List` of `Row`s templated over `rows`, each templated
  over its `cells`. No record rows are templated.
- The grid is built from the page the table reads: filters, search and
  presets narrow it, and a page that splits a row's records shows that row
  partly. Give a matrix a page size that holds its grid.
- The initial data model and every records refresh after an action or a
  `"query"` action rewrite `/_matrix_<table>` beside the records. A
  records-only push (`encode_data_model(view, records, scope: :records)`)
  replaces `/records` alone, as it does for board totals.

Rules, checked at compile time and over composed surfaces: `:table` only;
`row_field`, `column_field` and `cell_field` all set, distinct, public
attributes of the table's resource, and among its `fields` when it declares
them; no `sections`, `row_layout`, `row_actions`, `bulk_actions` or
`editable`; and the options of a matrix only with `display :matrix`.

### Marks and receipts in the cells

```elixir
context :receipt do
  resource AshA2ui.Receipt.Address
  picker false
end

component :table, :results do
  label "Results"
  display :matrix
  row_field :case_name
  column_field :candidate
  cell_field :outcome
  cell_mark {:calc, :outcome_mark}
  cell_assurance {:calc, :outcome_assurance}
  cell_disagreement {:calc, :outcome_disagreement}
  cell_receipt {:calc, :outcome_receipt}
  query :results
end

component :receipt, :why do
  context :receipt
  source MyApp.Receipts
end
```

`cell_mark`, `cell_evidence`, `cell_assurance`, `cell_disagreement` and
`cell_receipt` are for each cell what `mark`, `evidence`, `assurance`,
`disagreement` and `receipt` are for a field (`AshA2ui.Mark`,
`AshA2ui.Evidence`, `AshA2ui.Gauge`, `AshA2ui.Receipt`). Each names a public
field of the cell's record. `cell_evidence` decides the mark itself, so it
does not compile beside `cell_mark`. A matrix that declares none of them
sends what it always sent.

A cell then has more than its text:

```json
{"text": "Improved", "recorded": true,
 "mark": {"mark": "admitted", "label": "Admitted"},
 "assurance": {"value": 3, "label": "Assurance: 3 of 5"},
 "receipt": [{"address": "result/1"}]}
```

### Cells that are a yes or a no

```elixir
component :table, :rules do
  display :matrix
  row_field :rule
  column_field :case_name
  cell_field :holds          # a boolean
  cell_sign :yes_no
  cell_mark {:calc, :holds_mark}
  query :rules
end
```

`cell_sign :yes_no` draws a tick for `true` and a cross for `false`. The sign
says what the value is. The mark round it says how that is known, so a "no"
that everyone agrees on is a cross in a solid outline, and a "yes" that nobody
has checked is a tick over hatching. Declare it with a `cell_mark`, with a
`cell_evidence` or alone.

- Neither sign is red or green: a "no" is an answer, and not a refusal. A theme can set a no apart with
  `--ash-admin-mark-no-ink` and `--ash-admin-mark-no-ground`. The outline goes on saying how it is known, and the
  marks under the table then have that of a no as well.
- "Yes" or "No" is what a screen reader says and what the tooltip has, and both
  are under the table beside their sign, apart from the marks. The basic
  catalog draws the word.
- A cell with no value to read has no sign. It is hatched and is named "Not
  known". The other words of the table below are written in their cell.
- The tick of accepted evidence (`cell_evidence`) is left out of these cells,
  since it would be read as a "yes". Its outline and its words stay.

### A cell that is not known

A matrix with any of these options has no cell that only looks empty, and none
that shows more than is known. These are `unknown`, whatever their record says:

| The cell | Says |
| --- | --- |
| No record was read for it: there is none, the reader may not see it, a filter left it out, or it is on another page | "Not known" |
| More than one record was read for it | "More than one record" |
| One record was read for it, and the query has more than it read | Its value, under an unknown mark |
| Its value is one that the reader may not see | "Hidden" |
| Its row or its column is one that the reader may not see, or was not read | "Not known" |
| Its value is empty, and its mark does not vouch for that | "Not known" |

An empty value whose mark is another than `unknown` says "No value". A value
with a mark that nobody knows is drawn `unknown` as well.

- The admin catalog draws one table, whose headers stay in sight. It has one
  tab stop: the arrow keys, Home and End move between the cells, and with
  receipts Enter opens that of the cell that has the focus. The marks
  are small, so each that is in the matrix is under it with its word.
  `--ash-admin-matrix-height` is how high it gets before it scrolls.
  On paper it does not scroll: its header is on every page, and the columns
  that do not fit the paper are cut off, so print a wide one in parts.
- The basic catalog has the words under each cell, and a button for the
  receipt.
- The marks are in the grid alone. `/records` has the values without them.
- A records-only push (`scope: :records`) leaves the grid, and so every mark in
  it, as it was. Push the whole data model to a marked matrix.
- An address is a question. The source answers it as the reader who asks, so
  one that a browser made up gets what that reader may read, or nothing.
- A field that declares a mark of its own compiles in a matrix only where the
  cells have the same one.

## Composed surfaces

An `AshA2ui.Dynamic` spec takes `"display": "timeline"` with `date_field`,
or `"display": "matrix"` with `row_field`, `column_field` and `cell_field`.
Its `"cell_mark": {"calc": "<cell_field>_mark"}`, `"cell_evidence"`,
`"cell_assurance"` and `"cell_disagreement"` can only be the cell's own, and
`"cell_sign": "yes_no"` needs a boolean.
The same rules apply, and a declared timeline or matrix exports to a spec
that resolves back.
