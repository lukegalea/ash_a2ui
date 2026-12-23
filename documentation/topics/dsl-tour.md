# A tour of the DSL and the transports

The README shows one surface. This page shows the rest of the common vocabulary. The other topic pages
go further into each part.

## A standalone UI module

Keep UI metadata out of shared domain resources (or define multiple surfaces
for one resource) with `AshA2ui.Standalone`:

```elixir
defmodule MyApp.UI.TicketUI do
  use AshA2ui.Standalone

  a2ui do
    for_resource MyApp.Support.Ticket
    surface_id "tickets"

    component :table do
      fields [:subject, :status]
      row_actions [:update]
    end
  end
end
```

Standalone modules are accepted anywhere a resource is:
`AshA2ui.Info.build_surface(MyApp.UI.TicketUI, actor: user)`.

## Search, filtering, sorting, pagination

Tables get server-enforced querying through a named `query` allowlist — the
client references it by name and can only use what you declare (arbitrary
client sort/filter params are rejected before Ash is called):

```elixir
a2ui do
  query :default do
    search_fields [:subject, [:requester, :email]]  # attrs or relationship paths, ci-contains, OR'd
    sortable [:subject, :inserted_at]
    filters [:status]                 # equality filters (expression calcs allowed)
    default_sort inserted_at: :desc
    page_size 25
    max_page_size 100
    default_preset :active

    preset :active do                 # composite predicates, selected by NAME
      filter deleted_at: nil
    end

    preset :deleted do
      read_action :deleted            # escape hatch for richer predicates
    end
  end

  component :table do
    fields [:subject, :status, :inserted_at]
    query :default
  end
end
```

The encoder emits the search field, preset + filter pickers, and pagination
buttons; the `"query"` action validates every request against the allowlist
and answers with `/records` + `/query` data-model updates. Clients never
send predicates — presets travel as names only. See
[Queries and Pagination](queries-and-pagination.md).

## Row actions with prompts and conditional visibility

Row actions can collect arguments through a Modal prompt and show/hide per
row from record state — enforced server-side on every invoke:

```elixir
a2ui do
  component :table do
    fields [:code, :status]
    row_actions [:approve, :decline]
    query :default
  end

  action :approve do
    visible_when status: :pending     # per-row; handler re-checks on invoke
  end

  action :decline do
    prompt_fields [:notes]            # must be args/accepts of :decline
    prompt_title "Decline referral"
    visible_when status: [:pending, :approved]
  end
end
```

