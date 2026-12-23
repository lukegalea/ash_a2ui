# Contexts and Details

Admin screens are often *selection-driven*: pick a user, see their
practices, pick a practice, see its visits, pick a visit, see its detail.
AshA2ui models this with **surface contexts** — named, server-validated
record selections that scope everything else on the surface — plus
**dependent option sources**, **context-scoped tables**, and **`:detail`
components** for the master/detail pattern.

## Declaring contexts

```elixir
defmodule MyApp.UI.VisitsAdminUI do
  use AshA2ui.Standalone

  a2ui do
    for_resource MyApp.Visits.Visit
    surface_id "visits_admin"

    context :user do
      resource MyApp.Accounts.User
      option_label :email
      option_search [:email, :name]
    end

    context :practice do
      resource MyApp.Practices.Practice
      option_label :name
      depends_on :user
      depends_on_path [:memberships, :user_id]
      auto_select_single true
    end

    context :visit do
      resource MyApp.Visits.Visit
      picker false
    end

    component :detail, :user_card do
      context :user
      fields [:name, :email]
    end

    component :table do
      fields [:patient_name, :status, :inserted_at]
      query :default
      context_filter user_id: :user, practice_id: :practice
      require_context [:user]
      select_context :visit
    end

    component :detail, :visit_detail do
      context :visit
      fields [:patient_name, :status, :note_text]
    end

    query :default do
      search_fields [:patient_name]
      sortable [:inserted_at]
      range_filters [:inserted_at]
      default_sort inserted_at: :desc
      page_size 25
    end
  end
end
```

A `context` is a named record selection over any Ash resource (not
necessarily the surface's). Its option-loading config (`option_label` /
`option_value` / `option_sort` / `option_limit` / `option_search`) works
exactly like a relationship select's. Everything is compile-time verified
by `AshA2ui.Verifiers.VerifyContexts`.

## The emitted picker

Each context with `picker true` (the default) renders a surface-level
composite (ids frozen): a `context_<name>` **Card** over a
`context_<name>_body` Column with a label, the current selection's label +
a **Clear** button, a search input + button (only with `option_search`),
and an option `List` over `/options/<name>` whose buttons select.
Pickerless contexts (`picker false`) render nothing — they are selected
through a table's `select_context` row button.

Everything on the wire is plain basic catalog, so any A2UI renderer shows
a working (if flat) picker. The shipped merged catalog
(`priv/js/ash_a2ui_catalog.js`, see [Theming](theming.md)) recognizes the
composite by its frozen ids and upgrades it client-side: searchable
pickers become a **typeahead combobox** (debounced search-as-you-type over
the same `context_search` wire action, options in an anchored overlay with
keyboard navigation — never a pre-search flat list — and the selection
collapsed to a chip with Clear); non-searchable pickers render their
option page as a **chip group** with the selection highlighted. No custom
component types are emitted — renderers without the merged catalog fall
back to the flat composite (progressive enhancement).

Three client actions drive selection (wire contract, frozen):

| Action | Context | Effect |
|---|---|---|
| `"context_search"` | `{"context": name, "search": str, "contexts": {"@path": "/context"}}` | Rewrites `/options/<name>` (dependency-filtered, allowlisted search) |
| `"context_select"` | `{"context": name, "value": id, "contexts": ..., "query": ...}` | Validates the id through an **authorized read**, cascades, re-emits state |
| `"context_clear"` | `{"context": name, "contexts": ..., "query": ...}` | Unselects and cascades |

A selection change emits: the rewritten `/context` map, `/options/<name>`
for every dependent picker the cascade re-derived, `/detail/<context>` for
every changed context with detail components, and a refresh of every table
whose `context_filter` references a changed context (through the carried
query state, like any refresh).

## Dependencies and cascades

`depends_on` + `depends_on_path` make a context dependent on another
(declared **before** it — declaration order doubles as the dependency
order, which also rules out cycles):

- its options are filtered by
  `<depends_on_path's terminal> == <parent's selected value>` — every step
  but the last a public relationship, the last a public attribute
  (to-many paths get exists semantics; `[:owner_id]` works for plain
  `belongs_to` columns),
