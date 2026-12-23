# Gap map — UI foundations (ADR 0070 rule 1, checked against running code 2026-12-06)

Every `expressible` row carries its check: an executed test run on this branch (`feat/work-surfaces` at `13b247b`,
via `devenv shell -- bash -c 'cd ../ash_a2ui && mix test …'`), or the file:line anchor in this checkout when the
capability has no test to run yet (those say what will execute the row, and when). The table-contract rows get
their second check on a running host at plan step 26 (`path:` build), before commit 3 touches the grid.
Executed 2026-12-06, green: `test/ash_a2ui/report_param_placeholders_test.exs` + `test/ash_a2ui/experience/admin_catalog_encoder_test.exs` + `test/context_record_test.exs` (**21 passed**; report params on the Run path, the report component emitted into the admin catalog, context records), `test/live_renderer_test.exs` (**70 passed**; `?ctx[...]` deep links driven in a real LiveView, lines 703-895).

## Capability 1 — `layout` (work surfaces) and the `splitView` element

| # | Part of the screen / capability called | Verdict | Check |
|---|---|---|---|
| 1 | Placing existing components side by side on a surface | **missing** | the surface's entities are exactly `context, query, diagram, page_header, section_nav, document_pane, save_bar, component, field, action` (`lib/ash_a2ui.ex:3422-3434`); no `layout` entity exists |
| 2 | Columns declared with `weight` / `min` / `expanded` / `collapse` | **missing** | no entity, no struct; nothing carries a column shape |
| 3 | One/two/three columns by container width | **missing** | the only side-by-side precedent is `documentPane`'s two-region container query (`priv/js/ash_admin_document.js`, `container-type: inline-size`); no three-region grid element, no tab strip |
| 4 | Tab strip with roving focus at narrow width | **missing** (pattern present) | roving-tabindex logic exists inline in `NbTab` (`priv/js/nb_components.js:812-980`) but is not a shared helper; the plan writes the new element's logic after it and does not extract it |
| 5 | Selection bound to the address (`?ctx[<context>]=<id>`) | **expressible** | executed: `test/live_renderer_test.exs:703-895` drives `?ctx[person]=…` deep links through a real LiveView (70 passed); context values live at `/context/<name>`, and the encoder binds activation through `@path` as `documentPane` binds `shown`/`selected` (`lib/ash_a2ui/encoder.ex:1055-1100`) |
| 6 | Manifest anchors naming a column (`l.tab.<column>`) | **missing** | `AshA2ui.Manifest.for_surface` walks only `view.tables` (`lib/ash_a2ui/manifest.ex:570-573`); no anchor type for panes or columns |
| 7 | Compile-time verifier rules (at most one layout; two-three columns; exactly one expanded; components exist; no component in two columns; contexts declared; expanded not collapsing; layout xor document_pane) | **missing** | no layout verifier exists; `verify_document_panes.ex` is the shape to follow (`use Spark.Dsl.Verifier`, entity checks with `DslError`) |
| 8 | Dynamic plans importing a `layout` | **missing** (must reject) | `AshA2ui.Dynamic.Importer` rejects unsupported features with `%Rejection{}`; `layout` joins that list |

Host-swap rows: none. Every row is package-side or package-boundary (the host declares the entity; the catalog
element renders it).

## Capability 2 — `:chart` component

