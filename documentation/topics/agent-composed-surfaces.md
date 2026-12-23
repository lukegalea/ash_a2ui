# Agent-Composed Surfaces

`AshA2ui.Dynamic` lets a host build A2UI surfaces from a runtime,
JSON-serializable **surface spec** — typically emitted by an LLM as
structured tool output — with the same safety guarantees as the compile-time
`a2ui` DSL. It is the "agent designs the screen, AshA2ui keeps the data and
action contracts safe" feature.

## What a spec is (and is not)

A spec is a declarative mirror of the DSL vocabulary. It references
resources, attributes, and actions **by name**; the server resolves,
validates, and encodes everything. A spec is *never* raw A2UI JSON — the
composer chooses among the same knobs a DSL author has, nothing more.

```json
{
  "resource": "Feedback",
  "title": "Recent feedback",
  "components": [
    {
      "kind": "table",
      "fields": ["subject", "category", "done", "inserted_at"],
      "row_actions": ["toggle_done"],
      "query": "default"
    }
  ],
  "queries": [
    {
      "name": "default",
      "search_fields": ["subject"],
      "sortable": ["inserted_at"],
      "filters": ["category", "done"],
      "default_sort": [{"field": "inserted_at", "direction": "desc"}]
    }
  ],
  "fields": [
    {"name": "inserted_at", "label": "Received", "format": "date"}
  ]
}
```

The full vocabulary — components (`table` / `form` / `detail`, and those
that read a source), a `layout`, a `document_pane`, a `page_header`, field overrides, queries with presets and range filters, `row_layout` cards (with
`badge_text` and `badge_tones`), form `groups` and `nested_forms`,
sectioned tables (`sections`), `action` metadata (`label`, `refreshes`,
`prompt_fields`, `visible_when`, `via`), `contexts` with the tables'
`select_context` / `context_filter` / `require_context`, related tables,
reference links, calendar tables, timelines, matrices and boards —
mirrors the DSL entity for entity. Inline editing, file export, wizard steps, bulk actions, diagrams, a
section navigation and a save bar are declared in the DSL only.

Every key is drawn or refused. A key that is misspelt, at any depth, or
that another kind of component draws, is an `AshA2ui.Dynamic.Error` with
its path. All of one entity's unknown keys come back together.

A master/detail surface, as a spec: a pickerless context selected from the
people table, and a related table over `Note` scoped by it, with a link
column:

```json
{
  "resource": "Person",
  "contexts": [{"name": "person", "resource": "Person", "picker": false}],
  "components": [
    {"kind": "table", "fields": ["name"], "select_context": "person"},
    {"kind": "table", "name": "their_notes", "resource": "Note",
     "fields": ["title", "status", "subject_id"],
     "context_filter": {"person_id": "person"}, "require_context": ["person"]}
  ],
  "fields": [
    {"name": "subject_id", "label": "Subject",
     "link": {"surface": "person", "path": ["subject_id"]}}
  ]
}
```

A calendar, as a spec. `display: "calendar"` needs a `date_field` and a
`query`. `end_date_field` and `granularity` (`"day"`, `"week"` or
`"month"`) are optional:

```json
{
  "resource": "Event",
  "queries": [{"name": "schedule", "page_size": 50}],
  "components": [
    {"kind": "table", "name": "schedule", "fields": ["title", "starts_on"],
     "display": "calendar", "date_field": "starts_on", "end_date_field": "ends_on",
     "granularity": "week", "query": "schedule"}
  ]
}
```

The calendar rules are the DSL's (`AshA2ui.Calendar.validate/2`, run by
`VerifyCalendar`):
- the date fields must be public date or datetime attributes, and they must
  differ;
- the granularity must be from the closed set;
- a query is required;
- a calendar takes no `sections` and no bulk actions.

The parser resolves a date field by existing-atom lookup only, so an
unknown name is rejected without creating an atom. Rejections list the
resource's date and datetime attributes. See the Calendars topic.

A board, as a spec. `display: "board"` needs a `row_layout` and
`sections` without a `source`. The lanes are the values of `scope_by`,
optionally split into rows by `swimlanes_by`:

```json
{
  "resource": "Job",
  "queries": [{"name": "lane_q", "page_size": 5}],
  "components": [
    {"kind": "table", "name": "board", "fields": ["title", "stage", "severity"],
     "display": "board", "query": "lane_q", "row_actions": ["claim"],
     "row_layout": {"title": "title", "badge": "severity"},
     "sections": {"scope_by": "stage", "values": ["new", "claimed"],
                  "labels": {"new": "To do"},
                  "swimlanes_by": "severity", "swimlane_values": ["high", "low"],
                  "swimlane_tones": {"high": "danger", "low": "success"}}}
  ],
  "actions": [{"name": "claim", "visible_when": {"stage": "new"}, "refreshes": ["board"]}]
}
```

The board rules are the DSL's `VerifySections` / `VerifyLayouts` rules
(see the Multi-Section Surfaces topic):
- `scope_by` and `swimlanes_by` must be enumerated attributes or
  calculations (an `Ash.Type.Enum` or `one_of`), and they must differ.
- `values` and `swimlane_values` must come from the enumeration and must
  not be empty.
- `labels` and `tones` must be keyed by enumerated values.
- No two lanes, swimlanes or cells may share a runtime name or extend one
  another at an underscore.
- A board needs a `row_layout`.

Composed specs have stricter rules:
- **No `source`.** Resource-sourced lanes are declared in the DSL only.
- **Lookups, never atom creation.** `scope_by`, `swimlanes_by` and the
  keys of `labels`, `swimlane_labels` and `swimlane_tones` are looked up
  as existing atoms.
- **Plain-text labels.** Labels are 1 to 60 characters of letters,
  digits, spaces and light punctuation, with no markup characters.
- **Closed tone set.** Tones are `neutral`, `info`, `success`, `warning`,
  `danger` or `accent`.
- **At most 12 cells.** A composed board may expand to at most 12 cells
  (lanes × swimlanes, or lanes alone),
  `AshA2ui.Dynamic.max_composed_cells/0`. The count comes from the same
  `AshA2ui.Board.cell_count/2` as the declared `limit`, because every cell
  is a page read and a count on every render and refresh.

Row actions must be actions of the resource, and `refreshes` must name
components in the same spec. Bulk actions remain outside the vocabulary.

Board totals count only the listed swimlanes. A record whose swimlane
attribute is `nil` belongs to no row, so it is in no total. To show those
records, swimlane by a calculation that maps `nil` to a value of its own
(for example `if is_nil(region), do: :none, else: region` with a
`one_of` constraint that includes `:none`).

A layout, as a spec. Its columns hold components by name (a component
without a name is called by its kind), under the rules of the Layout topic:
at most two rows, two or three columns in each, and one column `expanded`:

```json
{
  "resource": "Ticket",
  "contexts": [{"name": "ticket", "resource": "Ticket", "picker": false}],
  "components": [
    {"kind": "table", "name": "queue", "fields": ["subject"], "select_context": "ticket"},
    {"kind": "detail", "name": "record", "context": "ticket", "fields": ["subject", "status"]}
  ],
  "layout": {
    "name": "review",
    "columns": [
      {"name": "queue", "label": "Tickets", "components": ["queue"], "min": 280},
      {"name": "record", "components": ["record"], "weight": 2, "expanded": true}
    ]
  }
}
```

A `document_pane` (`name`, `context`, `source`, `regions`, `shown_when`,
`label`, `description`) shows the document a field of the selected record
holds; `shown_when` names a true/false field of that record that opens it by
default. The
address parameter that opens it is the host's, so it is no key of a spec.

A `page_header` is the heading of a page over one record, drawn as the DSL's:

```json
{
  "resource": "Account",
  "contexts": [{"name": "account", "resource": "Account", "picker": false}],
  "components": [{"kind": "detail", "context": "account", "fields": ["state", "opened_on"]}],
  "page_header": {
    "context": "account",
    "title": "name",
    "eyebrow": "Account",
    "tags": [{"field": "state", "tone": "state_tone"}],
    "actions": [{"name": "greet", "run": "greet"}]
  }
}
```