- while the parent is unselected, its options are `[]`,
- when the parent **changes or clears**, it is cleared and its options
  re-derived — transitively down the chain,
- with `auto_select_single true`, a cascade leaving exactly one option
  selects it automatically (and that counts as a change for *its*
  dependents).

Selection is server-authoritative: the client only ever sends a record id,
and the changed context's id is validated through the context resource's
primary read **with the surface's actor/tenant/authorize? and the
dependency filter applied** — an id the actor cannot read, or one outside
the selected parent's scope, is rejected. Carried values of *other*
contexts are scoping input like query filters (the reads they scope are
themselves authorized); authorization stays in Ash policies.

## Scoping tables

- `context_filter user_id: :user, practice_id: :practice` — ANDs
  `<attribute> == <context's selected value>` onto every read of the table
  (initial load, refreshes, `query` actions) for each **selected** context;
  unselected contexts contribute no filter.
- `require_context [:user]` — until at least one of the named contexts is
  selected, the table renders `[]` and **no read executes** (the query
  state reports `totalCount: 0`). Required contexts must appear in the
  table's `context_filter`.
- `select_context :visit` — adds a per-row button (`row_context_button`,
  labelled "Select visit" in both the basic and admin compositions)
  dispatching `context_select` for the named context with the row's id: the
  master/detail hook. The context's resource must be the table's resource.
  The label says what it does — the task panel's own "View" opens the record
  in the panel; "Select" makes it the context's selection. A board
  (`display :board`) takes it too: every card gets the button
  (`row_context_<lane>_button`); other sectioned tables do not.
- A **related table** (`resource` on the `:table`, scoped through
  `context_filter`) is a read-only view of another resource: it renders no
  View/Edit controls and no create button, whatever the surface's form
  declares. Its rows read exactly as the initial render's after a context
  selection refreshes them (enum labels, links, badges).

## `:detail` components