`:decline` renders as a `Modal` whose Confirm sends `invoke` with a
`"values"` map (filtered to the declared prompt fields, cast against the
action's arguments); validation errors land on `/errors/notes` inside the
Modal. See
[Actions and Authorization](actions-and-authorization.md).

## Multiple table sections with scoped refreshes

Name extra `:table` components to build multi-section surfaces (review
dashboards, split lists). Each table gets its own read action, fields, and
query; `action ... refreshes` limits which sections a row action's success
rewrites. Calculation and aggregate fields render like attributes:

```elixir
a2ui do
  for_resource MyApp.Review.Item
  surface_id "review"

  component :table, :new_items do
    fields [:name, :occurrence_count]    # occurrence_count: an aggregate
    read_action :new_items
    row_actions [:approve, :dismiss]
    query :new_q
  end

  component :table, :done_items do
    fields [:name, :state]
    read_action :done_items
  end

  query :new_q do
    search_fields [:name]
    sortable [:name, :occurrence_count]  # aggregates are sortable
  end

  action :approve do
    refreshes [:new_items]               # success rewrites only /records/new_items
  end
end
```

Multi-table surfaces scope the data model per table
(`/records/<component_name>`, `/query/<component_name>`); single-table
surfaces are unchanged. See
[Multi-Section Surfaces](multi-section-surfaces.md).

## Relationships

`belongs_to` form fields render as selects automatically — a form field whose
name matches the relationship's `source_attribute` becomes a `ChoicePicker`
with options loaded from the destination (actor/tenant-scoped, policies
apply). Table columns can read through loaded relationships with `source`:

```elixir
relationships do
  belongs_to :author, MyApp.Blog.Author, public?: true
end

a2ui do
  component :table do
    fields [:title, :author_email]
  end

  component :form do
    fields [:title, :author_id]       # author_id -> ChoicePicker, no DSL needed
    create_action :create
    update_action :update
  end

  field :author_email do
    label "Author email"
    source [:author, :email]          # column read through the loaded relationship
  end
end
```

Option labels default to the first existing public attribute of
`[:name, :title, :label, :username, :email]` on the destination (else its
primary key); `option_label` / `option_value` / `option_sort` /
`option_limit` override the defaults, and `relationship` handles
action-argument fields. Everything is verified at compile time. See
[Relationship Rendering](relationships.md).

For destinations with thousands of records, `option_search` makes the select
**searchable** (search input + live result list instead of a static picker),
and `nested_form` edits related records inside the form — pick-and-attach or
inline sub-form rows, inferred from the action's `manage_relationship`
options:

```elixir
a2ui do
  component :form do
    fields [:subject, :author_id]
    create_action :create
    update_action :update

    nested_form :notes do          # manage_relationship(:notes, type: :direct_control)
      fields [:body, :rating]      #   -> inline sub-form rows (create/update/destroy)
    end

    nested_form :tags do           # manage_relationship(:tags, type: :append_and_remove)
      option_search [:name]        #   -> searchable pick-and-attach with remove buttons
    end
  end

  field :author_id do
    option_search [:name, :email]  # searchable select over the Author destination
  end
end
```

## Layout: form groups and card-style rows

Forms group fields into labeled N-column sections, and tables can render
records as cards — a title/badge header over a labeled metadata grid —
instead of flat cell rows. Both are structure-only (Rows of equal-weight
Columns; the renderer owns styling) and byte-identical to the flat output
when undeclared:

```elixir
a2ui do
  component :table do
    fields [:name, :slug, :trial_days, :is_active]

    row_layout do
      title :name
      badge :is_active
      badge_text true: "Active", false: "Inactive"
      meta [:slug, :trial_days]      # defaults to fields minus title/badge
      columns 2
    end
  end

  component :form do
    fields [:name, :slug, :trial_days, :expires_at]
    create_action :create
    update_action :update

    group :details do
      columns 2
      fields [:name, :slug]
    end

    group :scheduling do
      label "Scheduling"
      columns 2
      fields [:trial_days, :expires_at]
    end
  end
end
```

Group membership and `title`/`badge`/`meta` references are verified at
compile time. See [Layout](layout.md) for the emitted
component tree, the ordering contract, and the `_badge_<field>` convention.

## Building the surface

```elixir
messages = AshA2ui.Info.build_surface(MyApp.Support.Ticket, actor: current_user)
# => [
#   %{"version" => "1.0",
#     "createSurface" => %{
#       "surfaceId" => "tickets",
#       "catalogId" => "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json",
#       "components" => [...],
#       "dataModel" => %{...}
#     }}
# ]
```

Records are loaded through the resource's read action with `authorize?: true`
and your `actor:`/`tenant:` — policies apply exactly as everywhere else in
Ash.

## The experience layer

Every surface composes through the experience layer (`AshA2ui.Experience`):
an h1 title, a record **task panel** (browse / create / view / edit) driven
by the `start_create` / `view_record` / `start_edit` / `cancel_record_task`
client actions, **View** / **Edit** row controls (View only on surfaces with
a form, Edit only with a declared `update_action`, neither on a related
table), a **Create <Resource>** button on create-capable surfaces, pagination
that hides when there is one page, data-driven empty states, and typed
feedback for every action outcome at `/ui/feedback` (`kind` + `message`).
View is read-only (`/ui/panel/record`); edit is the explicit transition onto
the form buffer. Every detail of the reserved `/ui/*` state, the sentinels
and the task modes is documented on the `AshA2ui.Experience` moduledoc.

## Admin catalog

`config :ash_a2ui, :catalog, :admin_v1` selects the semantic admin catalog
(the default is `:basic`; `AshA2ui.Experience.admin?/0`): surfaces are
emitted as an `entityPage` of `dataGrid` (with `emptyState` / `pagination`
children and destructive-confirmed row actions), a `recordPanel`
(`fieldDisplay` for view mode, `formSection` + `actionBar` for
create/edit), and a `statusBanner` bound to `/ui/feedback` — declared in
`priv/a2ui/admin_v1/catalog.json`. A `display :calendar` table is a
`calendarView` (catalog 1.3) wrapping its `dataGrid`; see the Calendars
topic. A `diagram` is a `liveDiagram` (catalog 1.4) that loads mermaid
only when it appears; see the Live Diagrams topic. A `helpArticle`
(catalog 3.21) is a help article: a title and goal, numbered steps (who
does each, its words with strong labels, its figures and notes), an
outcome, a proof line and an optional `showMe` action. The encoder does not
emit it; a host or package writes the node itself. An `editable_document`
is an `editableDocument` (catalog 3.22): a template's text from the host's
source with the values of an action's inputs edited in place, unsaved rows
with a total, parsed and submitted on the server (catalog 3.24: a value can
be a choice of records the reader may read, searched by text; 3.25: the
values still waiting for review handed to the action, with the submit
disabled until none waits where the document says so); see the documents
usage rules. Advanced-feature
subtrees (sections,
reports, editable, nested forms, bulk actions, wizard steps,
boards) stay basic-composed (a table's `export` keeps its `dataGrid`, its
basic export controls after the grid), and query states carry plain boolean
pagination props alongside the pagination sentinels. The default `:basic`
catalog leaves the output unchanged. The Lit renderer registration ships
separately in `priv/js/ash_admin_catalog.js`
(`createAshAdminCatalog(deps)`), a plain ES module consumed by the host's
bundler.

## LiveView (batteries included)

```elixir
defmodule MyAppWeb.TicketA2uiLive do
  use AshA2ui.LiveRenderer,
    ui: MyApp.UI.TicketUI,
    actor_fn: & &1.assigns.current_user
end
```

That's the whole LiveView. On mount it subscribes (when `:pubsub` is
configured), builds the surface as an async task — the page renders
immediately and the shipped JS hook's skeleton shows until the first tree
hydrates — and pushes the messages to the shipped JS hook
(`priv/js/ash_a2ui_hook.js`) hosting `<a2ui-surface>`; client messages
arrive as the `"a2ui:message"` event and are routed through
`AshA2ui.ActionHandler`; and if the resource has
`Ash.Notifier.PubSub` configured, the LiveView subscribes on mount and pushes
`updateDataModel` refreshes when records change — live refresh across browser
tabs for free.

