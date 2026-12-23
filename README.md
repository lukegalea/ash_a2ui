![Elixir CI](https://github.com/lukegalea/ash_a2ui/actions/workflows/elixir.yml/badge.svg)

# AshA2ui

<!-- package-card:overview:start -->

Declare a screen for an Ash resource and serve it to any A2UI 1.0 renderer. Tables and forms run your Ash actions under your policies.

- **Status:** early. 0.1.0, git only, no release tag. APIs may change until v0.1.0 is tagged.
- **On the [spectrum](https://github.com/lukegalea/ash_enterprise/blob/main/docs/manifesto/08-models-observe-declarations-decide.md#the-spectrum):** a schema or a type. A surface is declared and verified. A spec that a model composes passes the same verifiers.
- **Where it fits:** [the domain map](https://github.com/lukegalea/ash_enterprise/blob/main/docs/DOMAIN-MAP.md).

<!-- package-card:overview:end -->

AshA2ui is an Ash extension that speaks [A2UI (Agent to UI)](https://github.com/a2ui-project/a2ui) **1.0**. You
describe what a surface shows in an `a2ui` block. It derives the rest from the resource (attributes, types, actions,
policies) and emits the message stream that an A2UI renderer draws. Client messages come back and run your Ash
actions with the actor and authorization. It speaks protocol 1.0 only, and its test suite validates its messages
against the 1.0 JSON Schemas vendored from the upstream specification at a pinned commit
([the wire contract](documentation/topics/a2ui-1-0.md)).

## The idea in thirty seconds

```elixir
defmodule MyApp.Support.Ticket do
  use Ash.Resource,
    domain: MyApp.Support,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshA2ui]

  attributes do
    uuid_primary_key :id
    attribute :subject, :string, public?: true, allow_nil?: false

    attribute :status, :atom,
      public?: true,
      constraints: [one_of: [:open, :closed]],
      default: :open

    create_timestamp :inserted_at, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end

  a2ui do
    surface_id "tickets"

    component :table do
      fields [:subject, :status, :inserted_at]
      read_action :read
      row_actions [:update, :destroy]
    end

    component :form do
      fields [:subject, :status]
      create_action :create
      update_action :update
    end

    field :inserted_at do
      label "Created"
      format :date
    end
  end
end
```

```elixir
messages = AshA2ui.Info.build_surface(MyApp.Support.Ticket, actor: current_user)
```

`messages` is one `createSurface` message, ready to send as JSON. In Phoenix, one module is the whole LiveView:

```elixir
defmodule MyAppWeb.TicketA2uiLive do
  use AshA2ui.LiveRenderer,
    ui: MyApp.Support.Ticket,
    actor_fn: & &1.assigns.current_user
end
```

To keep UI metadata out of a shared resource, or to give one resource several surfaces, put the block in a module
with `use AshA2ui.Standalone` and `for_resource`. [A tour of the DSL](documentation/topics/dsl-tour.md) covers
queries, row actions, several tables, relationships, layout and the admin catalog.

## When to use it

Use it when the description of a screen has to travel: to an agent canvas, to a client that is not LiveView, or to
several renderers. If you only want an admin panel inside one Phoenix app, a tool such as
[AshAdmin](https://hexdocs.pm/ash_admin) is less work. [What is AshA2ui?](documentation/topics/what-is-ash-a2ui.md)
says more about that boundary.

## Installation

It is not on Hex and has no release tag. Depend on the repository:

```elixir
def deps do
  [
    {:ash_a2ui, github: "lukegalea/ash_a2ui"},
    # optional, for the LiveView transport:
    {:phoenix_live_view, "~> 1.0"}
  ]
end
```

- **Elixir** 1.20 or later, and Ash 3.39 or later. No particular data layer or database is required.
- **`scoped_env`.** This package requires the `v0.3.0` tag. Some other packages require `v0.2.0`. If your app uses
  one of those too, add `{:scoped_env, github: "lukegalea/scoped_env", tag: "v0.3.0", override: true}`, as
  ash_enterprise does.
- **Formatter.** Add `:ash_a2ui` to `import_deps` and `Spark.Formatter` to `plugins` in `.formatter.exs`, or run
  `mix ash_a2ui.install` (it needs [igniter](https://hexdocs.pm/igniter)).
- **Renderer.** The browser needs `@a2ui/lit` and `@a2ui/web_core` builds that implement the specification text at
  the pinned commit. Release 0.15.0 does not. See
  [What the renderer must support](documentation/topics/a2ui-1-0.md#what-the-renderer-must-support).

The [Getting Started tutorial](documentation/tutorials/getting-started-with-ash-a2ui.md) does the router and
JavaScript wiring.

## Works with

<!-- package-card:works-with:start -->

| With | You get | How it arrives | Where they join |
|---|---|---|---|
| `phoenix_live_view` | A LiveView that draws a surface, routes its actions and refreshes it from PubSub. | optional dependency | [code](lib/ash_a2ui/live_renderer.ex) |
| `ash_state_machine` | A resource's state machine drawn on the canvas graph. | optional dependency | [code](lib/ash_a2ui/canvas/graph/builder.ex) |
| `ash_journeys` | A tour of a surface, built by the host from a journey and played in the browser. | joined by the host, or by the other package | [code](priv/js/ash_a2ui_tour.js) |
| `ash_judgments` | Screens for verdicts, band tables, certifications, calibration and facts. | joined by the host, or by the other package | [code](lib/ash_a2ui/standalone.ex) |
| `ash_operations` | Screens for webhook deliveries: table, detail and report. | joined by the host, or by the other package | [code](lib/ash_a2ui/standalone.ex) |
| `ash_ontology` | A screen over the generated description of your resources. | joined by the host, or by the other package | [code](lib/ash_a2ui/standalone.ex) |
| `kino_ash` | A surface shown in a Livebook notebook. | joined by the host, or by the other package | [code](lib/ash_a2ui/info.ex) |

<!-- package-card:works-with:end -->

## What it adds

<!-- package-card:surfaces:start -->

| Surface | Kind |
|---|---|
| [`a2ui` block and `AshA2ui.Standalone`](lib/ash_a2ui/standalone.ex) | DSL: tables, forms, fields, queries, actions |
| [`AshA2ui.Info.build_surface/2`](lib/ash_a2ui/info.ex) | function: the message list |
| [`AshA2ui.ActionHandler`](lib/ash_a2ui/action_handler.ex) | function: client messages into Ash actions |
| [`AshA2ui.LiveRenderer`](lib/ash_a2ui/live_renderer.ex) | LiveView transport |
| [`AshA2ui.Dynamic`](lib/ash_a2ui/dynamic.ex) | surfaces composed at run time from a JSON spec |
| [`priv/js`](priv/js/hooks.js) | hooks, catalogs, theme and tour player |
| [`mix ash_a2ui.*`](lib/mix/tasks/ash_a2ui.install.ex) | mix tasks: install and gettext |

<!-- package-card:surfaces:end -->

## See it working

<!-- package-card:journeys:start -->

- [Approve a waiting task](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/approve_a_waiting_task.md)
- [See why a control is breached](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/see_why_a_control_is_breached.md)
- [Check an agent's mission](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/check_an_agents_mission.md)
- [Work with the old system's people](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/work_with_the_old_systems_people.md)
- [Read an uncertain judgment](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/read_an_uncertain_judgment.md)
- [Acknowledge a policy](https://github.com/lukegalea/ash_enterprise/blob/main/docs/journeys/en/acknowledge_a_policy.md)

![A Job surface: a read-only View Job panel, a Create Job button, and a table of jobs with status, priority and row actions](priv/js/probe/screenshots/adoption_admin.png)

![An Event surface: a status filter, a month calendar with marked days, and a table of the selected day's events](priv/js/probe/screenshots/calendar_admin.png)

![An Appointment surface: record fields marked Not reviewed with page links, beside page 2 of a PDF with the matching text highlighted](priv/js/probe/screenshots/document_pane.png)

A worked example that CI runs: [`test/ash_a2ui_test.exs`](test/ash_a2ui_test.exs).

<!-- package-card:journeys:end -->

## What it does not do

<!-- package-card:limits:start -->

- It is not on Hex, and the Hex release waits for an `@a2ui` npm release. Until then you build the renderer from upstream source.
- It draws nothing by itself. The host supplies the actor, the JavaScript bundle with the renderer, and the styling.
- Under the admin catalog, sections, reports, nested forms, bulk actions, wizard steps and boards still use basic components.
- Nested forms do not edit join-row fields of a `many_to_many`, and do not nest recursively.
- There is no A2A or raw WebSocket transport.

<!-- package-card:limits:end -->

## Guides

- [Getting Started](documentation/tutorials/getting-started-with-ash-a2ui.md): from a resource to a live page.
- [A tour of the DSL and the transports](documentation/topics/dsl-tour.md): the common vocabulary, LiveView, plain
  JSON and agent usage rules.
- [What is AshA2ui?](documentation/topics/what-is-ash-a2ui.md): the concept and when it pays off.
- [The A2UI 1.0 wire contract](documentation/topics/a2ui-1-0.md): messages, feedback, catalogs, the renderer.
- [Rendering clients](documentation/topics/rendering-clients.md) and
  [theming](documentation/topics/theming.md): the hook contract and styling.
- [External transports](documentation/topics/external-transports.md): the designed, unbuilt A2A binding.
- [Actions and authorization](documentation/topics/actions-and-authorization.md),
  [bulk actions](documentation/topics/bulk-actions.md),
  [queries and pagination](documentation/topics/queries-and-pagination.md),
  [relationships](documentation/topics/relationships.md).
- [Multi-section surfaces](documentation/topics/multi-section-surfaces.md),
  [layout](documentation/topics/layout.md), [wizard steps](documentation/topics/wizard-steps.md),
  [contexts and details](documentation/topics/contexts-and-details.md).
- [Reports and exports](documentation/topics/reports-and-exports.md),
  [calendars](documentation/topics/calendars.md),
  [timelines and matrices](documentation/topics/timelines-and-matrices.md),
  [live diagrams](documentation/topics/live-diagrams.md),
  [document panes](documentation/topics/document-panes.md).
- [Agent-composed surfaces](documentation/topics/agent-composed-surfaces.md): runtime specs and the allowlist.
- [Tours](documentation/topics/tours.md) and [localization](documentation/topics/localization.md).
- [Data model conventions](documentation/topics/data-model-conventions.md) and the
  [DSL reference](documentation/dsls/DSL-AshA2ui.md).
- [Coverage and roadmap](documentation/topics/coverage-and-roadmap.md): tests per capability and what is not built.

## Contributing

Issues and pull requests are welcome at [github.com/lukegalea/ash_a2ui](https://github.com/lukegalea/ash_a2ui).
Run `bin/install-hooks` once per clone and keep `mix test` green: the vendored 1.0 JSON Schemas in
`priv/a2ui/v1_0/` are the executable spec. [Working on ash_a2ui](documentation/topics/development.md) lists the
checks, the JavaScript tests and probes, and when a change needs a decision record.

## Licence

MIT. See [LICENSE](LICENSE).
