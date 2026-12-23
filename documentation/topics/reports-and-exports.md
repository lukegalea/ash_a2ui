# Reports and File Export

Two features for surfaces that are *not* projections of resource rows:
`:report` components render the computed rows of a generic Ash action
(group-bys, aggregates, cross-resource stats), and `export` blocks deliver
server-generated CSV files as a `callRendererFunction` of the ash_a2ui
catalog's `downloadFile`.

## `:report` components — aggregate/report queries

Tables render resource records; reports render **computed rows**. A
`:report` component declares a generic (`:action`-type) Ash action whose
return value is a list of row maps:

```elixir
# on the resource
action :usage_report, {:array, :map} do
  argument :from, :date
  argument :to, :date

  run fn input, context ->
    # any aggregation you like — actor available for scoping
    {:ok, [%{user: "ada", visits: 12, minutes: 340}, ...]}
  end
end

# on the surface
component :report, :usage do
  action :usage_report
  params [:from, :to]              # defaults to all of the action's arguments
  fields [:user, :visits, :minutes] # required: the column allowlist
end

field :from do
  label "From date"                # labels the param input (default: "From")
end
```

### Rendering

A report section is a Card (`report_<name>`, a root child) containing:

- a heading (the humanized component name),
- one TextField per param, bound to the reserved
  `/report/<name>/params/<param>` path and labelled by the `field` override
  of the same name (else the humanized param name),
- a **Run** button dispatching the `"report"` client action (context:
  `"component"` and the current `"params"` bound from
  `/report/<name>/params`),
- a List templated over `/report/<name>/rows`, each row a Row of
  caption-labeled cells — one per declared field, bound template-relative
  to the row map's keys (the caption is the `field` label, else the
  humanized key).

A `field` override may name a report param or row key even though neither
is a resource field. Only `label` applies to a report name: `hidden`,
`order` and `widget` are ignored for it. Overrides are shared by every
component of the surface, so a name used as a report param and as a table
column or form field on the same surface carries one label; do not reuse a
form field's name for an unrelated report param.

### The `"report"` action

The handler resolves the target report (the only one, or by the context's
`"component"`), filters the client params to the declared `params`
allowlist (blank inputs are unset), casts them against the action's
arguments, and runs the action **actor-scoped and authorized like any other
invocation**. Returned rows are serialized down to the declared `fields`
(atom or string keys accepted; values JSON-serialized like record fields)
and written wholesale to `/report/<name>/rows`. The outcome lands
in the typed `/ui/feedback` (its `result` holds `{"count": n}`) and is the
`agentFunctionResponse` value.

The trust model is unchanged: the client only ever references the declared
report by name — the action, the params it may set, and the columns it sees
are all DSL-declared. Compile-time checks
(`AshA2ui.Verifiers.VerifyReports`): the `action` must be a generic action
of the resource, `params` must name its arguments, `fields` is required
(report columns are row-map keys and cannot be inferred), and reports
cannot carry table/form options.

### A link to a report's answer

On a page served by `AshA2ui.LiveRenderer`,
`?report[<report>][<param>]=<value>` opens the report already answered:
once the surface is built, the params the report declares are filled in
from the URL and the `"report"` action above runs, exactly as a Run click
with those values would. Unknown report names and params, and blank values,
are dropped; a value that does not cast is the Run click's error. The call
is the server's own, so the trust model above holds: the URL names a
declared report and its declared params, nothing else. A URL runs the
action, so keep report actions free of writes.

## `export` — CSV file export

An `export` block on a `:table` or `:report` component renders an **Export
CSV** button; the server generates the file and delivers it through a
`downloadFile` client-function call:

```elixir
component :report, :usage do
  action :usage_report
  fields [:user, :visits, :minutes]

  export do
    filename "usage.csv"   # default "<component name>.csv"
    column_select true     # per-column checkboxes (default false)
  end
end
```

