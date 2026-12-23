# Coverage and roadmap

## Coverage

Each capability below has a named test in this repository.

| Capability | Test |
|---|---|
| Table render (`List` + `Row`/`Column` composition) | `test/encoder_test.exs` |
| Form create/update | `test/encoder_test.exs`, `test/action_handler_test.exs` |
| Row actions (`invoke` allowlist) | `test/action_handler_test.exs` |
| Validation-error round trip (`/errors/<field>`) | `test/action_handler_test.exs` |
| Actor-aware authorization | `test/action_handler_test.exs` |
| Field inference from public attributes | `test/transformer_test.exs` |
| Compile-time verifiers (bad fields/actions) | `test/verifier_test.exs` |
| Schema validation of every payload (vendored 1.0 schemas) | `test/schema_helper_test.exs`, `test/v1_0_conformance_test.exs` + every encoder/e2e test |
| LiveView transport (mount, action round trip) | `test/live_renderer_test.exs` |
| PubSub live data refresh | `test/live_renderer_test.exs` |
| End-to-end: resource → surface → action → updated data model | `test/ash_a2ui_test.exs` |
| Form field groups (`group` N-column sections) | `test/wave6_encoder_test.exs` |
| Card-style table rows (`row_layout` + `_badge_<field>`) | `test/wave6_encoder_test.exs`, `test/wave6_action_handler_test.exs` |
| Agent-composed surfaces (spec → validate → serve, tamper cases, DSL parity) | `test/dynamic_test.exs` |

## Roadmap

v0 deliberately supports exactly what a real CRUD admin page needs: table +
form components, row actions, field inference, type→widget mapping,
compile-time verifiers, actor-aware authorization, and PubSub live refresh via
the LiveView transport.

Shipped beyond the v0 core:

- ✅ **Named server-enforced `query` allowlists** — declarative
  search/sort/filter/pagination per table, referenced by name and validated
  server-side (see
  [Queries and Pagination](queries-and-pagination.md)).
