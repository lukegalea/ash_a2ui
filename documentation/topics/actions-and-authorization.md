# Actions and Authorization

Everything a client can *see* or *do* through an AshA2ui surface goes through
ordinary Ash actions with your actor and `authorize?: true`. There is no
side channel: if a policy forbids it, the surface can't do it either.

## Reading: the `render_a2ui` generic action

Compiling a resource with the `AshA2ui` extension adds a generic action
`render_a2ui` (returning `{:array, :map}` — the surface message list) to the
resource — opt out with `add_render_action? false` in the `a2ui` section if
you don't want it. It wraps
`AshA2ui.Info.build_surface/2`, which means surface rendering:

- shows up in code interfaces like any other action,
- participates in tracing/observability,
- and, most importantly, runs **through the policy pipeline**.

`build_surface/2` and `build_data_model/2` accept `actor:` and `tenant:` and
load records via the component's `read_action` with `authorize?: true`.
Defaults, spelled out:

| Option | Default | Meaning |
|---|---|---|
| `actor:` | `nil` | No actor — policies evaluate against a nil actor |
| `tenant:` | `nil` | No tenant |
| `authorize?` | always `true` | Never bypassed by AshA2ui |

If your resource has no policies, `authorize?: true` is a no-op — **an
AshA2ui surface on a policy-less resource is not access-controlled** beyond
whatever authentication your transport applies (router pipelines,
`live_session` mounts). Don't mistake the correct default posture for
enforcement you haven't written.

## Writing: the `ashAction` call

Every server-handled control is an `ashAction` function call. The renderer
sends one renderer-to-agent message (a `callAgentFunction`), and
`AshA2ui.ActionHandler.handle/3` consumes it:

```elixir
AshA2ui.ActionHandler.handle(MyApp.UI.TicketUI, message, actor: current_user)
# => {:ok, messages} | {:error, messages}
```