Under the admin catalog (`config :ash_a2ui, :catalog, :admin_v1`) a table
with an `export` block stays a `dataGrid` (or a `calendarView`). Its export
controls are the basic ones, byte-equal: the `export_controls` Row (with a
`_<table>` suffix on a multi-table surface) after the grid, holding the
column CheckBoxes and the Export CSV Button. A host that swaps `Button` or
`CheckBox` in its catalog draws them with its own elements.

### The frozen `downloadFile` wire contract

A successful `"export"` action emits one `callRendererFunction` message,
after the usual data-model follow-ups:

```json
{
  "version": "1.0",
  "callRendererFunction": {
    "surfaceId": "usage",
    "functionCallId": "fc_…",
    "callFunction": {
      "@call": "downloadFile",
      "catalogId": "<AshA2ui.Encoder.ash_catalog_id()>",
      "args": {
        "filename": "usage.csv",
        "mimeType": "text/csv",
        "dataUrl": "data:text/csv;base64,…"
      }
    }
  }
}
```

The shipped hook registers `downloadFile` in the ash_a2ui catalog (a
transient anchor click on `dataUrl`, falling back to an `url` arg for hosts
that upload the file and pass a signed URL instead) and answers with a
`rendererFunctionResponse`. The function is declared by the shipped
**ash_a2ui catalog** (`priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json`) as
`agentOnly`: load it alongside the basic catalog on renderers that validate
function calls. Encoding the file into the data model would abuse the
protocol; a file download is imperative, which is what a renderer function
call is for.

### What gets exported

- **Tables**: the export re-reads the table under its context scope and —
  when a query is configured — the carried query state's
  search/filters/preset, but always page 1 at the export row cap (`limit`,
  default 10 000): an export is *the filtered set*, not the on-screen page.
  Cells go through the standard row serialization, so the CSV matches what
  the table renders. On dynamic table sets each expanded section exports
  its own rows, with the section label suffixed into the filename.
- **Columns the table does not show**: a table export's `columns` may name
  any public attribute, calculation or aggregate of the table's resource,
  not only the table's `fields`. Such a column is loaded for the export
  read only, so the table's own query and the rows the surface sends are
  unchanged; the read keeps the search, filters, preset, sort, actor,
  tenant and authorization. Its header is the humanized name, or the
  `label` of a `field` override. A cell the actor's field policies forbid
  is exported empty.
- **Reports**: the export re-runs the generic action with the carried
  params and exports the serialized rows.
- **Column selection**: with `column_select true`, one checkbox per
  exportable column binds to the reserved `/export/<name>/columns/<column>`
  booleans (all checked initially); the export includes only the checked
  columns, in declared order. Unchecking everything is rejected. Without
  `column_select`, all declared `columns` (default: the component's fields)
  are exported.

CSV encoding is RFC-4180 (CRLF rows, quote-doubling; see `AshA2ui.Csv`),
with humanized field labels (or declared `field ... label`s) as the header
row.

## `:chart` components

A `:chart` draws a generic action's rows as a line, a stacked bar, dots or
a calibration, declared like a `:report` (admin catalog 3.13; dots and
calibration from 3.51):

```elixir
component :chart, :curve do
  action :curve          # a generic action returning a list of row maps
  params [:date]         # defaults to all of the action's arguments
  type :line             # :line | :stacked_bar | :dots | :calibration
  x :at                  # the x-axis row key
  y [:mg_dl]             # the series, in declared order
  band [70, 180]         # optional: a constant range on the y axis
end

component :chart, :forecast do
  action :cash_forecast
  type :line
  x :date
  y [:p50]
  band [:p10, :p90]      # or two row keys: a range per x (a forecast band)
end
```

- `action` runs actor-scoped under the surface's `authorize?`, exactly like
  a report run; rows are trimmed to the row keys the chart names and
  written to the reserved `/chart/<name>/points`. Params render as inputs bound to
  `/chart/<name>/params/<param>`; Run dispatches the `"chart"` action and
  the response rewrites the points.
- `band` takes two numbers (a constant range) or two row keys (a range per
  x: a forecast band, percentiles) — never one of each, and `:line` only
  (all compile-verified). A band is a range, not advice.
- The element draws the plot in a `figure[role="img"]` whose accessible
  name starts with the title. The title, the labels, the notes and the
  captioned, visually hidden data table are outside the figure
  (`role="img"` makes descendants presentational, and the table is what
  assistive technology reads). Without a drawing there is no figure. Series colours come from the
  theme's tone tokens (primary, success, warning, pending, error, gray,
  accent, repeating), re-resolved when the theme changes.