| # | Part of the screen / capability called | Verdict | Check |
|---|---|---|---|
| 1 | Run a generic action actor-scoped, write rows to a path | **expressible** | the `"report"` client action does exactly this: `AshA2ui.ActionHandler` handles `:report` components (`lib/ash_a2ui/action_handler.ex:4022`); the chart action rides the same path shape; executed by `test/ash_a2ui/report_param_placeholders_test.exs` and `test/ash_a2ui/experience/admin_catalog_encoder_test.exs` |
| 2 | Render rows as a line / stacked bar | **missing** | the admin component list is `actionBar alertBanner calendarView confirmDialog dataGrid documentPane …` (`lib/ash_a2ui/encoder.ex:279`); no chart component exists anywhere in `priv/js` or the catalog JSON |
| 3 | Params as inputs + a Run button | **expressible** | report params bind to `/report/<name>/params/<param>` and the Run button uses the `deps.renderActionButton` seam (`priv/js/ash_admin_catalog.js:1537`); the chart reuses both; executed by `test/ash_a2ui/report_param_placeholders_test.exs` |
| 4 | `band` as two numbers or two row keys | **missing** | no band concept exists on any component; AST-175/PROD-15 have no home |
| 5 | Data table in the DOM for assistive technology | **missing** (new in commit 2) | the report does NOT render a table: `test/report_test.exs:126-156` asserts a List of row items (`report_lengths_list` → `report_lengths_row` → content children). The chart's visually hidden `<table>` (captioned, one column per series) is new element work in commit 2 |
| 6 | Series colours from catalog tokens, re-resolved on theme change | **expressible** (pattern; executed in commit 2's JS test) | `priv/js/ash_canvas_graph.js:104-128` resolves custom properties and observes `<html>`'s theme attribute — source-verified; no existing JS test drives the theme switch, so commit 2's `test/js/ash_admin_chart.test.mjs` executes this row for the chart element |
| 7 | Engine loaded on first use | **unverified until commit 2's JS test** | the pattern is `priv/js/ash_a2ui_mermaid.js` (esbuild entry publishing `window.AshA2uiMermaid` on import); no existing test executes the lazy load — `test/js/ash_a2ui_diagram_layout.test.mjs` imports only geometry (`ash_a2ui_diagram_layout.js`), not the engine. Commit 2's `test/js/ash_admin_chart.test.mjs` executes the chart's loader |
| 8 | Dynamic plans importing a chart | **missing** (must reject) | same as 1.8: `:chart` joins the Importer's rejection list |

Host-swap rows: none (the engine choice — Observable Plot, ISC — is a package dependency).

## Capability 3 — the table interaction contract (commit 3)

| # | Contract row | Verdict | Check |
|---|---|---|---|
| 1 | Roving focus ring on rows, Enter runs primary action | **checked at step 26** | against the running dataGrid on a `path:` build, before commit 3 |
| 2 | Checkbox toggles selection only; row click runs primary | **checked at step 26** | same |
| 3 | Two quiet row buttons + "More actions" menu, `a` opens it | **missing** (first check) | `row_actions` render as individual row buttons (no overflow menu exists; the browser-tier helper finds actions by accessible name with no menu step — `ash_browser_tests/lib/ash_browser_tests/row_actions.ex`) |
| 4 | At most one filled button per row | **checked at step 26** | running host |
| 5 | Focus to next row after a row leaves | **checked at step 26** | running host |
| 6 | Sticky header and toolbar | **checked at step 26** | running host |
| 7 | Row density tokens (24/32/40/48) | **checked at step 26** | running host |
| 8 | Skeleton, empty state with reason, error in `/ui/feedback` | **unverified until step 25/26** | the bootstrap skeleton, `emptyState` and `/ui/feedback` exist in the catalog today (`test/ash_a2ui/experience/admin_catalog_contract_test.exs` names them); their pin run happens in step 25's `mix test` — no build, no new code |
| 9 | Hidden action not drawn; a row with none says why (ActorContext only) | half **expressible** | `visible_when` and `Ash.can?` gate action rendering (`lib/ash_a2ui.ex:2363`); the reason line is **missing** |
| 10 | Bulk re-authorizes per row; no forbidden column as sort key | half **expressible** | bulk re-authorization exists (`lib/ash_a2ui/action_handler.ex:1229`); the sort allowlist check is **checked at step 26** |

## Placement ladder (rule 2)

- Tier 1 / `ash_*` package: rows 1.1-1.8, 2.2, 2.4, 2.8, 3.3, 3.9 → `ash_a2ui` (this branch). No product noun in
  any of it: `layout`, `splitView`, `chart`, `band` are general.
- Host-only: the steward surface declaration, the pulse chart, the pin (plan Part C) — domain decisions.
- Not wrapped: Observable Plot is imported, never wrapped; the split element uses Lit through the catalog's
  existing dependency injection (`A2uiLitElement`, `A2uiController`), the same shape `defineDocumentElements`
  takes (`priv/js/ash_admin_document.js:278-292`).