For a `callAgentFunction` the reply ends with an `agentFunctionResponse`
carrying the call's `functionCallId`: the settled `/ui/feedback` map as its
`value` on success, or an `error` with `code` and `message`. See
[The A2UI 1.0 wire contract](a2ui-1-0.md#how-an-action-s-outcome-reaches-the-user).

The `action.name` vocabulary (for `ashAction`, `args.name`):

| `action.name` | Meaning | Maps to |
|---|---|---|
| `"submit_form"` | The form component was submitted | The form's `create_action` or `update_action` (with `recordId` → update, without → create) |
| `"invoke"` | A row action button was clicked (or a prompt Modal confirmed) | The named action in `row_actions` |
| `"act_effects"` | The dialog of an action with `effects` opened | No Ash write — the call is answered with what the action will do, and the surface is left as it was |
| `"prompt"` | A prompt Modal's trigger was clicked | No Ash write — pre-fills `/prompt/values/<action>` for the Modal inputs |
| `"start_create"` | The Create button was clicked | No Ash write — opens the task panel in create mode over a fresh `/form` |
| `"view_record"` | A row's View control was clicked | An authorized read — the record shows read-only in the panel (`/ui/panel/record`); `/form` is untouched |
| `"start_edit"` | A row's Edit control was clicked | An authorized read plus an update-authorization pre-flight — `/form` is populated and the panel opens in edit mode |
| `"cancel_record_task"` | The panel's Cancel was clicked | No Ash write — back to browse, `/form` and `/errors` reset |
| `"query"` | Query controls were applied | The table's `query` allowlist (see [Queries and Pagination](queries-and-pagination.md)) |
| `"bulk_invoke"` | A bulk toolbar button was clicked over a row selection | The named action in the table's `bulk_actions`, once per re-read selected record (see [Bulk Actions](bulk-actions.md)) |
| `"bulk_select"` | Select page / Clear was clicked | No Ash write — the table's rows are re-read and rewritten with `_selected` set |
| `"wizard_next"` / `"wizard_back"` | A stepped form's Next / Back was clicked | No Ash write — Next validates the reached steps through the form's action changeset (see [Wizard Steps](wizard-steps.md)) |
| `"open_surface"` | A basic-catalog reference link was clicked (surfaces built with `link_buttons: true`) | No Ash read or write — accepted only for a to-one link field whose resolved surface is the one sent (the record id is not checked; the opened surface authorizes its read); returns no messages, and the transport navigates (see [Relationships](relationships.md#rendering)) |

When the view declares no form/table action, the handler falls back to the
resource's **primary** create/update/read action — so minimal surfaces work
without spelling every action out.

Both result tuples carry valid server→client messages: on success, a data
refresh plus typed `/ui/feedback`; on failure, validation errors mapped onto
`/errors/<field>` paths and an `/ui/feedback` error (see
[Data Model Conventions](data-model-conventions.md)).

The error's message is a readable sentence, by Ash error class:

| Failure | `/errors/<field>` | `/ui/feedback` message |
|---|---|---|
| `Ash.Error.Forbidden` (or an error that is one as a class) | nothing (no policy details leak) | "You are not authorized to perform this action." |
| An error without a field someone wrote for the user (an Invalid-class error such as a change's `add_error`, a `via` function's string refusal) | nothing | the error's own message(s), as sentences |
| Any other error (a raw exception such as `RuntimeError`, a data-layer error, a Framework-class error) | nothing | "The action failed." — its text can carry row values, so it only goes to `Logger.error/1` |
| Field errors on fields the action shows an input for (a form's fields, an invoke's prompt fields) | each field's message | "Validation failed. Please review the field errors." |
| Field errors on fields the action shows no input for (an invoke without that prompt field, a form without an input for that field) | each field's message | "<Label>: <message>" per field |

Field-less messages and unshown field errors combine into one feedback
message when both occur.

## The task panel

Every surface with a `:form` component composes a **record task panel**: a
small state machine over the form buffer, with its state in the data model at
`/ui/intent` and `/ui/panel/*` (see
[Data Model Conventions](data-model-conventions.md)).

| Mode | Entered by | What shows |
|---|---|---|
| browse | the initial render, `cancel_record_task`, a successful `submit_form` | the panel is closed |
| create | `start_create` (the "Create <Resource>" button; only with a create action) | the editable form over a fresh `/form`, the create submit and Cancel |
| view | `view_record` (a row's View control) | the record **read-only** from `/ui/panel/record`; no submit, Cancel only. `/form` is never written |
| edit | `start_edit` (a row's Edit control; only with a declared `update_action`) | the editable form over the record's values, "Save changes" and Cancel |

`view_record` and `start_edit` read the record through the surface's read
action with the actor, and `start_edit` also pre-flights the update
authorization with `Ash.can?`, so the edit panel never opens on a write the
server would refuse. A failed `submit_form` keeps the mode, the panel and the
submitted values, with the field errors at `/errors/<field>`. Every outcome is
written to the typed `/ui/feedback`, whose message the status line just under
the panel shows.

A **related table** (a `:table` with its own `resource`, scoped by a context)
lists another resource's records, so it is read-only: it gets neither the
View/Edit controls nor the create button. A table with `select_context` gets a
"Select <context>" row button that makes the row's record the context's
selection, which fills the `:detail` components and related tables bound to it
(see [Contexts and Details](contexts-and-details.md)).

## Row actions with argument prompts (`prompt_fields`)

A row action that needs user input — "decline with a note" — declares its
prompt fields on an `action` entity:

```elixir
component :table do
  row_actions [:approve, :decline]
end

action :decline do
  label "Decline"                        # optional button text (row, bulk, prompt)
  prompt_fields [:notes]                 # must be args/accepts of :decline
  prompt_title "Decline referral"        # optional; defaults to the label
end
```

Every prompt field must be an **argument or accepted attribute** of the Ash
action (verified at compile time). The encoder then renders the action as a
basic-catalog `Modal` instead of a bare button:

- the row button becomes the Modal's `trigger` and dispatches the `"prompt"`
  action (`{"action": "decline", "recordId": {"@path": "id"}, "component":
  "table"}`); the server answers by pre-filling
  `/prompt/values/decline` (each field's current record value when it is a
  public attribute, `""` otherwise) and clearing `/errors`. The dialog is
  open and editable while that reply is on its way; the shipped hook keeps
  any field the person edits in the meantime (and its select label) and
  pre-fills only the others, so Confirm sends what the dialog shows,
- the Modal `content` is a Column with a title, one input per prompt
  field bound to `/prompt/values/decline/<field>`, a per-field error `Text`
  bound to `/errors/<field>`, and the confirm button, which reads as the act
  does (the action's `label`, else the humanized name),
- Confirm dispatches a regular `"invoke"` whose context carries
  `"values": {"@path": "/prompt/values/decline"}` alongside
  `"action"`/`"recordId"`.

Each prompt input is the widget a form field of that type gets: a
`ChoicePicker` over a relationship field (a `belongs_to` source attribute,
or a `field` entity's explicit `relationship`) with its options loaded as
the actor, exactly like a form select's, at `/options/<field>`; a
`ChoicePicker` over an enumerated argument or attribute (`Ash.Type.Enum` or
`one_of`); a `CheckBox`, a `DateTimeInput`; else a `TextField`. A
relationship field whose `field` entity declares `option_search` renders the
searchable-select composite (`row_action_<action>_prompt_select_<field>`):
search text and the picked label live at `/prompt/select/<action>/<field>`,
results at `/options/<field>`, and each result dispatches `option_select`
with `"prompt": "<action>"`, which re-reads the picked record as the actor and
writes its value to `/prompt/values/<action>/<field>` (never `/form`). The
`prompt` pre-fill writes the current value's label there too. A current
value the actor could not pick (unreadable, or outside a `prompt_options`
scope) is pre-filled as `""`, so the field shows no selection and submits
none.

Under the admin catalog the prompt is a dialog the dataGrid opens: the
action's `rowActions` entry carries `prompt` (`content` — a grid child
`Column` of the same inputs —, `title`, `confirmLabel` and the `open`
pre-fill envelope). The grid dispatches `open` when the row button is
clicked, shows the inputs, and dispatches the entry's own `invoke` envelope
on Confirm; the dialog stays open showing the error when the outcome is an
error, and closes on success.

Handler-side, the `invoke` context's `"values"` map is **filtered to the
declared `prompt_fields`** (nothing outside them ever reaches the
changeset), cast against the action's arguments/accepts, and passed as the
action params. Validation errors land on `/errors/<field>` as usual — they
render inside the open Modal. A success clears
`/prompt/values/<action>`. For actions *without* `prompt_fields`, `"values"`
is ignored entirely — the pre-Wave-4 empty-params behavior is unchanged.

Protocol notes: Modal open/close is client-side (the basic catalog
has no server-controlled open state), so the server cannot force the Modal
shut — the frozen contract is only the `prompt` pre-fill and the `invoke`
`"values"` map. The AshA2ui catalogs close it themselves: their Modal
(`<ash-a2ui-modal>`, in `ash_a2ui_catalog.js` and — so boards and other
basic-composed prompts behave alike there — in the admin catalog) watches
the outcome of an `invoke` dispatched from inside it and closes on
`/ui/feedback` kind `"success"`; an error keeps it open over the field
errors. A stock basic renderer closes it through its × button only.

Prompt inputs bind **absolute** `/prompt/...` paths because the catalog's `Action.context` values cannot nest objects; the shared state
is safe because only one Modal is open at a time.

### Acts that ask first

A `header_action` or an `act` of `pinned_acts` that `run`s an action with
`prompt_fields` asks for them as a row does (admin catalog 3.91). Nothing
is declared on the button: the fields are the `action` entity's.

```elixir
pinned_acts do
  context :visit
  label :name

  act :dismiss do
    run :dismiss                         # an update action with a `reason` argument
    visible :planned?
  end
end

action :dismiss do
  prompt_fields [:reason]
end
```

The button's entry carries the same `prompt` a `rowActions` entry does. Its
`open` envelope is the `"prompt"` call with the button's name, its
`"place"` (`"page_header"` or `"pinned_acts"`) and the record's id, and its
`confirm` is the button's own `"page_action"` envelope with `"values"`
bound to `/prompt/values/<action>`; the button's `action` carries no values.
The server reads the record through the act's context as the actor and
refuses both calls unless it is readable there and the act is offered on it
(`visible` and `Ash.can?/3`), pre-fills the prompt from it, and runs the
action with the values filtered and cast as an `invoke`'s. Only an act on a
context of the surface's resource asks; another runs with no input, as
before. The prompt is the confirmation, so the action declares neither
`confirm` nor `effects`.

### Per-row option scopes (`prompt_options`)

A relationship prompt field lists every option the actor can read. When
only some options apply to the row — a task delegated only to its
candidates — scope the field on the `action` entity:

```elixir
action :delegate do
  prompt_fields [:principal_id]

  prompt_options :principal_id do
    read_action :candidates_for_task   # a read action of the destination
    record_argument :task_id           # receives the row's primary key
  end
end
```

```elixir
# on the destination (Principal)
read :candidates_for_task do
  argument :task_id, :uuid, allow_nil?: false
  filter expr(exists(candidacies, task_id == ^arg(:task_id)))
end
```

The scope stays server-authoritative:

- The options are read as the actor (the surface's actor, tenant and
  `authorize?`) through `read_action`, with the row's primary key as
  `record_argument`. The row itself is first re-read through the surface's
  read action, with the action's `visible_when` enforced: a row the actor
  cannot read (or that the action does not apply to) gets no options.
- The client sends no filter — only the row's id, which the server
  re-reads. The field renders as the option-list composite
  (`row_action_<action>_prompt_select_<field>`) over
  `/prompt/options/<action>/<field>`, which the `prompt` pre-fill writes for
  the row (with the row's id at `/prompt/record/<action>`); its options are
  never inlined in the component tree or loaded surface-wide at
  `/options/<field>`. With `option_search` on the field, the composite also
  gets search controls; `option_search` searches within the scope and
  writes `/prompt/options/<action>/<field>`.
- Each result dispatches `option_select` with `"prompt"` and
  `"recordId": {"@path": "/prompt/record/<action>"}`; the server re-reads the
  row and the picked value through the scope before writing
  `/prompt/values/<action>/<field>`. `invoke` re-reads every picked value
  through the scope of the row it is invoked on, so a spoofed or stale
  value outside it fails on `/errors/<field>` ("is not one of the available
  options").
- A success resets the prompt's options and row with its values.
- Verified at compile time: the field is one of the action's
  `prompt_fields` and a relationship select, `read_action` is a read action
  of the relationship's destination, `record_argument` is one of its
  arguments, and it requires no other argument without a default (the
  scope read passes only `record_argument`).

An unscoped prompt over the same field (another action) keeps its full
list, and form selects are unaffected.

## Action labels (`label`)

A row action's button reads as its humanized name ("Confirm merge"). Set
`label` on its `action` entity for other text — no wrapper action needed:

```elixir
action :confirm_merge do
  label "Confirm match"
end
```

The label names the row button and the bulk toolbar button in both
compositions, the admin `rowActions` entry, the prompt heading (unless
`prompt_title` is set) and the bulk status line ("Confirm match: 3 of 3
selected records done."). It is a plain string with no markup or
interpolation, so translated text goes in as is. Like every DSL option it
is fixed when the UI module compiles.

## A button that refuses, removes or stops (`tone`)

```elixir
action :reject do
  label "Reject"
  tone :danger
end
```

Every button that runs the action is drawn red, in both renderers: red words, or a red face where the
button is a primary one. The label still has to say what it does, because a colour is not announced.

The tone asks nothing. To have the person confirm, declare `confirm :destructive`, which is red as well.
A destroy always asks. The two options are independent:

| | red | asks first |
| --- | --- | --- |
| `tone :danger` | yes | no |
| `confirm :destructive` | in the admin catalog | in the admin catalog |
| a destroy | in the admin catalog | in the admin catalog |

In a basic `Button` the tone is in the component's own metadata
(`@metadata.extensions.ash_a2ui.tone`). A client that does not know it draws the button in its variant.

## Conditional row actions (`visible_when`)

Per-row availability driven by record state:

```elixir
action :approve do
  visible_when status: :pending, deleted_at: nil
end
```

`visible_when` is a keyword list of conditions ANDed together — `nil` means
`is_nil`, a list means membership, anything else is equality — on **public
attributes or expression-backed public calculations** (values verified
castable at compile time). It is deliberately *not* a rules engine: anything
richer belongs in an Ash policy or a dedicated read action.

Two halves, with different guarantees:

- **Enforcement (mandatory):** on every `invoke` (and `prompt`) of a
  conditional action, the handler fetches the identified record (loading any
  condition calculations) and re-evaluates the conditions. A non-visible
  action is rejected with an `/ui/feedback` error before touching the write —
  regardless of what the client rendered.
- **Rendering (best-effort):** the basic catalog has no `visible`
  property or template conditionals, so visibility is server-computed data:
  each row gains `"_actions"` (the visible action names) and a
  `"_visible_<action>"` list (`[{"id": <record id>}]` or `[]`), and the
  action renders inside a `List` slot templated over that row-relative path
  — renderers that support nested templates show zero or one button per
  row. Renderers that don't can still consult `"_actions"`; either way the
  handler enforcement above is the authority. Under the admin catalog the
  action's `rowActions` entry names the same path (`"visiblePath":
  "_visible_<action>"`) and the dataGrid offers the action only on rows
  where it is non-empty.

Note `visible_when` is a UX affordance layered *inside* the `row_actions`
allowlist — it narrows when an allowlisted action applies, and Ash policies
remain the real authorization boundary.

## An action that cannot be run yet (`AshA2ui.Refusal`)

`visible_when` hides an action. One that is the reader's to run, and cannot be run yet, says why instead (admin catalog
3.74). The reasons come from the action itself:

```elixir
update :approve do
  validate {AshA2ui.Refusal, reasons: :approval_reasons}
end

calculations do
  # [] when nothing speaks against it, else ["The delivery is not confirmed.", ...]
  calculate :approval_reasons, {:array, :string}, MyApp.ApprovalReasons, public?: true
end
```

The action refuses while there is a reason, whoever runs it. Each surface that has the action in its `row_actions`, its
`page_header` or its `pinned_acts` reads the same calculation and needs no declaration. The button stays, is reached with
the keyboard, is announced as not available with its reasons, and only shows them when it is pressed.

Only an empty list lets the action run. `nil`, anything that is no list and a failure mean that it is not known, and
refuse it. Put `:withheld` in the place of a reason that the reader may not know. `AshA2ui.Refusal` has the rules for
fields that a policy hides, and
[ADR 0041](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0041-the-rule-that-refuses-an-act-says-why.md) the
reasons.

## What an action will do (`effects`)

An action can say what it will do to a record before it is confirmed (admin catalog 3.75):

```elixir
action :release do
  effects :release_effects
end

# on the resource: ["The carrier is told by mail.", ...], or [] when there is nothing more to say
calculate :release_effects, {:array, :string}, MyApp.ReleaseEffects, public?: true
```

Its row action, its `header_action` and its `act` of `pinned_acts` then open a dialog that asks, reads the calculation
for that record and shows the list. Only an empty list is shown as nothing more. `nil`, a failure, an answer that takes
longer than ten seconds and a calculation that a field policy hides are shown as not known, with the warning that the act
can have effects that are not shown. The reader can still confirm it then. `AshA2ui.Effects` has the rules.

The dialog does not refuse anything. What must not be done yet is for `AshA2ui.Refusal`.

## A key for an act

For people who decide on one record after another, an act can have a key:

```elixir
action :approve do
  key "v"          # on the row that has the focus
end

pinned_acts do
  context :invoice
  label :number

  act :send_back do
    run :send_back
    key "b"        # on the chosen record, wherever the focus is
  end
end
```

The key presses the button. What the button asks, shows or refuses is the same, and where there is no button there is no
key. Nothing happens while the person types or while a dialog is open. A key is one letter from a to z, and two acts of
a surface cannot have the same one. `a` opens the menu of a row's other actions, and anything with a modifier belongs to
the browser, the shell or a screen reader: those do not compile, and the message says why.

After its last row the page gets a button, "Keyboard shortcuts", that lists the keys. `?` opens the same list. In it a
person turns the keys off, for this browser, which somebody who speaks to their computer needs (WCAG 2.1.4).
`AshA2ui.Keys` has the rules. The basic catalog has no keys.

## `row_actions` is the allowlist

This is the load-bearing security property of the DSL:

```elixir
component :table do
  row_actions [:update, :archive]  # ← the ONLY actions "invoke" may call
end
```

`ActionHandler` rejects any `invoke` message naming an action outside the
declared `row_actions` — *before* touching Ash. (`submit_form` calls
carry no action name at all: the server always runs the view's declared
create/update action, so there is nothing for a client to redirect.)
A malicious client editing the message cannot reach `:destroy` if you didn't
declare it. Corollary: **declare `row_actions` explicitly and minimally**;
never expose an action through the surface just because it exists.

The declared actions are verified to exist (with compatible types) at compile
time, so the allowlist can't silently drift from the resource.

`bulk_actions` is a second allowlist with the same rule for `bulk_invoke`.
A bulk run never trusts the carried row ids: it re-reads them through the
table's read action and scope as the actor, and only the records that read
returns are passed to the action (see [Bulk Actions](bulk-actions.md)).

## Layering your authorization

Defense in depth, from outside in:

1. **Transport auth** — router pipelines / `live_session` `on_mount` decide
   who reaches the surface at all, and supply the actor
   (`actor_fn:` on `AshA2ui.LiveRenderer`, `conn.assigns` for JSON
   endpoints).
2. **The DSL allowlist** — `row_actions`, `bulk_actions` and the declared
   form actions bound what can be attempted.
3. **Ash policies** — decide whether *this* actor may perform the attempted
   action on *this* record, exactly as everywhere else in your app.

## Documented limitation: no field-level visibility

v0 field visibility is Ash's public/private attribute distinction plus the
static `hidden` field option — nothing actor-dependent. If two actors are
allowed to read the same records but should see *different fields*, AshA2ui
cannot express that yet: the surface's component tree and field list are the
same for every actor.

Workarounds today: define separate surfaces per audience in standalone UI
modules (`use AshA2ui.Standalone`, one module per audience) and choose which
to render in plain Elixir. First-class support arrives with the roadmap
context struct (`audience`-conditional surfaces) and field-visibility rules.

## What the browser shows while the act runs (`optimistic`)

```elixir
action :move_ticket do
  prompt_fields [:status]
  optimistic {:set, :status, from: :status}
  on_failure :restore
end
```

Catalog 3.86. The moment the row action dispatches, the browser writes an overlay into the call's
pending entry (`/ui/pending/<scope>`, a client-only path): `:remove` takes the row out of its list;
`{:set, field, from: prompt_field}` moves a copy of the row — carrying `field = value` — into the lane
whose section value is the typed value. The overlay is keyed by the call, so two rows' actions never
interfere. When the answer lands it replaces the overlay; when the call fails, `on_failure :restore`
drops it, the row returns, and the error is drawn beside the row.

The rules, verified at compile time:

* row actions only, and never on `confirm :destructive`, `tone :danger`, `prompt_fields` with
  `optimistic :remove`, or `via` actions — those are answered through a dialog or the host;
* `on_failure :restore` is required with `optimistic`;
* the `field` of a `{:set, ...}` is a public attribute or public calculation of the resource, and
  the `from:` field is one of the action's `prompt_fields`.

A renderer that ignores the overlay draws rows as the server last wrote them, as before.
