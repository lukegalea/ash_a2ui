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

A `:chart` draws a generic action's rows as a line or a stacked bar,
declared like a `:report` (admin catalog 3.13):

```elixir
component :chart, :curve do
  action :curve          # a generic action returning a list of row maps
  params [:date]         # defaults to all of the action's arguments
  type :line             # :line | :stacked_bar
  x :at                  # the x-axis row key
  y [:mg_dl]             # the series, in declared order
  band 70, 180           # optional: a constant range on the y axis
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
  a report run; rows are trimmed to `[x | y | band keys]` and written to
  the reserved `/chart/<name>/points`. Params render as inputs bound to
  `/chart/<name>/params/<param>`; Run dispatches the `"chart"` action and
  the response rewrites the points.
- `band` takes two numbers (a constant range) or two row keys (a range per
  x: a forecast band, percentiles) — never one of each, and `:line` only
  (all compile-verified). A band is a range, not advice: a simulated
  series is labelled as simulated through its `field` label.
- The element draws a `figure[role="img"]` with the title as its caption
  and accessible name, and the captioned, visually hidden data table as
  its SIBLING (`role="img"` makes descendants presentational, and the
  table is what assistive technology reads). Series colours come from the
  theme's tone tokens (primary, success, warning, pending, error, gray,
  accent, repeating), re-resolved when the theme changes.
- The engine is Observable Plot (ISC), imported only by the host's
  `ash_a2ui_chart.js` esbuild entry and loaded on first use, like Mermaid
  and pdf.js. The plot draws a time scale when every x parses as a date or
  time, else a category scale in first-appearance order.
- More types are additive (`:dots` for a distribution, `:calibration` for
  a reliability diagram); they are not separate components. Charts cannot
  carry table or form options, `AshA2ui.Dynamic` plans cannot declare one
  (the importer rejects it), and the basic catalog leaves them out.