Its breadcrumb and its buttons that are links are the host's, since they go to
pages of the host. The host gives the breadcrumb when it resolves the spec, as
`crumbs:` (a list of what the DSL's `crumb` takes: `label`, `href`, `page`,
`live`); a link to the host's own page of the record can be its last step. The
crumbs are not part of the spec, so a promoted surface declares its own. Its buttons run actions, so a spec has them only where the
host names the surface that has the word on them (`actions_from:`, below);
without it a `page_header` with `actions` is refused.

A related table's `resource` is an allowlisted name like a context's; its
fields, query, `context_filter` keys, `source` paths and links resolve
against that resource, and the related-table rules (read-only, no
`row_actions` or `sections`) are the DSL verifiers'. A field's `link` is a
to-one relationship name or `{"surface", "path"}`; `links` names a to-many
relationship; `link_label` a destination attribute.
`AshA2ui.Dynamic.spec_schema/1` returns a JSON Schema of the whole spec,
ready to hand to an LLM as a tool parameter schema.

## The host's word on an action

That an action asks first, is drawn in red, says what it will do, scopes the
options of its prompt or runs code of the host is the host's statement. A spec
has no key for `confirm`, `tone`, `effects` or `prompt_options`. The host says
them where it does for its own pages, and names that surface:

```elixir
AshA2ui.Dynamic.resolve(spec, allowlist: allowlist, actions_from: MyApp.AccountUI)
```

The actions the spec offers are then drawn as that surface draws them: the same
label, tone, question and prompt. A list names several surfaces. The first one
of the action's resource with an `action` entity for it has the word.

The spec cannot take the word away. Refused, each with its path:

- a `label`, an `icon`, a `prompt_title`, `prompt_fields`, a `visible_when` or a
  `via` that is not the host's, a second entry for the action, and another label
  or a tooltip on its button in a page header;
- other words for what its prompt asks;
- an action that no named surface offers. The host has said nothing of it, and a
  plain button would look as if the host had called it harmless;
- an action in a place that cannot carry what the host says of it. A button in a
  page header does not ask for a confirmation, so an action with `confirm`
  belongs in `row_actions`. It does ask for the host's `prompt_fields` (admin
  catalog 3.91), but only on a context of the spec's own resource.

A spec may say `refreshes`, which names its own tables. It still writes its
headings, and chooses which of the offered actions are there. So what must not
happen belongs in the policies and validations of the action. See
`AshA2ui.Dynamic.HostActions` and
[ADR 0054](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0054-the-host-has-the-word-on-an-action-of-a-composed-surface.md).

## Components that read a source

A `chart`, `report`, `tree`, `graph`, `diff`, `log_tail`, `tape` or `receipt`
reads something of the host. A spec names it, and the name means what the
host says it means:

```elixir
sources = %{
  "components" => MyApp.Parts.TreeSource,
  "lineage" => MyApp.Jobs.GraphSource,
  "cash" => {MyApp.Account, :balance_by_week, fields: [:week, :balance]},
  "forecast" =>
    {MyApp.Account, :projected_balance, fields: [:week, :balance], simulated: true}
}

AshA2ui.Dynamic.resolve(spec, allowlist: allowlist, sources: sources)
```

```json
{"kind": "chart", "name": "cash", "source": "cash", "type": "line",
 "x": "week", "y": ["balance"]}
```

- A **module** serves the kinds whose `Source` behaviour it implements. It is
  given the actor, the tenant and the world, as on a declared surface, and
  decides what they may see.
- **`{resource, action, fields: [...]}`** serves charts and reports on a surface
  over that resource. `fields` lists the keys of the action's rows that a spec
  may show. A spec may ask the reader for the action's public arguments
  (`params`, all of them when it names none). The action runs as the reader,
  under its policies.
- `simulated: true` and `synthetic: true` or `false` say what the rows are. The
  chart then carries the label. A spec has no key for either, nor for `action`
  or `world`. A `"type": "calibration"` needs `synthetic` to be stated.
  Simulated and made-up rows are offered to charts only, since a report has no
  label for them.