A `:detail` component renders its context's selected record as a Card
(`detail_<name>` over a `detail_<name>_body` Column): a heading and one
label/value row per field, each value bound to
`/detail/<context>/<field>`. Fields default to the **context resource's**
public attributes and may include public calculations/aggregates (loads are
computed against the context's resource). Multiple details may render the
same context; they share the `/detail/<context>` value.

### Before a record is chosen

Until a record is chosen, `/detail/<context>` is `{}` and a card draws each of
its labels with a dash. A long card beside a list says it in one line instead
with `no_record_text` (admin catalog 3.85):

```elixir
component :detail, :visit do
  label "Visit"
  context :visit
  fields [:type, :status, :scheduled_for]
  no_record_text "Choose a visit to see it here."
end
```

The card keeps its heading. `:default` in place of the words is the library's
"Nothing is chosen.". When what is chosen could not be read, the line says that
and not yours. Choosing a record puts the fields in its place: a screen reader
hears what the record is called, and the focus stays on the button that chose.
A record whose fields are empty draws them as ever; see `hide_empty` and
`empty_text` for those. The basic catalog draws the fields, as without the
option.

What it is called is the context's `record_name`:

```elixir
context :visit do
  resource MyApp.Visits.Visit
  record_name :display_name   # "Ada Lovelace, 5 March"
  picker false
end
```

It may be a public attribute, calculation or aggregate. It is read as the
viewer, with the chosen record and for nothing else, so a calculation that is
slow or that cannot be sorted by costs the options and the table nothing.
Without it the name is the `option_label`. An id is never said. Where the name
is empty, is the record's id, or is hidden from the viewer by a field policy,
the card says "What is chosen is shown.". A calculation has a field policy of
its own: one that hides a field does not hide a name that is made of it.

Several cards may show the same record. Each has its words while nothing is
chosen, and the choice is said once, by the first card that is in view.

### Editing a record in place

A `:detail` card may let a person correct the values they read (admin
catalog 3.11). `editable` lists the fields, the update action that saves them
and the per-record gate; a field shown as a display calculation names the
attribute it edits with `edit`:

```elixir
component :detail, :facts do
  context :statement
  fields [:title, :amount_text]

  editable do
    fields [:title, :amount_text]
    update_action :correct
    visible :correctable
  end
end

field :amount_text do
  edit :amount
end

save_bar do
  context :statement
  message "You have unsaved changes"
end
```

The record carries, under `/detail/<context>`, `_edit_<field>` (the edited
attribute's value, which the input starts from) and `_editable_<card>`
(whether the record offers editing). Changes wait on the client at
`/ui/edits/<card>` (`{recordId, values}`) until the surface's `save_bar`
saves them all through `"save_changes"`: each card's update action on its
record with only its changed fields, in one transaction, then the bar's
`confirm` `then_action` when the person chose it. A success clears
`/ui/edits` and re-reads each saved card's record; a refusal keeps the
changes and writes each edited field's error to
`/ui/edit_errors/<card>/<field>`. The bar counts the context's `review`
fields still pending or missing, and its `confirm` asks before a save while
any wait. See the `save_bar` entity docs and the admin catalog's 3.11
changelog entry for the wire.

On a record a person is still drafting, `show_always` (admin catalog 3.93)
keeps the bar up while nothing changed: it reads `message_saved` with Save
disabled, and turns into the unsaved bar once a change waits. A
`leave_guard` on the bar (3.93) asks before the page is left while a change
waits, as an `editable_document`'s does:

```elixir
save_bar do
  context :statement
  message "You have unsaved changes"
  message_saved "All changes saved"
  show_always :drafting

  leave_guard do
    title "Leave without saving?"
  end
end
```

What a save says can depend on the record as saved. `saved_message_when`
(admin catalog 3.98) takes `field: "message"` pairs over boolean fields of
the bar's record; after the commit the record is read again as the actor,
with the saved cards' records, and the first pair whose field is `true`
gives the message, else `saved_message`. A `confirm`'s `then_saved_message`
still words a `then` choice:

```elixir
save_bar do
  context :statement
  saved_message "Changes saved."
  saved_message_when needs_approval: "Changes saved. The statement now needs approval."
end
```

#### A value that names another record

A field whose value is another record's id (a `belongs_to` source attribute,
or an argument the update action passes to a relationship) is picked from a
list with a `record_choice` inside `editable` (admin catalog 3.96):

```elixir
component :detail, :facts do
  context :bill
  fields [:title, :payee_name]

  editable do
    fields [:title, :payee_name]
    update_action :correct

    record_choice :payee_name do
      resource MyApp.Payee
      read_action :active
      option_label :name
      option_search [:name, :city]
    end
  end
end

field :payee_name do
  edit :payee_id
end
```

The options are read through `read_action` as the actor, with the surface's
tenant, into `/options/<card>.<field>`; `option_search` makes typing search
them on the server (`"option_search"` with `"field" => "<card>.<field>"`),
else the input narrows them by label. A pick waits like any other change, at
`/ui/edits/<card>/values/<field>`, with its label at
`/ui/edits/<card>/labels/<field>` for the card to show. It sends
`"option_select"` (`"component"`, `"field"`, `"value"`), which reads the
record again as the actor and writes a refusal to
`/ui/edit_errors/<card>/<field>`; `"save_changes"` reads every picked record
again before the update action runs, so an id the actor cannot read is
refused at the field's input and nothing is saved. A "create new" entry at
the foot of the options is not offered yet.

## Refreshes and transports

Every action context on a context-enabled surface carries the current
`/context` map under `"contexts"` — success refreshes and `query` reads run
under that scope. `AshA2ui.Info.build_surface/2` /
`build_data_model/2` accept `:context_state` (the carried `/context` map)
so full refreshes preserve selections; `AshA2ui.LiveRenderer` tracks the
last pushed `/context` automatically and passes it to PubSub refreshes,
exactly like `:query_state`.

### Deep links

`AshA2ui.Info.context_state_for/3` validates externally carried selections
(`%{"person" => id}`) into a `:context_state` — each through the same
authorized read and cascade as a `"context_select"`, in declaration order;
unreadable and unknown ids are dropped and labels are derived from the
records. `AshA2ui.LiveRenderer` applies it to `?ctx[<context>]=<id>` on
mount (plus `?q[...]` for the `/query` state), and with `deep_link: true`
writes context changes back to the URL with `push_patch` — a selected
detail is a shareable, back-button-friendly URL.

Under the admin catalog, `:detail` fields render as `fieldDisplay`
components (typed formatting, reference links bound to
`/detail/<context>/_links/<field>`, bulleted multi-line text as a list).
Details may render declared `source`/`link`/`links` fields when their
context selects the surface's own resource.

### Marks

`mark` on a `field` says whether its value is a fact, a suggestion or not known,
on a detail card and in every table that draws the field:

```elixir
field :score do
  mark {:calc, :score_mark}
end
```

`score_mark` is a public attribute or calculation that returns `:proposed`,
`:observed`, `:admitted`, `:authorized`, `:unknown`, `:conflicting` or `:stale`.
Anything else it returns is drawn as unknown, and so is a value or a mark the reader may not see.
See `AshA2ui.Mark`, and
[ADR 0031](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0031-a-mark-fails-towards-unknown.md)
for why.

Where the value rests on evidence, declare `evidence {:calc, :score_evidence}` in
place of `mark`. It returns `:observed`, `:inferred`, `:submitted`, `:accepted`,
`:established`, `:unverified`, `:conflicting` or `:stale`, and that decides the
mark. See `AshA2ui.Evidence`.

`assurance {:calc, :score_assurance}` adds how many of five steps the value has
passed, and `disagreement {:calc, :score_disagreement}` how far its sources
disagree, from 0.0 to 1.0. A number that is `nil` is said to be not known. See
`AshA2ui.Gauge`. In a list, `gauges :foot` in the `row_layout` draws those of the
title at the foot of each row, as wide as the row.

Where only some values need a mark, the calculation returns `:none` for the others.
They are drawn as values without a mark. `nil` stays unknown.

### A yes or a no

```elixir
field :signed_by_both do
  sign :yes_no
end

field :decided_by do
  sign {:calc, :confirmed}
  mark {:calc, :decided_by_mark}
  mark_words admitted: [yes: "Confirmed", no: "Rejected"], proposed: "Rule"
end
```

`sign :yes_no` draws a boolean as a tick or a cross with its word, "Yes" or "No". `sign {:calc, :confirmed}` is for a
value that tells of a yes or a no, such as who decided and when: the sign of the boolean `confirmed` is drawn before it.
A value whose answer is `nil`, or may not be seen by the reader, has a question mark and "Not known", and never a cross.
A no is not red: it refuses nothing. See `AshA2ui.Sign`.

`mark_words` are the host's own short words for a mark, or for a state of `evidence`. Where the field has a `sign`, a
pair has one for a yes and one for a no. A word stands alone only over a value that is admitted or authorized. Over any
other it follows the mark's, "Proposed: Rule", so that no word makes a suggestion look accepted, and a word that is
another mark's does not compile. They are translated in the metadata domain. See
[ADR 0043](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0043-a-host-names-a-mark-and-a-mark-keeps-its-meaning.md)
for why.

### A value that its sources disagree about

```elixir
field :rent do
  evidence {:calc, :rent_evidence}
  claims {:calc, :rent_claims}
end
```

While `rent_evidence` is `:conflicting` there is no one rent, so a field with `claims`
does not show the one that the record holds. It draws what each source says in its
place, with who says it and when. `rent_claims` returns a list of `%{value:, source:,
at:}`, with `:withheld` for a claim that the reader may not read: the page says how
many are withheld, and nothing else of them. A table has room for how many claims
there are. In any other state the field is as it is without `claims`. See
`AshA2ui.Claims`, which has a calculation that counts what a policy filters away, and
[ADR 0038](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0038-a-page-does-not-pick-a-claim.md)
for why.

### A value against its limit

```elixir
field :spent do
  meter maximum: {:calc, :budget}, unlimited: {:calc, :uncapped}
end
```

A `meter` draws the number of its field as a bar under it, with the rest of the
sentence beside it: "of 5,000", "over 5,000 by 1,250", or "no limit" for a record
whose `uncapped` is `true`. A value or a limit that is `nil`, or that the reader may
not see, is said to be not known: a budget that nobody set is not one without an
end. `tone:` is a badge tone, or the field that names one. See `AshA2ui.Meter`.

### Receipts

A `:receipt` component draws where one value came from. Its context's
selection is the address of the value, and an `AshA2ui.Receipt.Source` answers
the address with a list of steps. `receipt true` on a `field` puts the button
that selects the address beside the value. A step whose sources disagree takes
`value: {:claims, [claim]}`, and says what each of them says. Steps that are not known, values the
reader may not see and an answer that was cut short are each said in words; see
`AshA2ui.Receipt` for what is enforced and for the shape of the state, and
[ADR 0024](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0024-a-receipt-says-what-it-does-not-know.md)
for why.

### Log tails

A `:log_tail` component draws the newest lines of a log, of the record a
context has selected or of no record at all. An `AshA2ui.LogTail.Source`
answers with the lines, and names the `Phoenix.PubSub` topic that says there
are newer ones. New lines are read by the LiveView as its own actor and go to
`/log_tail/<name>` and nowhere else. See `AshA2ui.LogTail` for what is bounded
and what the reader is told.

### Trees

A `:tree` component draws entries with entries below them. An
`AshA2ui.Tree.Source` answers with those at the top, and with those below one
when the reader opens it. Choosing an entry selects its id in the component's
context, through the context's own read. A branch that could not be read says so
where it is and is never drawn as an end. See `AshA2ui.Tree` for what is bounded,
for what a cycle or an id used twice does, and for the state at `/tree/<name>`.

### Graphs

A `:graph` component draws things and what connects them, and selects the one that is
chosen in its context. An `AshA2ui.Graph.Source` answers with nodes and edges. An edge
says whether it was observed or is only declared, and a node that could not be resolved
is drawn in a group of its own. Beside the drawing is an outline with the same nodes and
edges in words: the keyboard and a screen reader use it, and the basic catalog shows it.
See `AshA2ui.Graph` for what is bounded and for the state at `/graph/<name>`.

Cytoscape draws it, and dagre lays it out. The host adds the npm packages `cytoscape`
and `@dagrejs/dagre`, like `lit`. The catalog loads them the first time there is a graph
to draw, through the `loadGraph` dependency of `createAshAdminCatalog`, and never when no
graph appears. `priv/js/ash_a2ui_graph.js` is the module to load, bundled separately from
`app.js`:

- **An ESM bundle with code splitting** (`esbuild --format=esm --splitting`):

  ```js
  createAshAdminCatalog({
    // ...the usual deps
    loadGraph: () => import("../../deps/ash_a2ui/priv/js/ash_a2ui_graph.js"),
  })
  ```

- **A classic (IIFE) app.js**: add the file as a second esbuild entry point, keep
  `/assets/*` external, and load it by URL:

  ```js
  createAshAdminCatalog({
    // ...the usual deps
    loadGraph: () => import("/assets/js/ash_a2ui_graph.js").then(() => window.AshA2uiGraph),
  })
  ```

Without `loadGraph`, or when the engine cannot draw, the outline is there alone. The
engine needs no `unsafe-eval`, no `blob:` and no worker. Cytoscape adds one inline style
rule to the page. A policy without `'unsafe-inline'` in `style-src` refuses it and reports
that; the rule is not needed here, and the graph is drawn.

### Comparisons

A `:diff` component compares two sides of what its context has selected, line by
line. An `AshA2ui.Diff.Source` answers with the lines and says of each which side has
it. A line that could not be compared is drawn as one, and "There are no
differences." is said only when every line was compared. When the sides change while
the comparison is open, it says so. See `AshA2ui.Diff` for what is bounded and for the
state at `/diff/<name>`.

### Worlds

The same surface can show records that are not the live ones: a simulation's, a
plan's. `?world=<ref>` names them, and an `AshA2ui.World.Provider` of the host
says what the reference means, how its records are read and what an action taken
there carries. A component or a layout column with `world :live` shows the live
record beside them, at `/detail_live/<context>` for a detail. See `AshA2ui.World`
and [ADR 0025](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0025-a-world-is-part-of-the-address.md).

Surfaces without `context` entities are byte-for-byte unchanged (no
`"context"`/`"detail"` keys, no `"contexts"` bindings — frozen contract).

See [Data Model Conventions](data-model-conventions.md) for the reserved
paths and [Queries and Pagination](queries-and-pagination.md) for
`range_filters`, which pairs naturally with context-scoped tables.