See the
[Getting Started tutorial](../tutorials/getting-started-with-ash-a2ui.md)
for the router and JS wiring, and
[Rendering Clients](rendering-clients.md) for the full
hook contract. The shipped LiveView hooks that need no
setup and no optional dependency are also listed in `priv/js/hooks.js` — each
hook's registered name mapped to `{events, load}` (the events it handles, and a
loader for eager or lazy registration).

Making the surface match your app's design system is covered in
[Theming](theming.md): the package ships a neutral
`--a2ui-*` CSS-variable theme (`priv/js/ash_a2ui_theme.css`), a merged
component catalog whose single-choice ChoicePicker is a native `<select>`
(`priv/js/ash_a2ui_catalog.js`), and hook support for wiring
`@a2ui/markdown-it` so headings render as headings.

## Plain JSON endpoint

Transport-agnosticism proof — a read-only surface is just a controller:

```elixir
defmodule MyAppWeb.A2uiController do
  use MyAppWeb, :controller

  def tickets(conn, _params) do
    messages =
      AshA2ui.Info.build_surface(MyApp.UI.TicketUI,
        actor: conn.assigns.current_user
      )

    json(conn, messages)
  end
end
```

Feed the response to any A2UI renderer. Mutations can be posted back as
`action` envelopes to a matching endpoint that calls
`AshA2ui.ActionHandler.handle/3`.

## Agent usage rules

AshA2ui ships LLM usage rules (`usage-rules.md` plus the
sub-rules in [`usage-rules/`](../../usage-rules/))
compatible with
[`usage_rules`](https://hexdocs.pm/usage_rules). To sync them into your
project's AGENTS.md, add `{:usage_rules, "~> 1.1", only: [:dev]}` and
configure it in your `mix.exs` project config:

```elixir
def project do
  [
    # ...
    usage_rules: [
      file: "AGENTS.md",
      usage_rules: [:ash_a2ui]
    ]
  ]
end
```

then run:

```bash
mix usage_rules.sync
```

`:ash_a2ui` inlines the main rules and all sub-rules. Use
`"ash_a2ui:actions"` / `"ash_a2ui:liveview"` / `"ash_a2ui:queries"` /
`"ash_a2ui:relationships"` / `"ash_a2ui:layout"` to pull in a single
sub-rule, or `{:ash_a2ui, sub_rules: []}` for the main rules only.