Pass the same `:sources` to `spec_schema/2`, which then describes them, to
`to_dsl_source/2`, which writes the module or the action in their place, to
`deserialize/2`, and to `AshA2ui.Dynamic.Importer.import/2`. A wrong offer is a
mistake of the host and raises.

## Recipes

A recipe is an arrangement that a person wrote. A spec names it and says what
goes in it:

```json
{
  "recipe": "review",
  "bindings": {
    "resource": "Claim",
    "queue": ["number", "status"],
    "record": ["number", "claimant", "amount", "status"],
    "evidence": [{"kind": "graph", "name": "links", "source": "claim_links", "context": "record"}]
  }
}
```

The host says which there are. Without this, none:

```elixir
config :ash_a2ui, :recipes, [
  AshA2ui.Dynamic.Recipes.Review,
  AshA2ui.Dynamic.Recipes.Directory,
  AshA2ui.Dynamic.Recipes.Compare,
  MyApp.Recipes
]
```

| Recipe | Arrangement |
| --- | --- |
| `review` | a queue, the record chosen in it, the evidence for it |
| `directory` | a list, the record chosen in it |
| `compare` | two records of one resource, each chosen by the reader |

`AshA2ui.Dynamic.Recipe` shows how to write one. What it makes is a spec like
any other: the same allowlist, sources, limits and verifiers hold, and it cannot
name another recipe. A recipe that raises is refused in words. The log says where
it raised, and not the bindings.

`resolve/2` returns a surface that holds the spec the recipe made, so a stored
surface does not change when the recipe does. `surface.recipe` and the promoted
source say which recipe it was.

## Evaluating composed surfaces

Three questions, in this order:

1. Is the spec valid? `spec_schema/2` is a JSON Schema.
2. Can it be built? `resolve/2`, over what the host allows.
3. Does it answer what was asked? `AshA2ui.Dynamic.Judge.judge/2` asks the judge
   the host configured:

```elixir
config :ash_a2ui, :judge, MyApp.SurfaceJudge
```

This package ships no judge and calls no model. Without a judge, or when it
fails, the answer is `{:not_judged, reason}`. Count it apart: it is not a pass.

## Limits of a spec

| What | Limit |
| --- | --- |
| Depth | 12 levels |
| Values, in all | 5,000 |
| Text, in all | 200,000 bytes |
| Entries in a list of names or entities | 64 |
| A page | 100 rows |
| Options of a select or a context | 500 |
| Lines of a log tail | `AshA2ui.LogTail.max_limit/0` |

The schema states the range of every number. One outside it is refused, not
cut down to it.

Text is plain words. A Markdown link or picture is refused, and a table's
`footer_link` is an address on the same site (`/...`, `#...` or `?...`).

## The validation pipeline

`AshA2ui.Dynamic.resolve(spec, allowlist: allowlist)` runs:

1. **Bounds** — the size of the spec, before anything in it is read.
   Then the **allowlist gate** — the spec's `resource` (and every context
   `resource`, related-table `resource` and `sections` source) must be in
   the host-configured allowlist. Nothing outside it is introspectable or
   renderable.
2. **Entity building** — every spec entry is built through
   `Spark.Dsl.Entity.build` with the extension's own entity definitions,
   so Spark's option schemas (types, `one_of` values, required options,
   defaults) apply to specs exactly as to DSL blocks. Identifier strings are
   format-checked (`^[a-zA-Z]\w*$`, ≤ 64 bytes) before becoming atoms, and
   list sizes are bounded. New names are refused once half of the node's
   atom table is in use. A name may end in `?` where a field or an action of
   the resource has that name (`"blind?"`). It is looked up and never becomes
   a new atom, and a spec cannot give a part of its own such a name. Sources, their row keys and their arguments, and the
   modules and functions of a `via`, are compared as text and never become
   atoms.
3. **Field inference** — `AshA2ui.Transformers.InferFields`, unchanged:
   tables without `fields` get the public attributes, forms the create
   action's accepts.