- The engine is Observable Plot (ISC), imported only by the host's
  `ash_a2ui_chart.js` esbuild entry and loaded on first use, like Mermaid
  and pdf.js. The plot draws a time scale when every x parses as a date or
  time, else a category scale in first-appearance order; `:dots` takes a
  scale of numbers when every x is a number.
- A value that is missing or not a number is left out of the plot and stays
  in the data table. One the actor's field policies forbid never reaches
  the wire: the table says "Hidden".
- More types are additive; they are not separate components. Charts cannot
  carry table or form options, and the basic catalog leaves them out. An
  `AshA2ui.Dynamic` spec draws one over an action the host offers as a
  source (see Agent-Composed Surfaces).

### Dots

`type :dots` draws one dot for each row and series. Many rows may share an x,
so it shows a distribution, or the samples of a simulation where a line would
hide their spread.

### Calibration

`type :calibration` compares what was predicted with what was observed. A row
is a bucket of predictions:

```elixir
component :chart, :calibration do
  action :calibration
  type :calibration
  x :predicted
  y [:observed]                  # exactly one
  rules [:lambda_low, :lambda]   # optional: thresholds on the x axis
  synthetic false                # required: the rows are real (see below)
end

# one row
%{predicted: 0.85, observed: 0.81, count: 40, lambda_low: 0.55, lambda: 0.72,
  band_source: "401 labelled replies", band_age: "12 days"}
```

- `x` and `y` are from 0 to 1. The diagonal is where they are equal, and a
  dot's area follows its bucket's `count`.
- `count` is needed. A bucket whose `count` is 0 is never a dot, whatever
  its `observed` says: the chart writes "No data" at its place and names it
  below. A bucket whose values cannot be read is counted below. With no
  bucket to draw there is no plot, so the diagonal never stands alone.
- Each of `rules` is a line. Below the chart are the thresholds, with the
  rows' `band_source` (where they come from) and `band_age` (how old they
  are), or "not recorded".
- A `field` label names `count`, the rules, `band_source` and `band_age`.

### Events

`events :x_events`, on `:line` and `:dots`, names the row key that holds what
happened along the x axis: a list of `%{at: ..., label: ..., tone: ...}`.
`at` is a value of the x axis and `tone` one of `AshA2ui.RowLayout.tones/0`.
Each event is an upright line with its label, and a line of text below the
chart. An event with no place on the axis is text only. The same event in
several rows is drawn once, so an action may put the list on one row or on
all of them.

### Simulated and synthetic rows

```elixir
simulated true   # the rows come from a simulation
synthetic true   # the rows were made up, for a test or a demonstration
synthetic false  # the rows are real; a `:calibration` has to say which
```

`simulated` puts the label "Simulated" beside the title and names each series
"Balance (simulated)". `synthetic` puts a banner above the plot, "Synthetic
set", and adds it to the title. Both are drawn in every state of the chart,
before a run and after a failed one too, and both are translated. No option
hides them. Decide it in the declaration: a chart of real rows and a chart of
simulated ones are two components. ADR 0023.

A `:calibration` without `synthetic true` or `synthetic false` does not
compile. It shows how often something was right, and an unlabelled made-up set
would be read as a real result. `false` draws nothing: it is your claim, in the
source, that the rows are real.