- ✅ **`usage_rules` support** — the package ships `usage-rules.md` plus sub-rules,
  syncable into a consumer's
  AGENTS.md via [`mix usage_rules.sync`](https://hexdocs.pm/usage_rules) (see
  [Agent usage rules](dsl-tour.md#agent-usage-rules)).
- ✅ **Relationship rendering** — `belongs_to` form selects inferred from
  `source_attribute` (option-label fallback chain
  `[:name, :title, :label, :username, :email]`, actor/tenant-scoped option
  reads, the `/options/<field>` convention) and `source` table columns read
  through loaded relationships (see
  [Relationship Rendering](relationships.md) and the
  [Relationships](dsl-tour.md#relationships) example above).
- ✅ **Calculation & aggregate columns** — table fields may name public
  calculations and aggregates; they load and serialize like attributes, and
  aggregates/expression calculations are sortable in `query` allowlists (see
  the [multi-section example](dsl-tour.md#multiple-table-sections-with-scoped-refreshes)
  above).
- ✅ **Multiple named table components + `refreshes` metadata** — several
  independent table sections per surface with a scoped data model
  (`/records/<component_name>`, `/query/<component_name>`), and `action`
  entities that limit which sections a successful action refreshes (see
  [Multi-Section Surfaces](multi-section-surfaces.md)).
- ✅ **Row-action prompts (`prompt_fields`)** — row actions that collect
  arguments through a basic-catalog `Modal` before invoking
  (`action :decline do prompt_fields [:notes] end`): the trigger pre-fills
  `/prompt/values/<action>` via the `prompt` action, and the Modal's Confirm
  sends `invoke` with a `"values"` map filtered + cast against the Ash
  action's arguments/accepts (see
  [Actions and Authorization](actions-and-authorization.md)).
- ✅ **Relationship-path search** — `search_fields` entries may be paths to
  string attributes through public relationships
  (`search_fields [:code, [:referrer, :email]]`), matched with the same
  case-insensitive contains (see
  [Queries and Pagination](queries-and-pagination.md)).
- ✅ **Calculation filters + named filter presets** — `filters` may name
  expression-backed public calculations, and `preset` entities declare
  server-side composite predicates the client selects **by name**
  (`preset :pending do filter status: :pending, deleted_at: nil end`, with a
  `read_action` escape hatch and `default_preset`; a `ChoicePicker` is
  emitted and `/query` gains `"preset"`) (see
  [Queries and Pagination](queries-and-pagination.md)).
- ✅ **Conditional row-action visibility (`visible_when`)** — per-row
  show/hide from record state
  (`action :approve do visible_when status: :pending end`): server-computed
  `"_actions"`/`"_visible_<action>"` row data + a templated slot render it,
  and the handler re-evaluates the conditions on every invoke (see
  [Actions and Authorization](actions-and-authorization.md)).
- ✅ **Multi-key calculation sorting** — `default_sort` (and client sorts)
  compose expression calculations with attributes
  (`default_sort status_priority: :asc, code: :asc`) with no extra
  machinery.
- ✅ **Searchable relationship selects (`option_search`)** — for option sets
  beyond `option_limit`: `field :author_id do option_search [:name, :email]
  end` swaps the static ChoicePicker for a search input + result list
  refreshed live through `/options/<field>` (the `"option_search"` /
  `"option_select"` client actions; server-validated selection with
  actor/tenant-scoped destination reads) (see
  [Relationship Rendering](relationships.md)).
- ✅ **Layout: form groups + card-style table rows** — `group` entities
  render labeled N-column form sections (Card + heading + rows of
  equal-weight Columns) with a documented ordering contract, and the
  singleton `row_layout` entity renders records as cards (title + badge
  header with the row's actions, caption-labeled metadata grid, the
  computed `_badge_<field>` display-text row key); both compile-verified
  and byte-identical to the flat output when undeclared (see
  [Layout](layout.md)).
- ✅ **Wizard steps** — `step` entities split a form into pages over the
  one form and the one Ash action: Back/Next with server-side validation of
  the reached steps (nothing persisted until the final submit), an optional
  read-only review step, and `/ui/wizard` state composed from basic
  components. The step vocabulary is borrowed from
  PyroManiac (see [Wizard Steps](wizard-steps.md)).
- ✅ **Nested relationship forms (`nested_form`)** — forms edit related
  records through `manage_relationship` action arguments, with the
  interaction mode **inferred** from the change's options via
  `Ash.Changeset.ManagedRelationshipHelpers`
  (`type: :append_and_remove` → pick-and-attach with remove buttons,
  `type: :direct_control` → inline sub-form rows):
  `nested_form :notes do fields [:body, :rating] end`. Rows live at
  `/form/<argument>` as an array of maps mutated through server-mediated
  `"nested_add"`/`"nested_remove"` actions; nested validation errors map to
  `/errors/<argument>/<index>/<field>` (see
  [Relationship Rendering](relationships.md)).
- ✅ **Surface contexts + master/detail (`context` entities, `:detail`
  components)** — named, server-validated record selections that scope the
  rest of the surface: searchable pickers over any resource, **dependent
  option sources** (`depends_on` + `depends_on_path`, with cascade clearing
  and `auto_select_single`), context-scoped tables (`context_filter`,
  `require_context`), row-driven selection (`select_context`) feeding
  `:detail` components at `/detail/<context>`; driven by the
  `"context_search"`/`"context_select"`/`"context_clear"` client actions
  with every selection validated through an authorized read (see
  [Contexts and Details](contexts-and-details.md)).
- ✅ **Client-driven range filters (`range_filters`)** — inclusive from/to
  bounds on public attributes (`range_filters [:inserted_at]`), cast
  server-side with a date→day-bounds convenience on datetime fields, bound
  at `/query/ranges/<field>/from|to` (see
  [Queries and Pagination](queries-and-pagination.md)).
- ✅ **Agent-composed surfaces (`AshA2ui.Dynamic`)** — an LLM designs ad-hoc
  surfaces as a JSON spec (a declarative mirror of the DSL vocabulary, never
  raw A2UI) validated at runtime by the *same* verifier modules the DSL
  compiles with, against a host-configured resource allowlist; ships a JSON
  Schema for LLM tool parameters, resource descriptions for prompts, and
  structured self-correction errors (see
  [Agent-Composed Surfaces](agent-composed-surfaces.md)).

- ✅ **A2UI 1.0 wire contract** — a single inline `createSurface`, every
  server-handled control sent as an `ashAction` function call answered by an
  `agentFunctionResponse`, one `/ui/feedback` outcome map,
  `callRendererFunction` for the CSV export, the ash_a2ui and admin catalogs
  as 1.0 catalog definitions, and a vendored executable conformance suite
  pinned to an upstream commit (see
  [The A2UI 1.0 wire contract](a2ui-1-0.md)).

Documented as roadmap (not built):

- **Renderer release for the pinned spec** — the Hex release waits for the
  `@a2ui/lit` / `@a2ui/web_core` npm release that implements the specification
  text AshA2ui targets (the `@`-prefixed envelope keys, required
  `TextField.value`, agent-function routing). Published 0.15.0 predates them.
- **Upstream `@child` / `@action` / `@functionCall` keys** — upstream pull
  request a2ui-project/a2ui#4171 was open at the pinned commit and is not
  adopted. If it merges, the schemas are re-vendored and the encoder follows.
- **Richer client-driven `query` filters** — custom filter shapes beyond
  the shipped equality filters, range filters, and named presets, and
  multiple queries per table.
- **Nested-form extensions** — `many_to_many` join-resource fields (editing
  join-row attributes like a membership's role), recursive nesting, and
  in-picker pagination; the shipped v1 covers pick-and-attach and inline
  create/update/destroy.
- **Sorting on relationship-sourced columns** — `source` table columns are
  render-only; `query` sorting covers attributes, aggregates, and expression
  calculations, but not `source` paths.
- **`overrides:` option on `build_surface/2`** — per-request title/label/
  empty-state tweaks: the middle rung between the DSL and forking the encoder.
- **Context struct** (`actor`, `tenant`, `locale`, `audience`, `device`) with
  audience-conditional surfaces chosen in plain Elixir — simple gates in
  metadata, complex branching in ordinary functions, never a hidden rules
  engine.
- **A2A transport binding** — the a2ui.org A2A extension (A2UI messages as
  `DataPart`s with the `application/a2ui+json` MIME type); the binding is
  designed in [External Transports](external-transports.md)
  and waits on an Elixir A2A server to embed in plus a concrete
  agent-to-agent consumer.
- **Raw WebSocket transport.**
- **A server-side extension point for third-party component catalogs.** The encoder
  emits the `ash_a2ui` and `admin` catalogs. A host can ship its own Lit catalog and
  register it in the browser today; see
  [ADR 0001](../../docs/adr/0001-custom-component-catalogs.md).