4. **The compile-time verifiers, at runtime** — the resolved entities are
   wrapped in a synthetic standalone-style DSL state and run through the
   *same verifier modules* the DSL compiles with (components, layouts,
   contexts, fields, actions, queries, relationships, nested forms). Same
   checks, same messages: fields must be public and existent, form fields
   accepted by their actions, query allowlists sound, relationship paths
   walkable, `visible_when` values castable.

The result is `{:ok, %AshA2ui.Dynamic.Surface{}}` or
`{:error, [%AshA2ui.Dynamic.Error{}]}` — structured `path` + `message`
errors that reuse the verifier texts (which enumerate what *is* available),
so an LLM tool loop can feed them back and self-correct:

```elixir
case AshA2ui.Dynamic.resolve(spec, allowlist: allowlist) do
  {:ok, surface} -> {:ok, surface}
  {:error, errors} -> {:error, AshA2ui.Dynamic.Error.messages(errors)}
end
```

Every verifier runs (rather than halting at the first failure), so a
composer correcting several mistakes converges in fewer round trips.

## The allowlist

```elixir
allowlist = AshA2ui.Dynamic.allowlist([MyApp.Feedback, MyApp.Accounts.User])

# or: everything that already has a declared surface
allowlist =
  :my_app
  |> AshA2ui.Dynamic.extension_resources()
  |> AshA2ui.Dynamic.allowlist()
```

Resources are named by their short module name (pass a `%{"name" => Module}`
map to control naming). Relationship traversal (form selects, `source`
columns, search paths) is bounded exactly as on declared surfaces: only the
resource's own public relationships are walkable, and every read —
including option loads and picked-value lookups — is an authorized Ash read.

`AshA2ui.Dynamic.describe_resources(allowlist)` returns a compact JSON-able
description of each resource (public attributes with types and enum values,
actions with accepts/arguments, public relationships) — embed it in the tool
description or system prompt, because an LLM cannot compose against fields
it cannot see.

## Serving a surface (the host contract)

`resolve/2` is stateless. What makes the action round trip tamper-proof is a
storage discipline the host must follow:

1. **Resolve once, server-side.** Keep the returned `%Surface{}` in server
   state — a LiveView assign, ETS, a cache — keyed by `surface.surface_id`.
2. **Serve actions from the server-held struct.** Route the renderer's
   messages to `AshA2ui.Dynamic.handle_action(surface, message, actor: actor)`
   using the stored surface looked up by the message's surface id. Never
   rebuild a surface from anything the client echoes back — the client's
   `surfaceId` selects *which* stored surface handles the message, and
   everything else about the message is validated the same way declared
   surfaces validate it (`row_actions` allowlist, query allowlists,
   `visible_when` enforcement, authorized reads).
3. **Drop the struct when the surface is dismissed.**

A LiveView host in full:

```elixir
def handle_info({:agent_designed_surface, spec}, socket) do
  case AshA2ui.Dynamic.resolve(spec, allowlist: @allowlist) do
    {:ok, surface} ->
      messages =
        AshA2ui.Dynamic.build_surface(surface, actor: socket.assigns.current_user)

      {:noreply,
       socket
       |> assign(:dynamic_surface, surface)
       |> push_event("a2ui:messages", %{messages: messages})}

    {:error, errors} ->
      # feed AshA2ui.Dynamic.Error.messages(errors) back to the agent loop
      {:noreply, socket}
  end
end

def handle_event("a2ui:message", message, socket) do
  surface = socket.assigns.dynamic_surface

  messages =
    case AshA2ui.Dynamic.handle_action(surface, message,
           actor: socket.assigns.current_user
         ) do
      {:ok, messages} -> messages
      {:error, messages} -> messages
    end

  {:noreply, push_event(socket, "a2ui:messages", %{messages: messages})}
end
```

Because specs contain no secrets and validation is deterministic, storing
the raw spec and re-resolving it (e.g. after a LiveView reconnect, with the
same `:surface_id`) is also sound. The invariant that matters: **the server
is the only source of the spec.**

`build_surface/2`, `build_data_model/2`, and `handle_action/3` take the same
options as their `AshA2ui.Info` / `AshA2ui.ActionHandler` counterparts —
`:actor`, `:tenant`, `:authorize?` (default `true`), `:query_state`,
`:context_state` — and authorization is actor-based exactly as on declared
surfaces.

## The spec-as-artifact lifecycle: propose → ratify → persist → promote

A validated spec is worth keeping. The lifecycle API treats specs as
first-class artifacts — serializable, diffable, and promotable — so an
organization's library of agent-designed surfaces can grow as a reviewed
asset instead of evaporating with the chat session:

1. **Propose.** The agent emits a spec; `resolve/2` validates it and the
   host serves it (everything above).
2. **Ratify.** A human reviews what the spec *is* — or, for an updated
   spec, what changed: `AshA2ui.Dynamic.diff(stored, proposed)` computes a
   change summary at the spec vocabulary level (components, queries and
   their presets, fields, actions, contexts, matched by name; option
   changes with old and new values — never a raw JSON diff).
   `AshA2ui.Dynamic.Diff.summary/1` renders it as review lines:

   ```elixir
   AshA2ui.Dynamic.diff(stored, proposed) |> AshA2ui.Dynamic.Diff.summary()
   # => [
   #   ~s(surface: title changed from "Feedback" to "Recent feedback"),
   #   ~s(added query "default"),
   #   ~s(component "table": row_actions changed from [] to ["toggle_done"])
   # ]
   ```

3. **Persist.** `AshA2ui.Dynamic.serialize/1` produces the canonical stored
   form: a versioned JSON envelope (`{"spec": ..., "spec_format": 1}`) with
   object keys sorted at every level, so semantically identical specs
   serialize byte-identically. `AshA2ui.Dynamic.fingerprint/1` derives the
   matching `"sha256:..."` content identity. Loading goes through
   `AshA2ui.Dynamic.deserialize(serialized, allowlist: allowlist)` — which
   **re-validates against the current resource state**. A spec saved six
   months ago is a claim about resources that may have changed; fields or
   actions removed in the meantime come back as the same structured
   `AshA2ui.Dynamic.Error` list a freshly composed spec would produce.
   Drift is a reviewable error, never a crash.
4. **Promote.** When a stored spec earns permanence,
   `AshA2ui.Dynamic.to_dsl_source/2` generates a checked-in standalone UI
   module — formatted, compile-ready, provenance-commented with the spec's
   fingerprint:

   ```elixir
   {:ok, source} =
     AshA2ui.Dynamic.to_dsl_source(spec,
       module: MyApp.UI.RecentFeedbackUI,
       allowlist: allowlist
     )

   File.write!("lib/my_app/ui/recent_feedback_ui.ex", source)
   ```

   Resolving the generated module produces a surface equivalent to
   resolving the spec directly (the test suite holds this as a round-trip
   property). Promotion changes *where* the declaration lives — reviewable
   code with compile-time verification instead of stored data — never what
   it renders. The spec's `title` is host-rendered chrome, not DSL
   vocabulary; it is carried into the generated module's `@moduledoc`.

## Capability edges (honest limits)

- The spec exposes **exactly the DSL vocabulary** — nothing the DSL cannot
  declare can be composed. No free-form layout, no custom components, no
  arbitrary filters beyond `query` allowlists and presets, at most one form
  per surface.
- `via`-delegated row actions are part of the spec (as
  `"Mod.fun/arity"` + args), but the callable modules are **host
  configuration**: `resolve/2` accepts a `:via_allowlist`, and a spec whose
  delegate module is not on it is rejected. The parser additionally
  validates — at resolve, never at call time — that the delegate's module
  is loaded and exports the function at the applied arity. Existence is not
  authorization: without an explicit `:via_allowlist`, no spec-carried
  `via` resolves.
- Widget/format hints are limited to the encoder's vocabulary
  (`text_field`, `check_box`, `choice_picker`, `date_time_input`; `date`).
- A dynamic surface is only as capable as the resource's actions and
  policies: a spec cannot invent actions, expose private fields, or bypass
  `authorize?: true`. On policy-less resources, dynamic surfaces (like
  declared ones) are *not* access control.
- Dynamic resolution reports errors at runtime, to the composer — a human
  authoring a surface should prefer the DSL and get compile-time
  diagnostics instead.
