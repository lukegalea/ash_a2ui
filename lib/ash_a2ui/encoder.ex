defmodule AshA2ui.Encoder do
  @moduledoc """
  The A2UI 1.0 encoder: builds the agent-to-renderer messages of a surface
  (`encode_surface/3`, `encode_data_model/3`) and the other messages the
  library sends (`update_data_model/3`, `call_renderer_function/4`,
  `agent_function_response/2`).

  A surface is one inline `createSurface` message carrying the component
  tree and the initial data model. Components come from the 1.0 basic
  catalog (and, for a `catalog: :admin_v1` surface, the admin catalog).
  Tables are `List` + `Row` composition, since the basic catalog has no
  Table component. All keys are string camelCase, children are always id
  references, and data bindings are `{"@path": ...}` objects.

  ## Actions

  Every server-handled interaction is an `ashAction` function call
  (`ash_action/3`):

      "action": {"functionCall": {
        "@call": "ashAction",
        "catalogId": "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1",
        "args": {"name": "invoke", "sourceComponentId": "row_action_archive_button",
                 "context": {"action": "archive", "recordId": {"@path": "id"}}}
      }}

  The renderer resolves the context's bindings and sends the call to the
  agent as `callAgentFunction`; `AshA2ui.ActionHandler` answers it with an
  `agentFunctionResponse` once its data-model updates are out. Below, "event
  `x`" means an `ashAction` call whose `name` is `x`.

  Headings are Markdown `Text` (`"## Title"`), as the 1.0 basic catalog's
  Text has no heading variants; the levels named below (h1, h2, …) are the
  number of `#`s.

  ## Component tree

  The root is a `Column` with id `"root"`. Its children, in order (each only
  present when the corresponding DSL component is declared):

    * `surface_title` — `Text` (h1) with the declared `title`
    * `form_slot` — the record task panel (see "The task panel" below)
    * `status_text` — `Text` bound to `/ui/feedback/message`, the typed
      outcome of the last action (its kind sits alongside at
      `/ui/feedback/kind`) — near the top, so an outcome is on screen
      without scrolling
    * `context_<name>` — the pickers of declared contexts
    * then, per `:table` (in declaration order):
    * `table_heading` — `Text` (h2) with the humanized resource name (bound
      to `/query/tableLabel`, the selected preset's name for the table, when
      every preset of the query declares `table_label` and the query has a
      `default_preset`)
    * `query_controls` — only when the table declares a `query` with search,
      presets, filters or range filters (a query for sort and page size
      alone gets no controls): a `Row` of a
      search `TextField` (`query_search_input`, bound to `/query/search`,
      omitted when the query has no `search_fields`), a preset `ChoicePicker`
      (`query_preset_picker`, bound to `/query/preset`, only when the query
      declares presets — options are the preset names, preceded by an
      `"All"`/`""` option unless a `default_preset` is declared; with
      `preset_counts` each preset's label binds
      `/query/presetLabels/<preset>`, "Open (12)", or "Open" without a
      count), one
      `ChoicePicker` per declared filter not in `hidden_filters`
      (`query_filter_<name>`, bound to `/query/filters/<name>`, with an
      `"All"` option first) and a
      `query_apply_button` (event `query`, context
      `{"query": {"@path": "/query"}, "page": 1}` — the page-1 reset)
    * `create_button` — only when the view declares a create action and
      the table reads the surface's own resource: a primary `Button`
      dispatching `start_create`, labelled `"Create <Resource>"`
    * `records_list` — `List` whose children are a template
      `{"componentId": "record_row", "path": "/records"}`; `record_row` is a
      `Card` wrapping `record_row_content`, a `Row` of per-field labeled
      cells — each `table_cell_<field>_row` is a `Row` of a caption `Text`
      (`table_cell_<field>_label`, the humanized field name) and a value
      `Text` (`table_cell_<field>_value`, bound to the template-relative
      path `<field>`, `format: :date` rendered through `formatDate`; with
      the `link_buttons: true` option (set by `AshA2ui.LiveRenderer` when
      it can navigate) a to-one reference link wraps that Text in a
      borderless `Button`,
      `table_cell_<field>_value_link`, dispatching `open_surface` with
      `{"field", "surface", "recordId"}` bound to the row's
      `_links/<field>` — card rows and details do the same) —
      one `Button` per row action
      (`row_action_<action>_button`: event `invoke`, context
      `{"action": "<name>", "recordId": {"@path": "id"}}`), a
      `row_context_button` ("Select <context>", event `context_select`) on
      tables declaring `select_context`, and the task controls — only on
      surfaces with a `:form` component and only on tables over the
      surface's own resource (related tables are read-only): `view_button`
      (event `view_record`) and, with a declared `update_action`,
      `edit_button` (event `start_edit`), both with context
      `{"recordId": {"@path": "id"}, "component": "<table>"}`. Tables
      declaring a `row_layout` swap the card's content for a header +
      metadata-grid structure — see the Layout topic and
      `card_row_components/5`
    * `empty_state` — a zero-or-one `List` over the root `_empty_visible`
      sentinel rendering `empty_state_text` (bound to `_empty_message`,
      "No <resource> records yet.")

  ## Row-action prompts (prompt_fields)

  A row action whose `action` entity declares `prompt_fields` renders as a
  `Modal` (`row_action_<action>_modal`) instead of a bare button: the row
  slot holds the Modal, whose `trigger` is the usual
  `row_action_<action>_button` — now dispatching event `prompt` with context
  `{"action": "<name>", "recordId": {"@path": "id"}, "component": "<table>"}`
  so the server pre-fills `/prompt/values/<action>` — and whose `content` is
  `row_action_<action>_prompt`, a `Column` of a title `Text`, one input
  per prompt field (`row_action_<action>_prompt_input_<field>`, bound to
  the absolute `/prompt/values/<action>/<field>` path; template-relative
  paths cannot reach the shared prompt state), a per-field error `Text`
  (bound to `/errors/<field>`) and a confirm `Button`
  (`row_action_<action>_confirm_button`: event `invoke`, context carrying
  `"values": {"@path": "/prompt/values/<action>"}` alongside the usual
  `"action"`/`"recordId"`/`"component"`). Modal open/close is client-side
  (the protocol has no server-controlled open state); the server
  contract is only the `prompt` pre-fill and the `invoke` values.

  Each prompt input is the widget a form field of the same type gets
  (`AshA2ui.ResolvedView.t:prompt_field/0`): a `ChoicePicker` over a
  relationship (`belongs_to`) field's loaded options or an enumerated
  argument's choices, a `CheckBox`, a `DateTimeInput`, or a `TextField`. A
  relationship field with `option_search` renders the searchable-select
  composite instead (`row_action_<action>_prompt_select_<field>`): selected
  label and search text at `/prompt/select/<action>/<field>`, results at
  `/options/<field>`, each result dispatching `option_select` with
  `"prompt": "<action>"` so the server writes the picked value to
  `/prompt/values/<action>/<field>`. Values are cast and validated
  server-side against the action, as for any prompt.

  A relationship field scoped per row by the action's `prompt_options`
  renders the same composite without inlined options: its result `List`
  templates over `/prompt/options/<action>/<field>` (the `prompt` pre-fill
  writes the row's options there, read as the actor through the scope's
  read action), the search controls appear only with `option_search`, and
  its `option_select` (and `option_search`) context also carries
  `"recordId": {"@path": "/prompt/record/<action>"}` — the row the prompt
  is open on, which the server re-reads before evaluating the scope.

  The prompt Modal closes on its own after a successful confirm under the
  AshA2ui catalogs (`priv/js/ash_a2ui_catalog.js` and the admin catalog
  override the basic Modal); a stock basic renderer closes it through its
  × button only.

  Under the admin catalog the same inputs sit in a `Column`
  (`row_action<sfx>_<action>_prompt`, a child of the dataGrid) that the
  action's `rowActions` entry names in its `prompt` (`content`, `title`,
  `confirmLabel`, and the `open` pre-fill envelope); the grid renders it in
  a dialog and dispatches the entry's `invoke` envelope on confirm.

  A `header_action` or an `act` of `pinned_acts` whose `run` action
  declares `prompt_fields`, on a context of the surface's resource, carries
  the same `prompt` (admin catalog 3.91): its inputs are the `Column`
  `page_header_<act>_prompt` or `pinned_acts_<act>_prompt`, its `open`
  envelope is the `prompt` call with the button's name, its `place` and the
  record of its context, and its `confirm` is the button's own `page_action`
  envelope with `"values"` bound to `/prompt/values/<action>`. The button's
  `action` is unchanged. The basic catalog draws neither the header nor the
  bar, so neither prompt.

  ## Conditional row actions (visible_when)

  A row action whose `action` entity declares `visible_when` conditions is
  wrapped in `row_action_<action>_slot` — a `List` templated over the
  row-relative `_visible_<action>` path (`[%{"id" => id}]` when visible,
  `[]` when hidden, computed server-side; see `AshA2ui.Conditions`).
  Renderers supporting nested templates render zero or one button per row;
  rows also carry `"_actions"` (the visible action names) for renderers that
  don't. Rendering is best-effort — enforcement lives in
  `AshA2ui.ActionHandler`, which re-evaluates the conditions on every
  invoke.
    * `query_pagination` — only when the table declares a `query`: a
      zero-or-one `List` over `/query/_pagination_visible` (shown only when
      there is more than one page) rendering a `Row` of
      `query_prev_slot` / `query_page_text` (the result-range text, bound to
      `/query/_range_text`) / `query_next_slot`; each slot is a zero-or-one
      `List` over `/query/_previous_visible` / `/query/_next_visible`
      holding `query_prev_button` / `query_next_button`, which carry event
      `query` with context `{"query": {"@path": "/query"}, "pageDelta": -1 | 1}`
    * `action_result_panel` — `Column` wrapping `action_result_text`, a
      `Text` bound to `/ui/feedback/resultText` (the display text of
      map-returning generic action results; empty until an action produces
      one)

  ## The task panel

  `form_slot` is a zero-or-one `List` over `/ui/panel/visible` holding
  `form`, a `Card` whose `form_body` Column stacks `form_title` (h3, bound
  to `/ui/panel/title`), the read-only display `panel_view_slot` (over
  `/ui/panel/view_visible`; `panel_view_<field>` rows bound to
  `/ui/panel/record/<field>`), the editable `form_fields_slot` (over
  `/ui/panel/form_visible`), a `Divider` and the `form_footer` Column of
  `form_submit_slot` (over `/ui/panel/submit_visible`) and
  `form_cancel_button` (event `cancel_record_task`).

  `form_fields` holds `form_input_<field>` + `form_error_<field>` pairs.
  Inputs use the field's resolved widget (`TextField` / `CheckBox` /
  `ChoicePicker` / `DateTimeInput`), bind `value` to `/form/<field>`, and
  errors are `Text` (caption) bound to `/errors/<field>`. Relationship
  selects render as `ChoicePicker`s whose loaded options are emitted inline
  (the basic catalog's ChoicePicker takes a literal options array) and mirrored
  at `/options/<field>` in the data model. `form_submit_button` sends
  `submit_form` with context
  `{"values": {"@path": "/form"}, "recordId": {"@path": "/form/id"}}`; its
  label binds `/ui/panel/primary_label` ("Create <Resource>" /
  "Save changes"). The panel's modes and actions are documented on
  `AshA2ui.Experience`.

  ## Bulk actions

  A table declaring `bulk_actions` gains a `CheckBox`
  (`record_row<sfx>_selected`, bound to the row-relative `_selected` path)
  as the first child of its row (the card header under a `row_layout`), and
  a toolbar Row `bulk<sfx>_toolbar` right above `records_list<sfx>`: one
  `bulk<sfx>_<action>_button` per bulk action (event `bulk_invoke`, context
  `{"action", "component", "records": {"@path": <records path>}}` plus the
  usual query/contexts bindings), then `bulk<sfx>_select_page_button` and
  `bulk<sfx>_clear_button` (event `bulk_select` with `"selected"` true /
  false). Its rows carry `"_selected": false` and the data model a
  `"bulk"` entry per such table (see `AshA2ui.Bulk`). Under the admin
  catalog such a table stays basic-composed, unless it declares
  `bulk_selection :grid`: then it is the dataGrid it would be without them,
  with `"bulkSelect": {"path", "label"}` (catalog 3.84) in place of the
  CheckBoxes, under the same toolbar. Tables without bulk actions are
  unchanged.

  ## Data model

  The reserved-path value shape (see `topics/data-model-conventions`):

      %{
        "records" => [%{"id" => ..., "<field>" => ...}, ...],
        "form" => %{},
        "errors" => %{},
        "options" => %{"<field>" => [%{"label" => ..., "value" => ...}]},
        "ui" => %{
          "intent" => "browse",
          "panel" => %{"visible" => [], "mode" => nil, ...},
          "feedback" => %{"kind" => "", "message" => "", "code" => "",
                          "functionCallId" => "", "result" => %{}, "resultText" => ""}
        },
        "_empty_visible" => [%{"id" => "on"}],
        "_empty_message" => "No <resource> records yet."
      }

  The `/ui` task state, the empty-state sentinels and the `/query`
  pagination sentinels are described on `AshA2ui.Experience`.

  Surfaces with prompt-enabled row actions additionally carry `"prompt"` —
  `%{"values" => %{"<action>" => %{"<field>" => ""}}}`, plus `"select" =>
  %{"<action>" => %{"<field>" => %{"search" => "", "label" => ""}}}` when a
  prompt field is a searchable or per-row scoped relationship select, and
  `"options" => %{"<action>" => %{"<field>" => []}}` with `"record" =>
  %{"<action>" => ""}` when one is scoped (`prompt_options`) — and rows of tables
  with `visible_when` row actions gain the `"_actions"` /
  `"_visible_<action>"` keys (see the sections above).

  A field with declared choices serializes as its label; the row also carries
  the value at the reserved `"_values"` key (`%{"<field>" => value}`, only for
  rewritten fields, absent when there are none).

  `source` table columns serialize by walking the loaded relationship path
  (`[:user, :email]` -> `record.user.email`); a nil or unloaded relationship
  serializes to `""`.

  Query-enabled surfaces additionally carry `"query"` — the `/query` state
  shape documented on `AshA2ui.QueryRunner` — and their `submit_form`/`invoke`
  contexts include `"query": {"@path": "/query"}` so success refreshes respect
  the renderer's active search/filters/sort/page.

  Record values are JSON-safe: dates/datetimes via `to_iso8601`, decimals and
  atoms via `to_string`; enum values in table rows read as their labels.

  ## Wizard steps

  A form declaring `step` entities replaces its field children with the
  `form_wizard` subtree and carries `/ui/wizard` in the data model; see
  `AshA2ui.Wizard`. Forms without steps are unchanged.
  """

  alias Ash.Resource.Info, as: ResourceInfo
  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.Chart
  alias AshA2ui.Experience
  alias AshA2ui.L10n
  alias AshA2ui.Label
  alias AshA2ui.ResolvedView
  alias AshA2ui.World

  @version "1.0"
  @basic_catalog_id "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"
  @ash_catalog_id "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1"

  # The admin catalog's own components (priv/a2ui/admin_v1/catalog.json).
  # Every other component the encoder emits is a basic-catalog component.
  @admin_components ~w(actionBar alertBanner calendarView chart chosenRecord confirmDialog dataGrid diffView documentPane documentViewer editableDocument emptyState entityPage fieldDisplay fileUpload filterPicker flowProgress formSection graphView liveDiagram logTail matrixGrid pagination pinnedActs presetTabs receiptDrawer recordPanel saveBar shortcutSheet splitView statusBanner stepBar timeScrubber treeView worldPicker)

  @numeric_types [Ash.Type.Integer, Ash.Type.Decimal, Ash.Type.Float]

  ## The wire contract

  @doc ~S(The A2UI protocol version every message carries: `"1.0"`.)
  @spec version() :: String.t()
  def version, do: @version

  @doc "The catalog id of the A2UI 1.0 basic catalog."
  @spec basic_catalog_id() :: String.t()
  def basic_catalog_id, do: @basic_catalog_id

  @doc """
  The catalog id of ash_a2ui's own function catalog
  (`priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json`): `ashAction`, which a
  renderer sends to the agent as `callAgentFunction`, and `downloadFile`,
  which the agent asks the renderer to run with `callRendererFunction`.
  """
  @spec ash_catalog_id() :: String.t()
  def ash_catalog_id, do: @ash_catalog_id

  @doc """
  Encodes the surface: one inline `createSurface` message carrying the
  component tree and the initial data model, so the surface paints once.

  The surface's `catalogId` is the basic catalog, or the admin catalog for
  a surface built with `catalog: :admin_v1`. Components from another
  catalog carry `@catalogId` (see `with_catalog/2`).
  """
  @spec encode_surface(ResolvedView.t(), [map] | map, keyword) :: [map]
  def encode_surface(resolved_view, records, opts) do
    catalog_id = surface_catalog_id(resolved_view)

    components =
      resolved_view
      |> with_openable_links(opts)
      |> with_diagram_sources(opts)
      |> components(select_options(resolved_view, opts))
      |> without_header(opts)
      |> Enum.map(&with_catalog(&1, catalog_id))
      |> AshA2ui.ComponentId.put()

    [
      %{
        "version" => @version,
        "createSurface" => %{
          "surfaceId" => resolved_view.surface_id,
          "catalogId" => catalog_id,
          "components" => components,
          "dataModel" => data_model(resolved_view, records, opts)
        }
      }
    ]
  end

  # `header: false`: the page around the surface already owns its heading
  # (a host layout with its own <h1>), so the surface leaves its own out
  # instead of rendering a second one. Basic: the `surface_title` Text and
  # its root child go. Admin: the entityPage keeps its title (still the
  # page's name for the payload) and carries `headerVisible: false`, so the
  # renderer skips its header (title and description). Default: unchanged.
  defp without_header(components, opts) do
    if Keyword.get(opts, :header, true) == false do
      components
      |> Enum.reject(&(&1["id"] == "surface_title"))
      |> Enum.map(fn
        %{"component" => "entityPage"} = page ->
          Map.put(page, "headerVisible", false)

        %{"id" => "root", "children" => children} = root when is_list(children) ->
          %{root | "children" => List.delete(children, "surface_title")}

        component ->
          component
      end)
    else
      components
    end
  end

  # The admin catalog (`catalog: :admin_v1`) surfaces declare their own
  # catalog id; everything else is the basic catalog.
  defp surface_catalog_id(view) do
    if Experience.admin?(view), do: Experience.admin_catalog_id(), else: @basic_catalog_id
  end

  @doc """
  Encodes a data-only refresh: one `updateDataModel` message, usable for
  PubSub-driven refresh pushes.

  By default it replaces the whole data model (`path: "/"`) with the full
  reserved-path value shape, resetting `form`, `errors` and `ui`. Pass
  `scope: :records` to replace only `/records`, which keeps in-flight form
  state on the renderer.
  """
  @spec encode_data_model(ResolvedView.t(), [map] | map, keyword) :: map
  def encode_data_model(resolved_view, records, opts) do
    case Keyword.get(opts, :scope, :full) do
      :records ->
        update_data_model(
          resolved_view.surface_id,
          "/records",
          %{"records" => records_value(resolved_view, records, opts)}
          |> without_places(resolved_view)
          |> Map.fetch!("records")
        )

      :full ->
        update_data_model(resolved_view.surface_id, "/", data_model(resolved_view, records, opts))
    end
  end

  @doc """
  One `updateDataModel` message writing `value` at `path` (a JSON Pointer;
  `"/"` is the whole data model). `value` is always sent: `nil` deletes the
  key at `path`.
  """
  @spec update_data_model(String.t(), String.t(), term) :: map
  def update_data_model(surface_id, path, value) when is_binary(surface_id) and is_binary(path) do
    %{
      "version" => @version,
      "updateDataModel" => %{"surfaceId" => surface_id, "path" => path, "value" => value}
    }
  end

  @doc """
  A `callRendererFunction` message asking the renderer to run the catalog
  function `name` with `args` against `surface_id`'s data model, under a
  fresh `functionCallId`. The renderer answers with a
  `rendererFunctionResponse` carrying the same id.

  Options:

    * `:catalog_id` — the catalog declaring the function. Defaults to
      `ash_catalog_id/0` (`downloadFile`).
    * `:function_call_id` — overrides the generated id.

  Only a function its catalog lets the agent call (`allowedCallers`
  `agentOnly` or `rendererOrAgent`) may be sent this way. Anything that can
  be said as data (status, errors, selection) belongs in `updateDataModel`
  instead: a function call is imperative and invisible to the data model.
  """
  @spec call_renderer_function(String.t(), String.t(), map, keyword) :: map
  def call_renderer_function(surface_id, name, args, opts \\ [])
      when is_binary(surface_id) and is_binary(name) and is_map(args) do
    %{
      "version" => @version,
      "callRendererFunction" => %{
        "surfaceId" => surface_id,
        "functionCallId" => Keyword.get_lazy(opts, :function_call_id, &function_call_id/0),
        "callFunction" => %{
          "@call" => name,
          "catalogId" => Keyword.get(opts, :catalog_id, @ash_catalog_id),
          "args" => args
        }
      }
    }
  end

  defp function_call_id do
    "fc_" <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)
  end

  @doc """
  An `agentFunctionResponse` answering the renderer's `callAgentFunction`
  `function_call_id`: `{:ok, value}` returns `value`, `{:error, code,
  message}` the error object.
  """
  @spec agent_function_response(String.t(), {:ok, term} | {:error, String.t(), String.t()}) ::
          map
  def agent_function_response(function_call_id, {:ok, value}) when is_binary(function_call_id) do
    %{
      "version" => @version,
      "agentFunctionResponse" => %{"functionCallId" => function_call_id, "value" => value}
    }
  end

  def agent_function_response(function_call_id, {:error, code, message})
      when is_binary(function_call_id) and is_binary(code) and is_binary(message) do
    %{
      "version" => @version,
      "agentFunctionResponse" => %{
        "functionCallId" => function_call_id,
        "error" => %{"code" => code, "message" => message}
      }
    }
  end

  @doc """
  The `Action` of every server-handled interaction: a function call to
  `ashAction` in the ash_a2ui catalog. The renderer sends it to the agent as
  `callAgentFunction`, and `AshA2ui.ActionHandler` answers it with an
  `agentFunctionResponse` after its data-model updates.

  `name` and `context` are the action name and its context (literals and
  `{"@path" => ...}` bindings the renderer resolves before sending);
  `source_component_id` is the id of the component the action sits on.
  """
  @spec ash_action(String.t(), map, String.t()) :: map
  def ash_action(name, context, source_component_id)
      when is_binary(name) and is_map(context) and is_binary(source_component_id) do
    %{
      "functionCall" => %{
        "@call" => "ashAction",
        "catalogId" => @ash_catalog_id,
        "args" => %{
          "name" => name,
          "sourceComponentId" => source_component_id,
          "context" => context
        }
      }
    }
  end

  @doc """
  A basic catalog `Button` drawn in a tone (an `action`'s `tone`), carried as
  component metadata:

      "@metadata" => %{"extensions" => %{"ash_a2ui" => %{"tone" => "danger"}}}

  The basic catalog's schema is the specification's, so the tone is not a
  property or a variant of it: the specification gives every component
  `@metadata.extensions` for a vendor's own. The ash_a2ui renderer reads it;
  any other draws the button in its `variant`, with the same label and
  action. A button without a tone is returned unchanged.
  """
  @spec put_button_tone(map, :danger | nil) :: map
  def put_button_tone(button, nil), do: button

  def put_button_tone(button, tone) do
    Map.put(button, "@metadata", %{
      "extensions" => %{"ash_a2ui" => %{"tone" => to_string(tone)}}
    })
  end

  @doc """
  Qualifies `component` for a surface whose default catalog is
  `surface_catalog_id`.

  A component's catalog is the `@catalogId` it already names, else the
  catalog declaring its kind on that surface: the admin catalog for the
  admin components, and on an admin surface also for the basic kinds the
  admin catalog renders itself (`AshA2ui.Experience.admin_basic_kinds/0`);
  the basic catalog for everything else. A component from the surface's own
  catalog carries no `@catalogId`; one from another catalog (a `Text` on an
  admin surface) names it.

  A function call that names no catalog resolves against the surface's
  default, so it gets the catalog of its function when that is not the
  surface's: `openSurface` is the admin catalog's; inside an admin-catalog
  component every other call is the basic catalog's (`formatString`,
  `formatDate`, a check's `required`), since the admin catalog declares no
  other function; inside a component of another catalog a call is that
  catalog's. A call that already names a catalog (`ashAction`) and the
  system functions (`@index`) are left as they are.
  """
  @spec with_catalog(map, String.t()) :: map
  def with_catalog(%{"component" => kind} = component, surface_catalog_id) do
    catalog_id = component["@catalogId"] || component_catalog_id(kind, surface_catalog_id)
    scope = {catalog_id, surface_catalog_id}
    component = Map.new(component, fn {key, value} -> {key, qualify_calls(value, scope)} end)

    if catalog_id == surface_catalog_id,
      do: Map.delete(component, "@catalogId"),
      else: Map.put(component, "@catalogId", catalog_id)
  end

  defp component_catalog_id(kind, _surface_catalog_id) when kind in @admin_components,
    do: Experience.admin_catalog_id()

  defp component_catalog_id(kind, surface_catalog_id) do
    if surface_catalog_id == Experience.admin_catalog_id() and
         kind in Experience.admin_basic_kinds(),
       do: surface_catalog_id,
       else: @basic_catalog_id
  end

  # `scope` is {the component's catalog, the surface's catalog}. System
  # functions (`@index`) belong to no catalog.
  defp qualify_calls(%{"@call" => "@" <> _} = call, _scope), do: call

  defp qualify_calls(
         %{"@call" => name} = call,
         {component_catalog_id, surface_catalog_id} = scope
       ) do
    call = Map.new(call, fn {key, value} -> {key, qualify_calls(value, scope)} end)

    case function_catalog_id(name, component_catalog_id) do
      ^surface_catalog_id -> call
      catalog_id -> Map.put_new(call, "catalogId", catalog_id)
    end
  end

  defp qualify_calls(%{} = map, scope),
    do: Map.new(map, fn {key, value} -> {key, qualify_calls(value, scope)} end)

  defp qualify_calls(list, scope) when is_list(list),
    do: Enum.map(list, &qualify_calls(&1, scope))

  defp qualify_calls(other, _scope), do: other

  # The catalog declaring a function called from a component of
  # `component_catalog_id`.
  defp function_catalog_id("openSurface", _component_catalog_id),
    do: Experience.admin_catalog_id()

  defp function_catalog_id(_name, component_catalog_id) do
    if component_catalog_id == Experience.admin_catalog_id(),
      do: @basic_catalog_id,
      else: component_catalog_id
  end

  @doc """
  The `text` of a level-`level` heading `Text`: the 1.0 basic catalog's
  Text has no heading variants and renders its text as Markdown, so a
  literal heading is `"## Title"` and a bound one interpolates its path
  through `formatString` (`"## ${/path}"`). A function-call text (a
  formatted date) stays as it is.
  """
  @spec heading(1..6, String.t() | map) :: String.t() | map
  def heading(level, text) when is_binary(text),
    do: String.duplicate("#", level) <> " " <> text

  def heading(_level, %{"@call" => _} = call), do: call

  def heading(level, %{"@path" => path}) do
    %{
      "@call" => "formatString",
      "args" => %{"value" => String.duplicate("#", level) <> " ${" <> path <> "}"}
    }
  end

  # The full data model: the reserved-path value shape.
  defp data_model(view, records, opts) do
    %{
      "records" => records_value(view, records, opts),
      "form" => ResolvedView.initial_form(view),
      "errors" => %{},
      "options" => options_data(view, opts),
      "ui" => %{}
    }
    |> put_query_state(view, opts)
    |> put_prompt_state(view)
    |> put_select_state(view)
    |> put_context_data(view, opts)
    |> put_world_state(view)
    |> put_report_state(view)
    |> put_chart_state(view)
    |> put_export_state(view)
    |> put_bulk_state(view)
    |> put_experience_state(view, opts)
    |> put_context_form_state(opts)
    |> put_lane_totals(view, opts)
    |> put_matrix_data(view)
    |> put_wizard_state(view)
    |> put_diagram_state(view, opts)
    |> put_tape_state(view, opts)
    |> put_receipt_state(view, opts)
    |> put_log_tail_state(view, opts)
    |> put_tree_state(view, opts)
    |> put_diff_state(view, opts)
    |> put_graph_state(view, opts)
    |> put_document_state(view, opts)
    |> put_editable_document_state(view, opts)
    |> put_page_values(view, opts)
    |> put_selected_rows(view)
    |> put_flow_state(view, opts)
  end

  # What the surface says of a world that is not the live one (AshA2ui.World).
  defp put_world_state(model, view) do
    if World.Notice.shown?(view),
      do: Map.put(model, "world", World.Notice.state(view)),
      else: model
  end

  # Catalog 3.23: the flow's steps at /flow, their states read from the
  # host page's values (`:page`), which a step's `skip_when_page` names.
  defp put_flow_state(model, %{flow_progress: nil}, _opts), do: model

  defp put_flow_state(model, %{flow_progress: flow} = view, opts) do
    Map.put(model, "flow", AshA2ui.FlowProgress.value(flow, page_values(opts[:page]), view.l10n))
  end

  # Catalog 3.4: each document pane's own state at /ui/documents/<name>,
  # shown where the `:document_state` option (the address) says so; 3.94:
  # where it says nothing, shown when the record the data model carries
  # opens it by default (`shown_when`).
  defp put_document_state(value, %{document_panes: []}, _opts), do: value

  defp put_document_state(value, view, opts) do
    put_in(
      value,
      ["ui", "documents"],
      AshA2ui.DocumentPane.ui_state(
        view,
        Keyword.get(opts, :document_state),
        Map.get(value, "detail")
      )
    )
  end

  # Catalog 3.5: the host page's values (`:page`, string keys and values) at
  # `/page`, which a page header's breadcrumb reads. A surface with a page
  # header always carries the key, empty when the host passes nothing.
  # 3.29: so does a flow's back link that reads its address from there;
  # 3.34: and a description that binds a page value (3.45: or picks its
  # text by one); 3.36: and an editable
  # document's secondary action that reads its address or its words from
  # there; 3.37: and a step bar whose links read their address from there;
  # 3.40: and an editable document's next step that reads its address there.
  defp put_page_values(model, view, opts) do
    reader =
      view.page_header || back_link_page(view.flow_progress) ||
        AshA2ui.Description.page?(view.description) || document_page_reader(view) ||
        AshA2ui.StepBar.page?(view.step_bar)

    case {opts[:page], reader} do
      {nil, falsy} when falsy in [nil, false] -> model
      {page, _reader} -> Map.put(model, "page", page_values(page))
    end
  end

  defp back_link_page(%{placement: :top_bar, back_link: %{page: page}}), do: page
  defp back_link_page(_flow), do: nil

  # An editable document whose secondary action reads its address or its
  # words from the page (3.31, 3.36), or whose next step reads its address
  # from there (3.40).
  defp document_page_reader(view) do
    Enum.find(view.editable_documents, fn document ->
      match?(%{label_page: label_page} when not is_nil(label_page), document.secondary_action) or
        Enum.any?([document.secondary_action, document.next_step], &(&1 && &1.page))
    end)
  end

  @doc false
  # The host page's values as the wire carries them: string keys, and
  # values as text (`nil` left out).
  @spec page_values(map | keyword | nil) :: %{String.t() => String.t()}
  def page_values(nil), do: %{}

  def page_values(page) do
    for {key, value} <- page, not is_nil(value), into: %{}, do: {to_string(key), to_string(value)}
  end

  # The value at "/records": on single-table surfaces the serialized row
  # list (records arrive as a list); on multi-table surfaces an object keyed
  # by table component name (records arrive as %{table_name => [record]},
  # see AshA2ui.Info) — every declared table gets a key, missing ones [].
  defp records_value(view, records, opts) do
    if ResolvedView.multi_table?(view) do
      unless is_map(records) do
        raise ArgumentError,
              "multi-table surfaces expect records as a map keyed by table component " <>
                "name (%{table_name => [record]}), got: #{inspect(records)}"
      end

      Map.new(view.tables, fn table ->
        rows = Map.get(records, table.name, [])
        links = table_links(view, table, opts)
        {to_string(table.name), Enum.map(rows, &serialize_record(view, table, &1, links))}
      end)
    else
      table = List.first(view.tables)
      links = table_links(view, table, opts)
      Enum.map(records, &serialize_record(view, table, &1, links))
    end
  end

  # The per-render link context of a table's linked fields (nil without
  # any — rows then carry no "_links" key).
  defp table_links(_view, nil, _opts), do: nil

  defp table_links(view, table, opts),
    do: AshA2ui.Links.context(table.resource, view.fields, table.component.fields, opts)

  # Basic-catalog reference links: which to-one link fields (`link
  # :relationship` / `link {surface, id_path}`) of each table and detail
  # resolve to a surface for this render's actor — the
  # `AshA2ui.LinkResolver`'s per-field answer, the same one the row data's
  # `_links` come from. Each table/detail scope carries its set under
  # `:openable_links` for the component pass only (the data model is
  # encoded from the unannotated view). A vetoed field keeps its plain value
  # Text; `links` (to-many) fields stay plain text in the basic catalog.
  # Opt-in (`link_buttons: true`): a Button only helps when the transport
  # navigates on an accepted "open_surface", so without the option every
  # value stays plain Text, as before link Buttons existed.
  defp with_openable_links(view, opts) do
    # A `row_opens` table navigates by declaration: its links are openable
    # even without the `link_buttons` opt-in, or the click has nowhere to go.
    if Keyword.get(opts, :link_buttons, false) == true or
         Enum.any?(view.tables, &(&1.component.row_opens != nil)) do
      annotate_openable_links(view, opts)
    else
      view
    end
  end

  defp annotate_openable_links(view, opts) do
    tables =
      Enum.map(view.tables, fn table ->
        Map.put(
          table,
          :openable_links,
          openable_links(view, table.resource, table.component.fields, opts)
        )
      end)

    details =
      Enum.map(view.details, fn detail ->
        resource = view.contexts[detail.context].resource
        Map.put(detail, :openable_links, openable_links(view, resource, detail.fields, opts))
      end)

    %{view | tables: tables, details: details}
  end

  defp openable_links(view, resource, fields, opts) do
    case AshA2ui.Links.context(resource, view.fields, fields, opts) do
      %{specs: specs} ->
        for %{field: field, surface: surface, cardinality: cardinality} <- specs,
            is_binary(surface) and cardinality in [:one, :path],
            into: MapSet.new(),
            do: field

      nil ->
        MapSet.new()
    end
  end

  # The component pass needs each diagram's mermaid source (a static
  # prop) and the link-button switch; AshA2ui.Info loaded the sources once
  # under `:diagram_values` (direct encoder calls render an empty source).
  defp with_diagram_sources(%{diagrams: []} = view, _opts), do: view

  defp with_diagram_sources(view, opts) do
    loaded = Keyword.get(opts, :diagram_values) || %{}
    link_buttons? = Keyword.get(opts, :link_buttons, false) == true

    diagrams =
      Enum.map(view.diagrams, fn diagram ->
        %{
          diagram
          | rendered_source: get_in(loaded, [diagram.name, :source]) || "",
            link_buttons?: link_buttons?
        }
      end)

    %{view | diagrams: diagrams}
  end

  # The reserved /tape state (see AshA2ui.Tape), only on surfaces with a
  # tape. Read by AshA2ui.Info; an encoder called without it says that the
  # tape was not read.
  defp put_tape_state(value, %{tapes: []}, _opts), do: value

  defp put_tape_state(value, view, opts) do
    loaded = Keyword.get(opts, :tape_values) || %{}

    state =
      Map.new(view.tapes, fn tape ->
        {to_string(tape.name), loaded[tape.name] || AshA2ui.Tape.unread(tape, view.l10n)}
      end)

    Map.put(value, "tape", state)
  end

  # The reserved /log_tail state (see AshA2ui.LogTail), only on surfaces with
  # a log tail. Read by AshA2ui.Info; an encoder called without it says that
  # the log was not read.
  defp put_log_tail_state(value, %{log_tails: []}, _opts), do: value

  defp put_log_tail_state(value, view, opts) do
    loaded = Keyword.get(opts, :log_tail_values) || %{}

    state =
      Map.new(view.log_tails, fn tail ->
        {to_string(tail.name), loaded[tail.name] || AshA2ui.LogTail.unread(tail, view)}
      end)

    Map.put(value, "log_tail", state)
  end

  # The reserved /tree state (see AshA2ui.Tree), only on surfaces with a tree.
  # Read by AshA2ui.Info; an encoder called without it says that the tree was
  # not read.
  defp put_tree_state(value, %{trees: []}, _opts), do: value

  defp put_tree_state(value, view, opts) do
    loaded = Keyword.get(opts, :tree_values) || %{}

    state =
      Map.new(view.trees, fn tree ->
        {to_string(tree.name), loaded[tree.name] || AshA2ui.Tree.unread(view.l10n)}
      end)

    Map.put(value, "tree", state)
  end

  # The reserved /diff state (see AshA2ui.Diff), only on surfaces with a
  # comparison. Read by AshA2ui.Info; an encoder called without it says that nothing
  # could be compared.
  defp put_diff_state(value, %{diffs: []}, _opts), do: value

  defp put_diff_state(value, view, opts) do
    loaded = Keyword.get(opts, :diff_values) || %{}

    state =
      Map.new(view.diffs, fn diff ->
        {to_string(diff.name), loaded[diff.name] || AshA2ui.Diff.unread(view.l10n)}
      end)

    Map.put(value, "diff", state)
  end

  # The reserved /graph state (see AshA2ui.Graph), only on surfaces with a graph.
  # Read by AshA2ui.Info; an encoder called without it says that it could not be read.
  defp put_graph_state(value, %{graphs: []}, _opts), do: value

  defp put_graph_state(value, view, opts) do
    loaded = Keyword.get(opts, :graph_values) || %{}

    state =
      Map.new(view.graphs, fn graph ->
        {to_string(graph.name), loaded[graph.name] || AshA2ui.Graph.unread(view.l10n)}
      end)

    Map.put(value, "graph", state)
  end

  # The reserved /receipt state (see AshA2ui.Receipt), only on surfaces with a
  # receipt. Read by AshA2ui.Info; an encoder called without it says that the
  # receipt was not read.
  defp put_receipt_state(value, %{receipts: []}, _opts), do: value

  defp put_receipt_state(value, view, opts) do
    loaded = Keyword.get(opts, :receipt_values) || %{}

    state =
      Map.new(view.receipts, fn receipt ->
        {to_string(receipt.name), loaded[receipt.name] || AshA2ui.Receipt.unread(view.l10n)}
      end)

    Map.put(value, "receipt", state)
  end

  # The reserved /diagram state: each diagram's markers and node list (see
  # AshA2ui.Diagram). Omitted entirely on surfaces without diagrams (frozen
  # shape unchanged).
  defp put_diagram_state(value, %{diagrams: []}, _opts), do: value

  defp put_diagram_state(value, view, opts) do
    loaded = Keyword.get(opts, :diagram_values) || %{}

    state =
      Map.new(view.diagrams, fn diagram ->
        {to_string(diagram.name),
         get_in(loaded, [diagram.name, :state]) || AshA2ui.Diagram.empty_state()}
      end)

    Map.put(value, "diagram", state)
  end

  # Relationship prompt fields render their loaded option list inline (the
  # basic ChoicePicker takes literal options only), so the component pass
  # carries each one's list on the prompt field.
  defp put_prompt_options(view, options) do
    prompts =
      Map.new(view.prompts, fn {action, fields} ->
        {action,
         Enum.map(fields, fn
           %{widget: :select, name: name} = field ->
             Map.put(field, :options, Map.get(options, name, []))

           field ->
             field
         end)}
      end)

    %{view | prompts: prompts}
  end

  # --- select options ---

  # Options for relationship selects and pick_existing nested forms are
  # loaded by the caller (`AshA2ui.Info`) and passed via `opts[:options]` as
  # `%{name => [%{"label" => _, "value" => _}]}`. Direct encoder calls
  # without the option fall back to empty option lists per source.
  defp select_options(view, opts) do
    context_defaults =
      for {name, %{picker: true}} <- view.contexts, into: %{}, do: {name, []}

    defaults =
      view
      |> ResolvedView.option_sources()
      |> Map.new(fn {name, _source} -> {name, []} end)
      |> Map.merge(context_defaults)

    Map.merge(defaults, Keyword.get(opts, :options) || %{})
  end

  # The reserved /report state (per-report params + rows). Omitted entirely
  # on surfaces without :report components (frozen shape unchanged).
  defp put_report_state(value, view) do
    case ResolvedView.report_state(view) do
      state when state == %{} ->
        value

      state ->
        value
        |> Map.put("report", state)
        # The report's loading row shows while this holds its one entry
        # (AshA2ui.Loading); empty until a host or the hook says rows are coming.
        |> Map.update!("ui", &Map.put(&1, "loading_visible", []))
    end
  end

  # The reserved /chart state (per-chart points). Omitted entirely on
  # surfaces without :chart components (frozen shape unchanged).
  defp put_chart_state(value, view) do
    case ResolvedView.chart_state(view) do
      state when state == %{} -> value
      state -> Map.put(value, "chart", state)
    end
  end

  # The reserved /export state (per-component column selection, all checked
  # initially). Omitted entirely on surfaces without column-selectable
  # exports (frozen shape unchanged).
  defp put_export_state(value, view) do
    case ResolvedView.export_state(view) do
      state when state == %{} -> value
      state -> Map.put(value, "export", state)
    end
  end

  # The reserved /bulk state (per-table last bulk result, see
  # AshA2ui.Bulk). Omitted entirely on surfaces without bulk actions
  # (frozen shape unchanged).
  defp put_bulk_state(value, view) do
    case AshA2ui.Bulk.state(view) do
      state when state == %{} -> value
      state -> Map.put(value, "bulk", state)
    end
  end

  # The reserved /select state (searchable-select search text + selected
  # label, pick_existing search text + picked value). Omitted entirely on
  # surfaces without wave-5 relationship inputs (frozen shape unchanged).
  defp put_select_state(value, view) do
    case ResolvedView.select_state(view) do
      state when state == %{} -> value
      state -> Map.put(value, "select", state)
    end
  end

  # The `/options/<field>` data-model mirror of the inline ChoicePicker
  # options (string keys, same list shape).
  defp options_data(view, opts) do
    view
    |> select_options(opts)
    |> Map.new(fn {name, options} -> {to_string(name), options} end)
  end

  # The reserved /context and /detail state (see AshA2ui.ContextRunner):
  # the caller-resolved values when given (AshA2ui.Info passes them after
  # loading under the carried :context_state), the empty initial shapes
  # otherwise. Omitted entirely on context-less surfaces (frozen shape
  # unchanged).
  defp put_context_data(value, view, opts) do
    if ResolvedView.contexts?(view) do
      value
      |> Map.put(
        "context",
        Keyword.get(opts, :context_values) || ResolvedView.context_state(view)
      )
      |> put_detail_data(view, opts)
    else
      value
    end
  end

  defp put_detail_data(value, view, opts) do
    case ResolvedView.detail_state(view) do
      state when state == %{} ->
        value

      state ->
        resolved =
          Map.new(
            Keyword.get(opts, :detail_values) || %{},
            fn {name, detail_value} -> {to_string(name), detail_value} end
          )

        Map.put(value, "detail", Map.merge(state, resolved))
    end
    |> put_live_detail_data(view, opts)
  end

  # The live records beside another world's (AshA2ui.World.Baseline).
  defp put_live_detail_data(value, view, opts) do
    case ResolvedView.live_detail_sources(view) do
      [] ->
        value

      sources ->
        loaded = Keyword.get(opts, :live_detail_values) || %{}
        state = Map.new(sources, &{to_string(&1.context), loaded[&1.context] || %{}})
        Map.put(value, "detail_live", state)
    end
  end

  # --- component tree ---

  # Multi-table id scheme: single-table surfaces keep the frozen unsuffixed
  # ids ("records_list", "table_cell_<field>_row", "query_apply_button", ...);
  # multi-table surfaces infix the table component name right after the id's
  # leading noun ("records_list_<name>", "table_cell_<name>_<field>_row",
  # "query_<name>_apply_button", ...) — see the sfx/1-using call sites.
  defp components(view, options) do
    view = put_prompt_options(view, options)

    if Experience.admin?(view) do
      view |> admin_components(options) |> with_shortcuts(view)
    else
      basic_components(view, options)
    end
  end

  defp basic_components(view, options) do
    form = Enum.find(view.components, &(&1.name == :form))

    context_sections =
      Enum.flat_map(view.context_order, &context_picker_components(view, view.contexts[&1]))

    table_sections =
      view.tables
      |> Enum.reject(&AshA2ui.Board.lane?/1)
      |> Enum.flat_map(fn table ->
        sfx = table_suffix(view, table)

        table_components(view, table, sfx) ++
          query_components(view, table, sfx) ++
          create_button_components(view, table, sfx) ++
          calendar_components(view, table, sfx) ++
          table_export_components(view, table, sfx) ++
          table_descendants(view, table, sfx) ++
          empty_state_components(view, table, sfx) ++
          table_gate_components(view, table, sfx, table_root_ids(view, table, sfx))
      end)
      |> Kernel.++(board_components(view))

    detail_sections =
      Enum.flat_map(view.details, &(detail_components(view, &1) ++ detail_gate_components(&1)))

    report_sections = Enum.flat_map(view.reports, &report_components(view, &1))
    diagram_sections = Enum.flat_map(view.diagrams, &basic_diagram_components(view, &1))
    tape_sections = Enum.flat_map(view.tapes, &basic_tape_components(view, &1))
    receipt_sections = Enum.flat_map(view.receipts, &basic_receipt_components(view, &1))
    log_sections = Enum.flat_map(view.log_tails, &basic_log_tail_components(view, &1))
    tree_sections = Enum.flat_map(view.trees, &basic_tree_components(view, &1))
    diff_sections = Enum.flat_map(view.diffs, &basic_diff_components(view, &1))
    graph_sections = Enum.flat_map(view.graphs, &basic_graph_components(view, &1))

    form_components = (form && form_components(view, form)) || []
    {_ids, section_wrappers} = basic_section_children(view)

    world_sections =
      world_notice_components(view) ++ baseline_note_components(view, basic_pairs(view))

    root = %{
      "id" => "root",
      "component" => "Column",
      "children" => root_children(view, form)
    }

    status = %{
      "id" => "status_text",
      "component" => "Text",
      "text" => %{"@path" => "/ui/feedback/message"}
    }

    [
      root
      | surface_title_components(view) ++
          world_sections ++
          context_sections ++
          diagram_sections ++
          table_sections ++
          detail_sections ++
          report_sections ++
          tape_sections ++
          receipt_sections ++
          log_sections ++
          tree_sections ++
          diff_sections ++ graph_sections ++ section_wrappers ++ form_components
    ] ++
      form_descendants(view, form, options) ++ [status | action_result_components()]
  end

  # The surface title, as the first root child. Titles are declared
  # on every surface and were silently dropped in basic mode — only the
  # admin entityPage consumed them — leaving pages without an h1 and the
  # first heading mislabeling the page (the CLIN-10 audit's finding #4).
  # The merged catalog's Text override carries the display tier for this
  # exact id; the wire shape is a plain heading Text either way.
  defp surface_title_components(view) do
    if is_binary(view.title) and view.title != "" do
      [
        %{
          "id" => "surface_title",
          "component" => "Text",
          "text" => heading(1, view.title)
        }
      ]
    else
      []
    end
  end

  # --- admin catalog composition (catalog :admin_v1) ---

  # The admin emission upgrades the CORE subtree — collection → dataGrid
  # (+ emptyState + pagination), form → recordPanel (+ fieldDisplays,
  # formSection + actionBar), status → statusBanner, root → entityPage —
  # and keeps everything else basic: context pickers and query controls are
  # basic by contract, the create affordance stays a basic button, the
  # action-result panel is untouched, a table's export controls sit after
  # its dataGrid, and advanced-feature subtrees (dynamic sections, inline
  # editing, nested forms, reports, details) emit their basic composition
  # byte-equal (see
  # notes/2026-09-07-admin-catalog-contract.md). Action envelopes are the
  # exact A2UI-101 shapes — the handler learns nothing new.
  defp admin_components(view, options) do
    form = Enum.find(view.components, &(&1.name == :form))

    context_sections =
      Enum.flat_map(view.context_order, &context_picker_components(view, view.contexts[&1]))

    {table_section_lists, table_children_lists} =
      view.tables
      |> Enum.map(&admin_table_section(view, &1, options))
      |> Enum.unzip()

    table_sections = List.flatten(table_section_lists)

    pairs =
      view
      |> admin_section_children(Enum.zip(view.tables, table_children_lists))
      |> with_baseline_notes(view)

    {section_children, section_wrappers} = group_sections(pairs, view)
    roots = component_roots(pairs)

    detail_sections =
      Enum.flat_map(
        view.details,
        &(admin_detail_components(view, &1) ++ detail_gate_components(&1))
      )

    report_sections = Enum.flat_map(view.reports, &report_components(view, &1))
    chart_sections = Enum.flat_map(view.charts, &chart_components(view, &1))
    tape_sections = Enum.map(view.tapes, &tape_component(view, &1))
    receipt_sections = Enum.map(view.receipts, &receipt_component(view, &1))
    log_sections = Enum.map(view.log_tails, &log_tail_component(view, &1))
    tree_sections = Enum.map(view.trees, &tree_component(view, &1))
    diff_sections = Enum.map(view.diffs, &diff_component(view, &1))
    graph_sections = Enum.flat_map(view.graphs, &graph_components(view, &1))

    diagram_sections =
      Enum.map(view.diagrams, &admin_diagram_component(view, &1)) ++
        Enum.flat_map(view.editable_documents, fn document ->
          carried_upload_components(view, document) ++
            [editable_document_component(view, document)]
        end)

    {form_sections, form_children} = admin_form_sections(view, form, options)

    lead = lead_children(view)

    # 3.4: a document pane holds the surface's sections beside its document;
    # 3.5: the lead components sit above them, out of the pane.
    {body_children, pane_components} =
      admin_document_pane(
        view,
        diagram_children(view) ++ editable_document_children(view) ++ (section_children -- lead)
      )

    # 3.13: a declared `layout` places its columns' sections side by side
    # (one `splitView`, in one row or two from 3.50); the split view's id takes the first placed entry's
    # place in the root, the other placed entries drop out of it, and a
    # context the layout places (a picker in a column) leaves the root's
    # context row for its column.
    {body_children, placed_contexts, split_components} =
      admin_split_view(view, body_children, roots)

    root =
      %{
        "id" => "root",
        "component" => "entityPage",
        "title" => Experience.surface_title(view),
        # Record-task panel first (zero jank: an open task is
        # front-and-center), the typed-feedback banner right below it (the
        # near-action outcome home), then context pickers, tables, details.
        "children" =>
          world_notice_children(view) ++
            flow_progress_children(view) ++
            form_children ++
            ["status_banner"] ++
            (context_children(view) -- placed_contexts) ++
            body_children ++
            ["action_result_panel"] ++ save_bar_children(view) ++ step_bar_children(view)
      }
      |> maybe_put("description", AshA2ui.Description.wire(view.description))
      |> maybe_put("descriptionPagePath", AshA2ui.Description.page_path(view.description))
      |> maybe_put("descriptions", AshA2ui.Description.variants(view.description))
      |> put_page_header(view)
      |> put_lead(view, lead)
      |> put_section_gates(section_runs(pairs, view))
      |> put_section_nav(view, section_runs(pairs, view))
      |> maybe_put("pinned", view.pinned_acts && "pinned_acts")
      |> put_flow_frame(view)
      |> put_page_flow(view)

    [
      root
      | world_notice_components(view) ++
          baseline_note_components(view, pairs) ++
          flow_progress_components(view) ++
          context_sections ++
          diagram_sections ++
          table_sections ++
          detail_sections ++
          report_sections ++
          chart_sections ++
          tape_sections ++
          receipt_sections ++
          log_sections ++
          tree_sections ++
          diff_sections ++
          graph_sections ++
          section_wrappers ++ pane_components ++ split_components ++ form_sections
    ] ++
      [admin_status_banner() | action_result_components()] ++
      save_bar_components(view) ++
      step_bar_components(view) ++ pinned_acts_components(view) ++ act_prompt_components(view)
  end

  # Catalog 3.78: the list of the keys of the acts that are sent, named by the page.
  defp with_shortcuts([%{"component" => "entityPage"} = root | rest] = components, view) do
    case AshA2ui.Keys.sheet(components, view.l10n) do
      nil -> components
      {id, sheet} -> [Map.put(root, "shortcuts", id) | rest] ++ [sheet]
    end
  end

  # --- worlds (AshA2ui.World) ---

  # In a world that is not the live one the surface says so before anything
  # else, with the way back; a live one does where a world can be forked from it.
  # The words are data (`/world/text`): a refresh that finds that the world can
  # no longer be read says it in the same place.
  defp world_notice_children(view),
    do: if(World.Notice.shown?(view), do: ["world_notice"], else: [])

  defp world_notice_components(view) do
    if World.Notice.shown?(view), do: world_notice(view), else: []
  end

  # The admin catalog's worldPicker (3.55).
  defp world_notice(%{catalog: :admin_v1} = view) do
    fork =
      if World.Fork.offered?(view),
        do: %{
          "forkAction" => %{"name" => to_string(World.Fork.action())},
          "forkLabel" => ResolvedView.action_label(view, World.Fork.action())
        },
        else: %{}

    [
      Map.merge(fork, %{
        "id" => "world_notice",
        "component" => "worldPicker",
        "label" => t(view, msg("World")),
        "world" => %{"@path" => "/world"},
        "liveAction" => %{"name" => "world", "context" => %{"live" => true}},
        "strings" => World.Notice.strings(view.l10n)
      })
    ]
  end

  defp world_notice(view) do
    fork = World.Fork.action()
    live = World.Notice.strings(view.l10n)["showLive"]

    buttons =
      for {true, button} <- [
            {view.world != nil, {"world_notice_live", live, "world", %{"live" => true}}},
            {World.Fork.offered?(view),
             {"world_notice_fork", ResolvedView.action_label(view, fork), to_string(fork), %{}}}
          ],
          do: button

    [
      %{
        "id" => "world_notice",
        "component" => "Row",
        "align" => "center",
        "children" => ["world_notice_text" | Enum.map(buttons, &elem(&1, 0))]
      },
      %{
        "id" => "world_notice_text",
        "component" => "Text",
        "text" => %{"@path" => "/world/text"}
      }
      | Enum.flat_map(buttons, fn {id, text, name, context} ->
          [
            %{
              "id" => id,
              "component" => "Button",
              "child" => "#{id}_text",
              "action" => ash_action(name, context, id)
            },
            %{"id" => "#{id}_text", "component" => "Text", "text" => text}
          ]
        end)
    ]
  end

  # There, a component that declares `world :live` says that it is the other
  # way round, in a line over it. On the live surface every component is live,
  # and none says so.
  defp with_baseline_notes(pairs, view) do
    Enum.map(pairs, fn {component, ids} = pair ->
      if baseline?(view, pair),
        do: {component, [baseline_note_id(component) | ids]},
        else: pair
    end)
  end

  defp baseline?(%{world: nil}, _pair), do: false
  defp baseline?(_view, {component, ids}), do: ids != [] and component.world == :live

  # The world a component reads: none on a live page, and for one that declares
  # `world :live`.
  defp world_of(_view, %{component: %{world: :live}}), do: nil
  defp world_of(view, _component), do: view.world

  defp baseline_note_id(component), do: "world_live_#{AshA2ui.Component.key(component)}"

  defp baseline_note_components(view, pairs) do
    for {component, _ids} = pair <- pairs, baseline?(view, pair) do
      %{
        "id" => baseline_note_id(component),
        "component" => "Text",
        "text" => World.Notice.baseline(view.l10n)
      }
    end
  end

  # 3.13: each placed component's root id, keyed by component name — the
  # exact key-to-root mapping the split view's columns slice, with no
  # suffix matching. A component inside a declared `section` contributes
  # its wrapper's `section_<first key>` (the same id `group_sections`
  # puts in the root); every other component contributes the ids
  # `component_root_children/2` emits for it.
  defp component_roots(pairs) do
    pairs
    |> Enum.reject(fn {_component, ids} -> ids == [] end)
    |> Enum.chunk_by(fn {component, _ids} -> Map.get(component, :section) end)
    |> Enum.flat_map(&run_pairs/1)
    |> Map.new()
  end

  defp run_pairs(run) do
    first = elem(hd(run), 0)

    case Map.get(first, :section) do
      nil ->
        for {component, ids} <- run, key = AshA2ui.Component.key(component), do: {key, ids}

      _section ->
        base = "section_#{AshA2ui.Component.key(first)}"

        for {component, _ids} <- run, key = AshA2ui.Component.key(component) do
          {key, [base]}
        end
    end
  end

  defp admin_split_view(%{layout: nil}, children, _roots), do: {children, [], []}

  defp admin_split_view(%{layout: layout} = view, children, roots) do
    split_id = "layout_#{layout.name}"
    columns = Enum.map(layout.columns, &split_column(view, layout, &1, roots))
    placed = Enum.flat_map(columns, & &1["childIds"])
    children = place_split(children, placed, split_id)

    placed_contexts =
      for name <- layout.columns |> Enum.flat_map(& &1.contexts),
          view.contexts[name].picker,
          do: "context_#{name}"

    {children, placed_contexts,
     [
       %{
         "id" => split_id,
         "component" => "splitView",
         "children" => placed,
         "columns" => columns
       }
       |> maybe_put("activateOn", activate_on(view, layout))
       |> maybe_put("listColumn", list_column(layout))
       |> put_page_flow(view)
     ]}
  end

  # 3.72: how the page uses its window, for the page and for the columns that
  # scroll in one that fits.
  defp put_page_flow(component, view),
    do: maybe_put(component, "flow", view.page_flow && to_string(view.page_flow))

  # The column a person opens on while `activateOn` is empty — the list
  # beside the record. Below the wide breakpoint the element returns to it
  # when the selection clears. The first column whose contexts hold the
  # activation context.
  defp list_column(layout) do
    case AshA2ui.Layout.activate_context(layout) do
      nil ->
        nil

      name ->
        layout.columns
        |> Enum.find(&Enum.member?(&1.contexts, name))
        |> case do
          nil -> nil
          column -> Atom.to_string(column.name)
        end
    end
  end

  defp split_column(view, layout, column, roots) do
    component_ids = Enum.flat_map(column.components, &Map.get(roots, &1, []))

    context_ids =
      for name <- column.contexts, view.contexts[name].picker do
        "context_#{name}"
      end

    %{
      "id" => AshA2ui.Layout.column_id(layout, column),
      "name" => Atom.to_string(column.name),
      "label" => AshA2ui.Layout.label(column, view.l10n),
      "weight" => column.weight,
      "min" => column.min,
      "expanded" => column.expanded,
      "collapse" => column.collapse,
      "childIds" => component_ids ++ context_ids
    }
    |> maybe_put("row", split_row(layout, column))
    |> maybe_put("purpose", column.purpose && to_string(column.purpose))
    |> maybe_put("preset", column.preset && to_string(column.preset))
    |> maybe_put(
      "context",
      column.preset && length(column.contexts) == 1 && to_string(hd(column.contexts))
    )
  end

  # 3.50: the column's row, on the wire only when the layout has two.
  defp split_row(layout, column) do
    if length(AshA2ui.Layout.rows(layout)) > 1, do: column.row
  end

  # The split view's id takes the first placed entry's place in the root's
  # children; the other placed entries drop out of it (they render inside
  # the split view). Unplaced siblings keep their order around it.
  defp place_split(children, [], _split_id), do: children

  defp place_split(children, [first | rest], split_id) do
    {replaced, _seen} =
      Enum.map_reduce(children, false, fn
        id, true -> {id, true}
        ^first, false -> {split_id, true}
        id, acc -> {id, acc}
      end)

    Enum.reject(replaced, &(&1 in rest))
  end

  # The context whose selection activates the record column: the first
  # named across the columns, in declaration order.
  defp activate_on(view, layout) do
    case AshA2ui.Layout.activate_context(layout) do
      nil ->
        nil

      name ->
        context = view.contexts[name]

        if context do
          %{"@path" => "/context/#{name}/value"}
        end
    end
  end

  # Catalog 3.4: the surface's document pane. Its `documentPane` holds the
  # surface's sections (`children`) and its `documentViewer` (`viewer`): the
  # renderer draws the sections alone while the pane is hidden (the
  # default) and beside the document while shown. Both bind the pane's
  # record key (`/detail/<context>/_document_<name>`, nil without a
  # document: no switch) and its state (`/ui/documents/<name>`). The switch
  # and a region a person goes to are sent as the bare `document_pane` and
  # `document_region` events, with `shown` / `regionId` added.
  defp admin_document_pane(%{document_panes: []}, children), do: {children, []}

  defp admin_document_pane(%{document_panes: [pane | _]} = view, children) do
    name = Atom.to_string(pane.name)
    id = "document_pane_#{name}"
    viewer_id = "document_viewer_#{name}"
    document = "/detail/#{pane.context}/#{AshA2ui.DocumentPane.data_key(pane)}"
    ui = AshA2ui.DocumentPane.ui_path(pane)

    components = [
      %{
        "id" => id,
        "component" => "documentPane",
        "pane" => name,
        "label" => AshA2ui.DocumentPane.label(pane, view.l10n),
        "document" => %{"@path" => document},
        "shown" => %{"@path" => "#{ui}/shown"},
        "selected" => %{"@path" => "#{ui}/selected"},
        "regionHref" => AshA2ui.DocumentPane.region_href(pane, ""),
        "toggleAction" => %{"name" => "document_pane", "context" => %{"pane" => name}},
        "viewer" => viewer_id,
        "children" => children
      }
      |> maybe_put("description", AshA2ui.DocumentPane.description(pane, view.l10n)),
      %{
        "id" => viewer_id,
        "component" => "documentViewer",
        "src" => %{"@path" => "#{document}/src"},
        "fileName" => %{"@path" => "#{document}/fileName"},
        "regions" => %{"@path" => "#{document}/regions"},
        "selected" => %{"@path" => "#{ui}/selected"},
        "regionAction" => %{"name" => "document_region", "context" => %{"pane" => name}},
        "strings" => AshA2ui.DocumentPane.strings(view.l10n)
      }
    ]

    {[id], components}
  end

  defp context_children(view) do
    for name <- view.context_order, view.contexts[name].picker, do: "context_#{name}"
  end

  # Catalog 3.5: the page header the surface declares (`page_header`). Each
  # item and button names the fields it reads from the header's record, at
  # `path`; a breadcrumb step may read its address from the host page's
  # values (`pagePath`, `/page/<key>`) and be a live link (`live`, 3.7). A button that runs an action carries
  # its envelope (the `page_action` ashAction) and is offered while the
  # record's `_header_action_<name>` is true.
  defp put_page_header(root, %{page_header: nil}), do: root

  defp put_page_header(root, %{page_header: header} = view) do
    path = "/detail/#{header.context}"

    wire =
      %{
        "context" => to_string(header.context),
        "path" => path,
        "title" => to_string(header.title),
        "breadcrumbLabel" => header.breadcrumb_label,
        "breadcrumb" =>
          Enum.map(header.crumbs, fn crumb ->
            %{"label" => crumb.label}
            |> maybe_put("href", crumb.href)
            |> maybe_put("pagePath", crumb.page && "/page/#{crumb.page}")
            |> maybe_put("live", crumb.live && Atom.to_string(crumb.live))
          end),
        "tags" => Enum.map(header.tags, &header_item/1),
        "meta" => Enum.map(header.meta, &header_item/1),
        "actions" =>
          Enum.map(
            header.actions,
            &put_act_prompt(header_action(&1, path, view), header, &1, view)
          )
      }

    root
    |> Map.put("header", wire)
    |> maybe_put("eyebrow", header.eyebrow)
  end

  # 3.73: the acts pinned to the bottom of the page. Each is sent as a header's
  # button is, with the place it is in, since its name is its own there.
  defp pinned_acts_components(%{pinned_acts: nil}), do: []

  defp pinned_acts_components(%{pinned_acts: bar} = view) do
    path = "/detail/#{bar.context}"
    # The page puts the name in: it reads the record that is chosen when it draws.
    filled = [record: "%{record}"]

    [
      %{
        "id" => "pinned_acts",
        "component" => "pinnedActs",
        "record" => %{"@path" => path},
        "chosen" => %{"@path" => "/context/#{bar.context}/value"},
        "label" => to_string(bar.label),
        "actions" => Enum.map(bar.actions, &pinned_act(&1, path, view)),
        "strings" => %{
          "name" => t(view, msg("Acts")),
          "on" => t(view, msg("Acts on %{record}"), filled),
          "idle" => t(view, msg("No act is offered on %{record}"), filled),
          "unnamed" => t(view, msg("Acts on the chosen record. Its name is not known.")),
          "none" => bar.none,
          "unread" => t(view, msg("What is chosen could not be read."))
        }
      }
    ]
  end

  defp pinned_act(act, path, view) do
    case header_action(act, path, view) do
      %{"action" => _envelope} = button ->
        button
        |> Map.put("visible", AshA2ui.PinnedActs.key(act))
        |> put_in(["action", "context", "place"], "pinned_acts")
        |> put_act_prompt(view.pinned_acts, act, view, "pinned_acts")

      link when is_nil(act.leads_to) ->
        link

      # 3.102: offered as its action is, under the bar's own key.
      link ->
        Map.put(link, "visible", AshA2ui.PinnedActs.key(act))
    end
  end

  # An act whose action declares `prompt_fields` asks for them first, in the
  # grid's prompt dialog (`AshA2ui.PageHeader.prompt/3`): `prompt` is a
  # rowActions entry's, its `open` the `prompt` call with the act's place, and
  # its `confirm` the act's own `page_action` with the values, which the
  # dialog's Confirm sends. The act's `action` is unchanged, so a renderer that
  # does not know `prompt` sends no values. Its inputs are the component
  # `<place>_<act>_prompt` (`act_prompt_components/1`). What the act sends of
  # its record as it was shown (`inputs`) is bound in `open` and in `confirm`
  # alike: the server checks the act with them when the dialog opens, and the
  # dialog keeps the ones read then for its Confirm.
  defp put_act_prompt(button, header, act, view, place \\ "page_header")

  defp put_act_prompt(%{"action" => envelope} = button, header, act, view, place) do
    case AshA2ui.PageHeader.prompt(view, header, act) do
      nil ->
        button

      setting ->
        open =
          %{
            "action" => to_string(act.name),
            "place" => place,
            "prompt" => to_string(act.run),
            "recordId" => envelope["context"]["recordId"]
          }
          |> maybe_put("inputs", envelope["context"]["inputs"])
          |> put_contexts_binding(view)

        values = %{"@path" => "/prompt/values/#{act.run}"}

        Map.put(button, "prompt", %{
          "content" => "#{place}_#{act.name}_prompt",
          "title" => prompt_title(view, act.run, setting),
          "confirmLabel" => button["label"],
          "cancelLabel" => t(view, msg("Cancel")),
          "open" => %{"action" => "prompt", "context" => open},
          "confirm" => put_in(envelope, ["context", "values"], values)
        })
    end
  end

  defp put_act_prompt(link, _header, _act, _view, _place), do: link

  # The inputs of the prompts of the acts of the page header and of the pinned
  # acts: one Column each, the same widgets a row action's prompt holds, which
  # the button's dialog shows.
  defp act_prompt_components(view) do
    places = [{"page_header", view.page_header}, {"pinned_acts", view.pinned_acts}]

    for {place, %{actions: acts} = header} <- places,
        act <- acts,
        AshA2ui.PageHeader.prompt(view, header, act),
        component <- act_prompt_content(view, "#{place}_#{act.name}", act.run),
        do: component
  end

  defp act_prompt_content(view, base, run) do
    {children, components} = prompt_field_components(view, run, base)
    [%{"id" => "#{base}_prompt", "component" => "Column", "children" => children} | components]
  end

  defp header_item(item) do
    %{"field" => to_string(item.field)}
    |> maybe_put("tone", item.tone && to_string(item.tone))
    |> maybe_put("icon", item.icon)
    |> maybe_put("iconField", item.icon_field && to_string(item.icon_field))
    |> maybe_put("help", item.help)
    |> maybe_put("helpField", item.help_field && to_string(item.help_field))
    |> maybe_put("helpLabel", item.help_label)
  end

  defp header_action(%{run: nil} = action, _path, view) do
    %{
      "name" => to_string(action.name),
      "label" => action.label,
      "variant" => to_string(action.variant)
    }
    |> put_tone(action.tone)
    |> maybe_put("href", action.href && to_string(action.href))
    |> put_link_offer(action, view)
    |> maybe_put("title", action.title)
    |> maybe_put("key", action.key)
  end

  defp header_action(action, path, view) do
    context =
      %{"action" => to_string(action.name), "recordId" => %{"@path" => "#{path}/id"}}
      |> maybe_put("inputs", shown_inputs(action, path))
      |> put_contexts_binding(view)

    %{
      "name" => to_string(action.name),
      "label" => action.label,
      "variant" => to_string(action.variant),
      "visible" => "_header_action_#{action.name}",
      "action" => %{"label" => action.label, "action" => "page_action", "context" => context}
    }
    |> put_refusal(action.run, action.refusals, view)
    |> put_effects(action.effects, view)
    |> put_tone(action.tone)
    |> maybe_put("title", action.title)
    |> maybe_put("key", action.key)
  end

  # Catalog 3.102: a link that leads to an action is offered as a button that runs
  # it is (`_header_action_<name>`, which holds its `visible` field too) and says
  # what refuses that action. Any other link shows by its own `visible` field.
  defp put_link_offer(link, %{leads_to: nil} = action, _view),
    do: maybe_put(link, "visible", action.visible && to_string(action.visible))

  defp put_link_offer(link, action, view) do
    link
    |> Map.put("visible", "_header_action_#{action.name}")
    |> put_refusal(action.leads_to, action.refusals, view)
  end

  # What a button sends of its record as the page shows it (`inputs`): each field is
  # bound to the record's place in the data model, and read when the button is pressed.
  defp shown_inputs(%{inputs: []}, _path), do: nil

  defp shown_inputs(%{inputs: inputs}, path) do
    Map.new(inputs, fn {argument, field} ->
      {to_string(argument), %{"@path" => "#{path}/#{field}"}}
    end)
  end

  # Catalog 3.5: the `lead true` components, drawn full width under the
  # page header, out of the sections (and beside no section nav).
  defp lead_children(view) do
    for %{lead: true} = component <- view.components,
        id <- card_children(component),
        do: id
  end

  defp put_lead(root, _view, []), do: root

  defp put_lead(root, view, lead) do
    visible =
      for %{lead: true, visible: field} = component <- view.components,
          not is_nil(field),
          id <- card_children(component),
          into: %{},
          do: {id, "#{ResolvedView.detail_path(component, component.context)}/#{field}"}

    root
    |> Map.put("lead", lead)
    |> maybe_put("leadVisible", if(visible == %{}, do: nil, else: visible))
  end

  # Catalog 3.23: the surface's place in a flow of pages (`flow_progress`),
  # first in the page body. Its steps bind /flow/steps. 3.29: a flow in the
  # top bar is the entityPage's `topBar`, not one of its children.
  defp flow_progress_children(%{flow_progress: nil}), do: []

  defp flow_progress_children(%{flow_progress: flow}) do
    if AshA2ui.FlowProgress.top_bar?(flow), do: [], else: [AshA2ui.FlowProgress.component_id()]
  end

  # Catalog 3.29: the flow's top bar (its progress and back link) and the
  # "Step N of M" eyebrow over the title, bound to /flow/eyebrow.
  defp put_flow_frame(root, %{flow_progress: nil}), do: root

  defp put_flow_frame(root, %{flow_progress: flow} = view) do
    root
    |> maybe_put("topBar", AshA2ui.FlowProgress.top_bar(flow, view.l10n))
    |> maybe_put("eyebrow", AshA2ui.FlowProgress.eyebrow(flow))
  end

  defp flow_progress_components(%{flow_progress: nil}), do: []

  defp flow_progress_components(%{flow_progress: flow} = view),
    do: [AshA2ui.FlowProgress.component(flow, view.l10n)]

  # Catalog 3.5: the section nav (`section_nav`), each entry naming the
  # section wrapper it reaches (`section_<component>`) and its #anchor.
  # 3.106: an entry whose section is gated carries its `gates`: it is shown
  # while the section is.
  defp put_section_nav(root, %{section_nav: nil}, _runs), do: root

  defp put_section_nav(root, %{section_nav: nav}, runs) do
    items =
      Enum.map(nav.items, fn item ->
        %{
          "label" => item.label,
          "anchor" => item.anchor,
          "target" => "section_#{item.component}"
        }
        |> maybe_put("id", item.id)
        |> maybe_put("gates", nav_gates(runs, item.component))
      end)

    Map.put(root, "nav", %{"label" => nav.label, "items" => items} |> maybe_put("id", nav.id))
  end

  defp nav_gates(runs, component) do
    Enum.find_value(runs, fn {components, _wrapper, gates} ->
      if Enum.any?(components, &(AshA2ui.Component.key(&1) == component)), do: gates
    end)
  end

  # The root children of the surface's sections. `component_order :kind` (the
  # default, frozen) places every table before the detail and report cards;
  # `:declared` follows the components' declaration order, a table's ids
  # where it was declared (an expanded section set's tables at their
  # template, in order).
  defp admin_section_children(%{component_order: :declared} = view, table_children) do
    Enum.map(view.components, fn
      %{name: :table} = component ->
        {component, for({%{component: ^component}, ids} <- table_children, id <- ids, do: id)}

      other ->
        {other, card_children(other)}
    end)
  end

  defp admin_section_children(view, table_children) do
    Enum.map(table_children, fn {table, ids} -> {table.component, ids} end) ++
      Enum.map(view.components, &{&1, card_children(&1)})
  end

  # Consecutive components naming the same `section` share one wrapper: a
  # Column (`section_<first key>`) holding the section's heading, its note
  # when a component declares a `section_note`, and the components' root
  # ids. Returns the root ids, with each run replaced by its wrapper, and the
  # wrapper components. Components without a section (and components
  # contributing no root ids) pass through.
  defp group_sections(pairs, view) do
    pairs
    |> Enum.reject(fn {_component, ids} -> ids == [] end)
    |> Enum.chunk_by(fn {component, _ids} -> Map.get(component, :section) end)
    |> Enum.map(&section_run(&1, view))
    |> Enum.unzip()
    |> then(fn {ids, wrappers} -> {List.flatten(ids), List.flatten(wrappers)} end)
  end

  defp section_run([{first, _ids} | _rest] = run, view) do
    ids = Enum.flat_map(run, &elem(&1, 1))

    case Map.get(first, :section) do
      nil ->
        {ids, []}

      section ->
        base = "section_#{AshA2ui.Component.key(first)}"
        note = section_note(run, base)
        header = ["#{base}_heading" | Enum.map(note, & &1["id"])]

        {[base],
         [
           %{"id" => base, "component" => "Column", "children" => header ++ ids},
           %{
             "id" => "#{base}_heading",
             "component" => "Text",
             "text" => heading(2, Label.translate(view.l10n, section))
           }
           | note
         ]}
    end
  end

  # The section's note under its heading: the first component's in the run
  # that declares one, bound to its context's record.
  defp section_note(run, base) do
    Enum.find_value(run, [], fn {component, _ids} ->
      with note when not is_nil(note) <- Map.get(component, :section_note),
           context when not is_nil(context) <- AshA2ui.Component.note_context(component) do
        [
          %{
            "id" => "#{base}_note",
            "component" => "Text",
            "text" => %{"@path" => "#{ResolvedView.detail_path(component, context)}/#{note}"},
            "variant" => "caption"
          }
        ]
      else
        _none -> nil
      end
    end)
  end

  defp card_children(%{name: :detail} = component), do: [detail_root_id(component)]

  defp card_children(%{name: :report} = component),
    do: ["report_#{AshA2ui.Component.key(component)}"]

  defp card_children(%{name: :chart} = component),
    do: ["chart_#{AshA2ui.Component.key(component)}"]

  defp card_children(%{name: :tape} = component), do: [tape_id(component)]
  defp card_children(%{name: :receipt} = component), do: [receipt_id(component)]
  defp card_children(%{name: :log_tail} = component), do: [log_tail_id(component)]
  defp card_children(%{name: :tree} = component), do: [tree_id(component)]
  defp card_children(%{name: :diff} = component), do: [diff_id(component)]
  defp card_children(%{name: :graph} = component), do: [graph_id(component)]

  defp card_children(_table_or_form), do: []

  # A table whose whole subtree upgrades to the semantic components: no
  # dynamic sections, no inline cell editing, no bulk selection that does
  # not ask for the grid (`bulk_selection :grid`) — the contract's
  # advanced-feature list. Everything else (and the form's
  # nested_form case below) falls back to its byte-equal basic subtree.
  # Expanded section tables carry `section` (their template's `sections`
  # key is gone), so both mark a dynamic table set. An `export` block keeps
  # the dataGrid: its controls (the basic export Row, byte-equal) sit after
  # the grid, as they sit after the list on a basic surface.
  defp admin_core_table?(table) do
    is_nil(Map.get(table, :sections)) and is_nil(Map.get(table, :section)) and
      is_nil(table.editable) and (not AshA2ui.Bulk.enabled?(table) or AshA2ui.Bulk.grid?(table)) and
      not AshA2ui.Timeline.timeline?(table) and not AshA2ui.Matrix.matrix?(table)
  end

  # Board lanes fall back to the basic board composition (the board
  # container rides on its template's first lane).
  defp admin_table_section(view, %{component: %{display: :board}} = table, _options) do
    {board_lane_components(view, table), component_root_children(view, table.component)}
  end

  defp admin_table_section(view, table, options) do
    sfx = table_suffix(view, table)
    {components, ids} = admin_table_subtree(view, table, sfx, options)

    if table.component.hide_when_empty,
      do: {components ++ table_gate_components(view, table, sfx, ids), [table_gate_id(sfx)]},
      else: {components, ids}
  end

  defp admin_table_subtree(view, table, sfx, _options) do
    if admin_core_table?(table) do
      tabs? = preset_tabs?(view, table)

      {preset_tabs_components(view, table, sfx, tabs?) ++
         query_control_components(view, table, sfx, tabs?) ++
         create_button_components(view, table, sfx) ++
         bulk_toolbar_components(view, table, sfx) ++
         admin_calendar_components(view, table, sfx) ++
         admin_data_grid_components(view, table, sfx) ++
         table_export_components(view, table, sfx),
       child_if(tabs?, "query#{sfx}_preset_tabs") ++
         child_if(query_controls?(table, tabs?), "query#{sfx}_controls") ++
         create_button_ids(view, table, sfx) ++
         child_if(AshA2ui.Bulk.enabled?(table), AshA2ui.Bulk.toolbar_id(sfx)) ++
         [admin_collection_id(table, sfx)] ++ child_if(table.export, "export#{sfx}_controls")}
    else
      {table_components(view, table, sfx) ++
         query_components(view, table, sfx) ++
         create_button_components(view, table, sfx) ++
         calendar_components(view, table, sfx) ++
         table_export_components(view, table, sfx) ++
         table_descendants(view, table, sfx) ++
         empty_state_components(view, table, sfx), table_root_ids(view, table, sfx)}
    end
  end

  # The form subtree: recordPanel (+ fieldDisplay children for view mode,
  # formSection + actionBar for create/edit) on core surfaces; the
  # byte-equal basic form_slot composition when nested forms or wizard
  # steps are declared.
  defp admin_form_sections(_view, nil, _options), do: {[], []}

  defp admin_form_sections(view, form, options) do
    if form.nested_forms == [] and form.steps == [] do
      {[admin_record_panel(view, form) | admin_panel_descendants(view, form, options)],
       ["record_panel"]}
    else
      {form_components(view, form) ++ form_descendants(view, form, options), ["form_slot"]}
    end
  end

  defp admin_status_banner do
    %{
      "id" => "status_banner",
      "component" => "statusBanner",
      "kind" => %{"@path" => "/ui/feedback/kind"},
      "message" => %{"@path" => "/ui/feedback/message"}
    }
  end

  defp admin_data_grid_components(view, table, sfx) do
    pagination_children = if table.query, do: ["pagination#{sfx}"], else: []
    {prompt_ids, prompt_components} = admin_prompt_contents(view, table, sfx)
    row_actions = admin_row_actions(view, table, sfx)

    data_grid =
      %{
        "id" => "data_grid#{sfx}",
        "component" => "dataGrid",
        "columns" => admin_columns(view, table),
        "rows" => %{"@path" => table.records_path},
        "rowId" => "id",
        "label" => Experience.collection_label(view, table),
        "rowActions" => row_actions,
        "children" => ["empty_state#{sfx}" | pagination_children] ++ prompt_ids
      }
      |> maybe_put("presetLabel", preset_label_binding(table))
      |> maybe_put("actionsLabel", if(row_actions != [], do: t(view, msg("Actions"))))
      |> maybe_put(
        "moreActionsLabel",
        if(length(row_actions) > 2, do: t(view, msg("More actions")))
      )
      |> put_row_click(view, table)
      |> put_select_row(view, table)
      |> maybe_put(
        "bulkSelect",
        if(AshA2ui.Bulk.enabled?(table), do: AshA2ui.Bulk.grid_selection(view.l10n))
      )
      |> put_row_link(view, table)
      |> maybe_put("layout", grid_layout(table.component.display))
      |> maybe_put("expandLabel", expand_label(view, table.component))
      |> maybe_put(
        "groupIcon",
        table.component.row_layout && table.component.row_layout.group_icon
      )
      |> put_grid_header(view, table.component)
      |> put_grid_footer(view, table.component)
      |> put_grid_sort(view, table)
      |> drop_inline_duplicate(view, table)

    [
      data_grid,
      admin_empty_state(view, table, sfx) | admin_pagination_components(view, table, sfx)
    ] ++
      prompt_components
  end

  # The prompt contents of the grid's prompt row actions: one Column of the
  # prompt's inputs (the same widgets the basic Modal holds) per action,
  # children of the grid that its renderer shows in the prompt dialog.
  defp admin_prompt_contents(view, table, sfx) do
    table.row_actions
    |> Enum.filter(&Map.has_key?(view.prompts, &1))
    |> Enum.map(fn action ->
      base = "row_action#{sfx}_#{action}"
      {children, components} = prompt_field_components(view, action, base)

      {"#{base}_prompt",
       [%{"id" => "#{base}_prompt", "component" => "Column", "children" => children} | components]}
    end)
    |> Enum.unzip()
    |> then(fn {ids, components} -> {ids, List.flatten(components)} end)
  end

  # Whole-row click: the row's primary action — the master/detail select
  # (`select_context`) when declared, else View when the surface has a
  # record panel. The envelope is byte-identical to the matching rowActions
  # entry, so clicking a row is exactly clicking that button.
  #
  # A `primary_action` draws that envelope as one button per row (`inline`),
  # its label and variant read from the row (`_primary_label`,
  # `_primary_variant`), in place of the rowActions entry it mirrors.
  defp put_row_click(grid, view, table) do
    case row_click(view, table) do
      nil -> grid
      entry -> Map.put(grid, "rowClick", put_primary_action(entry, table))
    end
  end

  @doc false
  # The row click's rowActions entry (the row_opens link, else the
  # select_context entry, else View when the surface has a record panel), or
  # nil. Shared with `AshA2ui.Manifest`, whose primary action reads its label.
  def row_click(view, %{component: %{row_opens: nil}} = table) do
    case select_context_entries(view, table) do
      [entry | _] ->
        entry

      [] ->
        if record_controls?(view, table),
          do: admin_row_envelope(t(view, msg("View")), "view_record", table)
    end
  end

  # Catalog 3.89: the row follows its own page through the field's link —
  # the open_surface envelope the linked cell already builds, validated
  # server-side, no record read. No View control is emitted beside it.
  def row_click(view, %{component: %{row_opens: field}} = table) do
    linked = Enum.find(view.tables, &(&1.component == table.component))

    # A `link_url` field has no surface to veto: `row_opens` is the
    # declaration, and the click follows the server-built href (ADR 0059).
    url_linked =
      case Map.get(view.fields, field) do
        %{link_url: name} when not is_nil(name) -> true
        _other -> false
      end

    if url_linked ||
         (linked && MapSet.member?(Map.get(linked, :openable_links, MapSet.new()), field)) do
      %{
        "label" => t(view, msg("Open")),
        "action" => "open_surface",
        "context" => %{
          "field" => to_string(field),
          "surface" => %{"@path" => "_links/#{field}/surface"},
          "recordId" => %{"@path" => "_links/#{field}/recordId"}
        }
      }
    else
      # the link is not openable in this render (vetoed): the plain click
      component = Map.put(table.component, :row_opens, nil)
      row_click(view, Map.put(table, :component, component))
    end
  end

  defp put_primary_action(entry, %{
         component: %{primary_action: %AshA2ui.PrimaryAction{} = action}
       }) do
    entry
    |> Map.merge(%{
      "labelPath" => "_primary_label",
      "variantPath" => "_primary_variant",
      "inline" => true
    })
    |> maybe_put("width", Map.get(action, :width))
    |> maybe_put("shown", if(action.shown == :on_focus, do: "focus"))
    |> put_primary_icon(action)
  end

  defp put_primary_action(entry, _table), do: entry

  # Catalog 3.35: an icon beside the button's label, leading unless declared
  # trailing, and 3.77 in place of the label. Sent only when declared. 3.46: with `icons`, the row's own
  # icon at `_primary_icon` (`iconPath`), `icon` staying the default.
  defp put_primary_icon(entry, %AshA2ui.PrimaryAction{icon: nil, icons: []}), do: entry

  defp put_primary_icon(entry, %AshA2ui.PrimaryAction{} = action) do
    entry
    |> Map.put("iconPosition", to_string(action.icon_position || :leading))
    |> maybe_put("icon", action.icon && to_string(action.icon))
    |> maybe_put("iconPath", if(action.icons != [], do: "_primary_icon"))
  end

  # Catalog 3.39: a secondary link in each row, drawn before the primary
  # action. Its address is the row's own (`_row_link_href`, `""` for none).
  defp put_row_link(grid, view, %{component: %{row_link: %AshA2ui.RowLink{} = link}}) do
    entry =
      %{"label" => Label.translate(view.l10n, link.label), "hrefPath" => "_row_link_href"}
      |> maybe_put("icon", link.icon && to_string(link.icon))
      |> maybe_put("newTab", if(link.new_tab, do: true))

    Map.put(grid, "rowLink", entry)
  end

  defp put_row_link(grid, _view, _table), do: grid

  # The inline button already is the row click, so the rowActions entry the
  # row click mirrors (View, or the select_context entry) is left out: one
  # button per row, not the same action twice.
  defp drop_inline_duplicate(
         grid,
         view,
         %{component: %{primary_action: %AshA2ui.PrimaryAction{}}} = table
       ) do
    entry = row_click(view, table)
    Map.update!(grid, "rowActions", fn actions -> Enum.reject(actions, &(&1 == entry)) end)
  end

  defp drop_inline_duplicate(grid, _view, _table), do: grid

  # The row data of a table's primary action: its label and variant for this
  # row (see `AshA2ui.PrimaryAction.row_data/3`), the row click's own label
  # standing in for values without one.
  defp primary_action_data(_view, %{component: %{primary_action: nil}}, _record), do: %{}

  # A `row_opens` table's click is "Open", whether or not its link is openable in the
  # component pass: the data model is encoded from the view without that annotation, so
  # `row_click/2` would fall back to the plain click here and yield no label, and the row's
  # button would have no text. (A vetoed link draws no button; its row data goes unread.)
  defp primary_action_data(
         view,
         %{component: %{primary_action: action, row_opens: field}},
         record
       )
       when not is_nil(field) do
    AshA2ui.PrimaryAction.row_data(action, record, t(view, msg("Open")), view.l10n)
  end

  defp primary_action_data(view, table, record) do
    case row_click(view, table) do
      nil ->
        %{}

      entry ->
        AshA2ui.PrimaryAction.row_data(
          table.component.primary_action,
          record,
          entry["label"],
          view.l10n
        )
    end
  end

  # One column per visible field, derived exactly like the basic Row/Card
  # composition derives its cells: the declared field order (or the row
  # layout's title/badge/meta sequence for card-style rows). Paths are
  # row-relative — rows are items of the records list, like the record_row
  # template.
  defp admin_columns(view, table) do
    layout = table.component.row_layout
    columns = Map.new(table.component.columns, &{&1.name, &1})
    receipts = receipt_sources(view, table)
    marks = mark_sources(view, table)

    table
    |> grid_column_fields()
    |> Enum.map(fn field ->
      %{"label" => view.fields[field].label, "path" => to_string(field)}
      |> put_column_presentation(view, table.resource, field)
      |> put_column_badge(layout, field)
      |> put_column_placement(layout, field)
      |> put_column_pairs(view, field)
      |> put_empty_text(view, field, "path", "")
      |> put_link_binding(view, field, "_links/#{field}")
      |> put_column_sortable(table, field, columns[field])
      |> put_column_cells(columns[field], view.l10n)
      |> put_column_review(view, field, columns[field])
      |> put_column_field_action(view, table, field)
      |> put_receipt_action(view, receipts, field, "path", "")
      |> put_mark(marks, field, "path", "")
      |> put_hide_empty(table, marks, field)
      |> put_gauge_place(layout, field)
      |> put_mark_place(layout, field)
      |> put_masked_binding(view, table.resource, field, %{"path" => "_masked/#{field}"})
    end)
  end

  # Catalog 3.9: a field action on a table's field is a button in each row
  # beside the value, its entry shaped like the detail card's (3.2) and the
  # grid's rowActions entries, and sent the same way. The context names the
  # table and the field, never the Ash action; `recordId` binds the row's
  # id, and `actionVisible` the row's `_action_<field>` (row-relative).
  # Catalog 3.10: on a `pairs` field it is a button per item instead, the
  # column's `pairAction`; a renderer adds the item's key to the context as
  # `item`, and each item says whether it offers it (its `action`).
  defp put_column_field_action(column, _view, %{component: %{world: :live}}, _field), do: column

  defp put_column_field_action(column, view, table, field) do
    case view.fields[field] do
      %{field_action: action} when not is_nil(action) ->
        setting = Map.get(view.actions, action)

        context =
          %{
            "component" => to_string(table.name),
            "field" => to_string(field),
            "recordId" => %{"@path" => "id"}
          }
          |> put_query_binding(view)
          |> put_contexts_binding(view)

        entry =
          %{
            "label" => ResolvedView.action_label(view, action),
            "action" => "field_action",
            "context" => context
          }
          |> put_tone(setting && setting.tone)
          |> maybe_put("icon", setting && setting.icon)
          |> put_ask(view, action, nil)
          |> put_style(setting)

        if view.fields[field].pairs do
          Map.put(column, "pairAction", entry)
        else
          column
          |> Map.put("action", entry)
          |> Map.put("actionVisible", %{"path" => "_action_#{field}"})
        end

      _other ->
        column
    end
  end

  # Catalog 3.3: a review field drawn in a table binds each row's review
  # (the row-relative `_review_<field>`, see review_row_data/3), and so does
  # a column's subtitle when its field is one (`reviewPath`).
  defp put_column_review(column, view, field, cells) do
    column =
      if review_field?(view, field),
        do: Map.put(column, "review", %{"path" => "_review_#{field}"}),
        else: column

    subtitle = cells && cells.subtitle

    if subtitle && review_field?(view, subtitle),
      do: put_in(column, ["subtitle", "reviewPath"], "_review_#{subtitle}"),
      else: column
  end

  defp review_field?(view, field), do: not is_nil(view.fields[field] && view.fields[field].review)

  # Catalog 1.12 list rows and 1.16 cards: a layout the admin dataGrid draws
  # instead of its grid.
  defp grid_layout(:rows), do: "rows"
  defp grid_layout(:cards), do: "cards"
  defp grid_layout(:compact), do: "compact"
  defp grid_layout(_display), do: nil

  # Catalog 1.16: the words on the disclosure that opens the expand fields. A
  # layout that has one gets words for it, also when none were declared.
  defp expand_label(view, %{row_layout: %{expand_label: label}}) when is_binary(label),
    do: Label.translate(view.l10n, label)

  defp expand_label(view, %{display: display, row_layout: %{expand: [_ | _]}})
       when display in [:rows, :cards],
       do: t(view, msg("Show more"))

  defp expand_label(_view, _component), do: nil

  # Catalog 1.16: a field whose value is a list of {term, value} pairs; 3.10:
  # `items` binds each row's normalized items (`_pairs_<field>`, see
  # AshA2ui.Pairs), each with its own review, key and action offer.
  defp put_column_pairs(column, view, field) do
    case view.fields[field] do
      %{pairs: true} ->
        column
        |> Map.put("pairs", true)
        |> Map.put("items", %{"path" => "_pairs_#{field}"})

      _other ->
        column
    end
  end

  # Catalog 1.18: the table card's own header and the caption under it, above
  # the rows. Only when declared: `label` names the section and always rides
  # on the grid, so a renderer could not tell it from the default.
  defp put_grid_header(grid, view, component) do
    grid
    |> maybe_put("heading", card_text(view, Map.get(component, :heading)))
    |> maybe_put("description", card_text(view, Map.get(component, :description)))
  end

  defp card_text(view, text) when is_binary(text), do: Label.translate(view.l10n, text)
  defp card_text(_view, _none), do: nil

  # The basic catalog has no card header: the heading and caption are Texts
  # drawn just before the table's collection.
  defp card_header_ids(component, sfx) do
    child_if(Map.get(component, :heading), "table#{sfx}_card_heading") ++
      child_if(Map.get(component, :description), "table#{sfx}_card_description")
  end

  defp card_header_components(view, component, sfx) do
    heading =
      with text when is_binary(text) <- Map.get(component, :heading) do
        %{
          "id" => "table#{sfx}_card_heading",
          "component" => "Text",
          "text" => heading(3, Label.translate(view.l10n, text))
        }
      end

    description =
      with text when is_binary(text) <- Map.get(component, :description) do
        %{
          "id" => "table#{sfx}_card_description",
          "component" => "Text",
          "text" => Label.translate(view.l10n, text),
          "variant" => "caption"
        }
      end

    Enum.reject([heading, description], &is_nil/1)
  end

  # Catalog 1.15: the line under a table's rows, in its card: the context
  # record's footer_note and a footer_link.
  defp put_grid_footer(grid, view, component), do: Map.merge(grid, grid_footer(view, component))

  defp grid_footer(view, component) do
    note =
      with field when not is_nil(field) <- Map.get(component, :footer_note),
           context when not is_nil(context) <- AshA2ui.Component.note_context(component) do
        %{"@path" => "#{ResolvedView.detail_path(component, context)}/#{field}"}
      end

    link =
      case Map.get(component, :footer_link) do
        [_ | _] = link ->
          %{"href" => link[:href], "label" => Label.translate(view.l10n, link[:label])}

        _none ->
          nil
      end

    %{} |> maybe_put("footerNote", note) |> maybe_put("footerLink", link)
  end

  # What an admin surface draws of that line under a table that is no dataGrid, such as
  # a list with bulk actions. The groups of a list have none: it is the list's own.
  defp table_footer(view, %{component: component} = table) do
    footer =
      if Experience.admin?(view) and is_nil(Map.get(table, :section)),
        do: grid_footer(view, component),
        else: %{}

    if footer != %{}, do: footer
  end

  defp table_footer_components(view, table, sfx) do
    id = "table#{sfx}_card_footer"
    footer = table_footer(view, table) || %{}

    note =
      with %{"footerNote" => note} <- footer do
        %{"id" => "#{id}_note", "component" => "Text", "text" => note, "variant" => "caption"}
      end

    link =
      with %{"footerLink" => %{"href" => href, "label" => label}} <- footer do
        %{
          "id" => "#{id}_link",
          "component" => "Text",
          "text" => AshA2ui.Written.markdown_link(label, href)
        }
      end

    case Enum.filter([note, link], &is_map_key(&1, "id")) do
      [] ->
        []

      parts ->
        [
          %{
            "id" => id,
            "component" => "Row",
            "align" => "center",
            "children" => Enum.map(parts, & &1["id"])
          }
          | parts
        ]
    end
  end

  # Catalog 1.12: a row layout's trailing and expand fields say where a
  # list-rows renderer draws them; 1.14 adds the group's header fields, 1.15
  # the leading code.
  defp put_column_placement(column, nil, _field), do: column

  defp put_column_placement(column, layout, field) do
    cond do
      field in layout.trailing -> Map.put(column, "placement", "trailing")
      field in layout.expand -> Map.put(column, "placement", "expand")
      field == layout.leading -> Map.put(column, "placement", "leading")
      field == layout.group_by -> Map.put(column, "placement", "group")
      field == layout.group_subtitle -> Map.put(column, "placement", "groupSubtitle")
      true -> column
    end
  end

  @doc false
  # The fields the admin dataGrid draws a column for, in order. Shared with
  # `AshA2ui.Manifest`, so the manifest's columns are the grid's.
  @spec grid_column_fields(ResolvedView.table()) :: [atom]
  def grid_column_fields(table) do
    fields =
      case {table.component.row_layout, Map.get(table.component, :column_order, :layout)} do
        {nil, _order} ->
          table.component.fields

        {_layout, :fields} ->
          # The primary action's label source rides in the row for the
          # button; it is not a column of its own.
          table.component.fields -- primary_action_sources(table.component)

        {layout, _order} ->
          [layout.title, layout.badge]
          |> Enum.reject(&is_nil/1)
          |> Kernel.++(layout.meta ++ layout.trailing ++ layout.expand)
          |> Kernel.++(
            Enum.reject([layout.leading, layout.group_by, layout.group_subtitle], &is_nil/1)
          )
          |> Enum.uniq()
      end

    fields -- AshA2ui.Column.folded_fields(table.component.columns)
  end

  defp primary_action_sources(%{primary_action: %{label_from: field}}) when not is_nil(field),
    do: [field]

  defp primary_action_sources(_component), do: []

  # A column the table's query lets sort (`sortable`) says so; the grid's
  # `sort` binding (put_grid_sort/3) carries the current sort and the
  # envelope a header click sends.
  defp put_column_sortable(column, %{query: %{sortable: sortable}}, field, cells) do
    column =
      case cells && Map.get(cells, :sort_by) do
        nil ->
          if field in sortable, do: Map.put(column, "sortable", true), else: column

        sort_by ->
          # A column sorted by another field (`sort_by`) says which.
          if sort_by in sortable,
            do: Map.merge(column, %{"sortable" => true, "sortField" => to_string(sort_by)}),
            else: column
      end

    # A sortable column whose first direction is not ascending says which.
    case {column["sortable"], cells && Map.get(cells, :sort_first)} do
      {true, :desc} -> Map.put(column, "sortFirst", "desc")
      _other -> column
    end
  end

  defp put_column_sortable(column, _table, _field, _cells), do: column

  # Sortable headers (1.7): the current sort (`/query/sort`, `{field, dir}`
  # or nil) and the `query` envelope a header click dispatches — the Apply
  # envelope (page 1), which the renderer sends with the new sort set in the
  # resolved query state. The server validates the sort against the same
  # `sortable` allowlist. Absent when no column sorts.
  defp put_grid_sort(grid, view, %{query: %{sortable: [_ | _]}} = table) do
    action = %{
      "name" => "query",
      "context" =>
        %{"query" => %{"@path" => table.query_path}, "page" => 1}
        |> Map.put("component", to_string(table.name))
        |> put_contexts_binding(view)
    }

    sort =
      %{"path" => "#{table.query_path}/sort", "action" => action}
      |> maybe_put("reset", if(Map.get(table.query, :sort_reset, false), do: true))

    Map.put(grid, "sort", sort)
  end

  defp put_grid_sort(grid, _view, _table), do: grid

  # A `column` entity's cell hints (catalog 1.8, all optional): the
  # subtitle and count fields are read straight off the row; the icon and
  # detail line are the server-computed `_icon_*` / `_detail_*` row keys
  # (`AshA2ui.Column.row_data/2`). The fields a column reads from are
  # folded into it and left out as columns of their own.
  defp put_column_cells(column, nil, _l10n), do: column

  defp put_column_cells(column, cells, l10n) do
    name = cells.name

    column
    |> maybe_put("subtitle", cells.subtitle && %{"path" => to_string(cells.subtitle)})
    |> maybe_put("icon", cells.icon && icon_binding(name, cells))
    |> maybe_put("tag", Map.get(cells, :tag) && tag_binding(name, cells))
    |> maybe_put("more", cells.more && more_binding(name, cells))
    |> maybe_put("detail", cells.detail && detail_binding(name, cells))
    |> maybe_put("caption", Map.get(cells, :caption) && caption_binding(cells, l10n))
    |> maybe_put("help", AshA2ui.Column.help(cells, l10n))
    |> maybe_put("width", Map.get(cells, :width))
    |> maybe_put("moreNoun", translate_declared(l10n, Map.get(cells, :more_noun)))
  end

  defp more_binding(name, cells) do
    values? = not is_nil(Map.get(cells, :more_values))

    %{"path" => to_string(cells.more), "textPath" => "_more_text_#{name}"}
    |> maybe_put("valuesPath", if(values?, do: "_more_values_#{name}"))
    |> maybe_put("captionPath", if(values?, do: "_more_caption_#{name}"))
    |> maybe_put("labelPath", if(values?, do: "_more_label_#{name}"))
  end

  # The third line: the caption field, read off the row, and the column's
  # words for it (`{date}` / `{value}` filled by the renderer).
  defp caption_binding(cells, l10n) do
    %{"path" => to_string(cells.caption)}
    |> maybe_put("text", translate_declared(l10n, Map.get(cells, :caption_text)))
  end

  defp icon_binding(name, cells) do
    %{"path" => "_icon_#{name}", "labelPath" => "_icon_label_#{name}"}
    |> maybe_put("tonePath", if(cells.icon_tones != [], do: "_icon_tone_#{name}"))
  end

  # Catalog 3.38: the status tag after the column's text, its words and
  # tone read off the row.
  defp tag_binding(name, cells) do
    %{"path" => "_tag_#{name}"}
    |> maybe_put("tonePath", if(cells.tag_tones != [], do: "_tag_tone_#{name}"))
  end

  defp detail_binding(name, cells) do
    icons? = cells.detail_icon_names != []

    %{"path" => "_detail_#{name}"}
    |> maybe_put("datePath", cells.detail_date && to_string(cells.detail_date))
    |> maybe_put("valuePath", (value = Map.get(cells, :detail_value)) && to_string(value))
    |> maybe_put("iconPath", if(icons?, do: "_detail_icon_#{name}"))
    |> maybe_put("iconTonePath", if(icons?, do: "_detail_icon_tone_#{name}"))
    |> maybe_put("helpPath", if(Map.get(cells, :detail_help), do: "_detail_help_#{name}"))
  end

  # Per-type presentation hints (additive; renderers that read only
  # label/path are unaffected): `format` (number/datetime/boolean, as
  # FieldDisplay), `align: "end"` for numbers, `mono: true` for identifiers.
  # Link columns render labels, never raw ids — no mono there.
  defp put_column_presentation(column, view, resource, field) do
    format = display_format(view, resource, field)

    column
    |> maybe_put("format", format)
    |> maybe_put("align", if(format == "number", do: "end"))
    |> maybe_put("mono", if(identifier?(view, resource, field), do: true))
  end

  defp identifier?(view, resource, field) do
    not AshA2ui.Links.link_field?(view.fields[field]) and
      (field == :id or attribute_type(resource, field) in [Ash.Type.UUID, Ash.Type.UUIDv7])
  end

  # The row_layout badge column renders as a pill: its text is the
  # server-computed `_badge_<field>` row key (the badge_text mapping), its
  # tone the `_badge_tone_<field>` key when `badge_tones` are declared, its
  # tooltip the `_badge_help_<field>` key when `badge_help` is.
  defp put_column_badge(column, %{badge: field} = layout, field) do
    badge =
      %{"path" => "_badge_#{field}"}
      |> maybe_put("tonePath", if(layout.badge_tones != [], do: "_badge_tone_#{field}"))
      |> maybe_put(
        "helpPath",
        if(Map.get(layout, :badge_help, []) != [], do: "_badge_help_#{field}")
      )

    Map.put(column, "badge", badge)
  end

  defp put_column_badge(column, _layout, _field), do: column

  # Linked fields name their `_links` entry. A dataGrid column's
  # descriptors (link, badge, icon, subtitle, more, detail, caption, sort)
  # name row-relative locations with plain `path` keys the admin renderer
  # reads per row; they are not bindings. A fieldDisplay's link is an
  # absolute `@path` binding the renderer resolves like its value.
  defp put_link_binding(component, view, field, "/" <> _ = path) do
    if AshA2ui.Links.link_field?(view.fields[field]),
      do: Map.put(component, "link", %{"@path" => path}),
      else: component
  end

  defp put_link_binding(component, view, field, path) do
    if AshA2ui.Links.link_field?(view.fields[field]),
      do: Map.put(component, "link", %{"path" => path}),
      else: component
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  # The row action envelopes, reusing the exact context shapes the
  # basic record controls and invoke/confirm buttons emit: View always;
  # Edit when the view has an update action; declared row actions as their
  # existing invoke envelopes (the prompt-fields confirm envelope when the
  # action declares prompt_fields) — destructive: true when the action is
  # a destroy or declares `confirm :destructive`, so the renderer confirms
  # through ConfirmDialog and dispatches the envelope unchanged, and tone:
  # "danger" (catalog 3.59) when it declares one, which asks for nothing.
  defp admin_row_actions(view, table, sfx) do
    # View only when the surface has a record panel to open (formless
    # surfaces ship no dead affordance); Edit only with a declared update
    # action; neither on a related table — the same gates the basic
    # emission applies.
    controls? = record_controls?(view, table)

    view_entries =
      if controls?, do: [admin_row_envelope(t(view, msg("View")), "view_record", table)], else: []

    edit_entries =
      if controls? and view.update_action,
        do: [admin_row_envelope(t(view, msg("Edit")), "start_edit", table)],
        else: []

    declared_entries =
      Enum.map(table.row_actions, fn action ->
        setting = Map.get(view.actions, action)

        context =
          %{
            "action" => to_string(action),
            "recordId" => %{"@path" => "id"},
            "component" => to_string(table.name)
          }
          |> put_query_binding(view)
          |> put_contexts_binding(view)
          |> put_admin_prompt_values(setting)

        %{
          "label" => ResolvedView.action_label(view, action),
          "action" => "invoke",
          "context" => context
        }
        |> put_tone(setting && setting.tone)
        |> maybe_destructive(view, action, setting)
        |> put_visible_path(setting, action)
        |> put_refusal(action, refusals(table, action), view)
        |> put_effects(setting && setting.effects, view)
        |> maybe_put("key", setting && setting.key)
        |> put_optimistic(setting)
        |> put_admin_prompt(view, table, action, setting, sfx)
        |> put_ask(view, action, nil)
        |> put_style(setting)
      end)

    view_entries ++ select_entries(view, table) ++ edit_entries ++ declared_entries
  end

  # A `row_opens` table's click is the navigation: no View control beside it.
  defp select_entries(_view, %{component: %{row_opens: field}})
       when not is_nil(field),
       do: []

  defp select_entries(view, table), do: select_context_entries(view, table)

  # Catalog 3.106: the question a button asks first, in the host's words
  # naming its record: `path` is where the record carries it (row-relative
  # in a table, under `base` on a card), with the dialog's choices.
  defp put_ask(entry, view, action, base) do
    case AshA2ui.ActionConfirmation.wire(view, action) do
      nil ->
        entry

      %{"path" => path} = ask when is_binary(base) ->
        Map.put(entry, "ask", %{ask | "path" => "#{base}/#{path}"})

      ask ->
        Map.put(entry, "ask", ask)
    end
  end

  # Catalog 3.106: a button drawn as a text link.
  defp put_style(entry, %AshA2ui.Action{style: :link}), do: Map.put(entry, "style", "link")
  defp put_style(entry, _setting), do: entry

  # Catalog 3.86: an optimistic row action carries what the browser shows
  # the moment it dispatches — the overlay the answer replaces.
  defp put_optimistic(entry, %AshA2ui.Action{optimistic: :remove}),
    do: Map.put(entry, "optimistic", %{"kind" => "remove"})

  defp put_optimistic(entry, %AshA2ui.Action{optimistic: {:set, field, from: prompt}}),
    do:
      Map.put(entry, "optimistic", %{
        "kind" => "set",
        "field" => to_string(field),
        "from" => to_string(prompt)
      })

  defp put_optimistic(entry, _setting), do: entry

  defp refusals(table, action) do
    case List.keyfind(Map.get(table, :refusals, []), action, 0) do
      {_action, rules} -> rules
      nil -> []
    end
  end

  # Catalog 3.74: where the record says why the action cannot be run on it.
  defp put_refusal(button, action, rules, view),
    do: maybe_put(button, "refusal", AshA2ui.Refusal.wire(action, rules, view.l10n))

  # Catalog 3.75: the words of the dialog that asks first and shows what the act
  # will do, which it reads when it opens ("act_effects").
  defp put_effects(button, nil, _view), do: button

  defp put_effects(button, _name, view),
    do: Map.put(button, "effects", AshA2ui.Effects.wire(button["label"], view.l10n))

  # The master/detail row button (`select_context`): the same
  # `context_select` envelope the basic composition's per-row button
  # dispatches, so selecting a row into a context — and with it the
  # `:detail` components bound to that context — works on admin surfaces
  # too. Without it an admin grid silently dropped the only way to fill a
  # pickerless context.
  defp select_context_entries(_view, %{select_context: nil}), do: []

  defp select_context_entries(view, table) do
    name = table.select_context

    [
      %{
        "label" => context_select_label(view, name),
        "action" => "context_select",
        "context" =>
          %{
            "context" => to_string(name),
            "value" => %{"@path" => "id"},
            "component" => to_string(table.name)
          }
          |> put_query_binding(view)
          |> put_contexts_binding(view)
      }
    ]
  end

  defp admin_row_envelope(label, action, table) do
    %{
      "label" => label,
      "action" => action,
      "context" => %{
        "recordId" => %{"@path" => "id"},
        "component" => to_string(table.name)
      }
    }
  end

  defp put_admin_prompt_values(context, %{prompt_fields: [_ | _], name: name}) do
    Map.put(context, "values", %{"@path" => "/prompt/values/#{name}"})
  end

  defp put_admin_prompt_values(context, _setting), do: context

  # A visible_when action names the row-relative `_visible_<action>` key
  # (non-empty on the rows it applies to) so the grid hides it per row, as
  # the basic composition's visibility slot does.
  defp put_visible_path(entry, %{visible_when: [_ | _]}, action),
    do: Map.put(entry, "visiblePath", "_visible_#{action}")

  defp put_visible_path(entry, _setting, _action), do: entry

  # A prompt action's entry carries its prompt: the grid child holding the
  # inputs, the dialog heading, and the `prompt` pre-fill envelope the grid
  # dispatches on open (the basic trigger button's exact context). Confirm
  # dispatches the entry itself — the invoke with the "values" binding.
  defp put_admin_prompt(entry, view, table, action, %{prompt_fields: [_ | _]} = setting, sfx) do
    Map.put(entry, "prompt", %{
      "content" => "row_action#{sfx}_#{action}_prompt",
      "title" => prompt_title(view, action, setting),
      "confirmLabel" => ResolvedView.action_label(view, action),
      "cancelLabel" => t(view, msg("Cancel")),
      "open" => %{
        "action" => "prompt",
        "context" => %{
          "action" => to_string(action),
          "recordId" => %{"@path" => "id"},
          "component" => to_string(table.name)
        }
      }
    })
  end

  defp put_admin_prompt(entry, _view, _table, _action, _setting, _sfx), do: entry

  # The dialog's text travels translated with the entry. Only a destroy
  # says it cannot be undone: a declared confirmation guards an action with
  # an inverse (deactivate has activate).
  defp maybe_destructive(envelope, view, action, setting) do
    case {ResourceInfo.action(view.resource, action), setting} do
      {%Ash.Resource.Actions.Destroy{}, _setting} ->
        envelope
        |> put_confirm_text(view)
        |> Map.put("confirmBody", t(view, msg("This action cannot be undone.")))

      {_other, %{confirm: :destructive}} ->
        put_confirm_text(envelope, view)

      _not_confirmed ->
        envelope
    end
  end

  # Catalog 3.59: an action drawn as one that refuses, removes or stops. On
  # the admin catalog's own entries only; a basic Button says it through its
  # metadata (put_button_tone/2).
  defp put_tone(entry, nil), do: entry
  defp put_tone(entry, tone), do: Map.put(entry, "tone", to_string(tone))

  defp put_confirm_text(envelope, view) do
    envelope
    |> Map.put("destructive", true)
    |> Map.put("confirmTitle", t(view, msg("%{action} this record?"), action: envelope["label"]))
    |> Map.put("confirmCancelLabel", t(view, msg("Cancel")))
  end

  defp admin_empty_state(view, table, sfx) do
    %{
      "id" => "empty_state#{sfx}",
      "component" => "emptyState",
      "message" => %{"@path" => "_empty_message#{sfx}"},
      "children" => []
    }
    |> maybe_put(
      "failed",
      if(AshA2ui.ReadErrors.shown?(view), do: %{"@path" => "_read_failed#{sfx}"})
    )
    |> put_declared_empty_state(view, table)
  end

  # A query declaring `empty_state` (1.10): title, message and icon bind the
  # `/query` state's `emptyState` (the runner picks no-results, preset or
  # plain), and with a `no_results_state` `clear_action` the component
  # carries the clear action (`{label, action}`, the query envelope at page
  # 1), shown while `clearVisible`.
  defp put_declared_empty_state(component, view, %{query: %{empty_state: [_ | _]}} = table) do
    base = "#{table.query_path}/emptyState"
    query = table.query

    component
    |> Map.merge(%{
      "title" => %{"@path" => "#{base}/title"},
      "message" => %{"@path" => "#{base}/message"},
      "icon" => %{"@path" => "#{base}/icon"}
    })
    |> maybe_put(
      "clearAction",
      case query.no_results_state && Keyword.get(query.no_results_state, :clear_action) do
        label when is_binary(label) ->
          %{
            "label" => Label.translate(view.l10n, label),
            "action" => %{
              "name" => "query",
              "context" =>
                %{"query" => %{"@path" => table.query_path}, "page" => 1}
                |> Map.put("component", to_string(table.name))
                |> put_contexts_binding(view)
            }
          }

        _none ->
          nil
      end
    )
    |> then(fn component ->
      if Map.has_key?(component, "clearAction"),
        do: Map.put(component, "clearVisible", %{"@path" => "#{base}/clear"}),
        else: component
    end)
  end

  defp put_declared_empty_state(component, _view, _table), do: component

  # The pagination component binds PLAIN values — the query state's
  # boolean keys (no zero-or-one sentinel lists). prev/next dispatch the
  # existing query envelope with pageDelta -1/+1 (unchanged handler
  # contract); the context shape matches the basic prev/next buttons.
  defp admin_pagination_components(_view, %{query: nil}, _sfx), do: []

  defp admin_pagination_components(view, table, sfx) do
    query_path = table.query_path

    [
      %{
        "id" => "pagination#{sfx}",
        "component" => "pagination",
        "page" => %{"@path" => "#{query_path}/page"},
        "pageSize" => %{"@path" => "#{query_path}/pageSize"},
        "total" => %{"@path" => "#{query_path}/totalCount"},
        "hasNext" => %{"@path" => "#{query_path}/hasMore"},
        "visible" => %{"@path" => "#{query_path}/paginationVisible"},
        "previousVisible" => %{"@path" => "#{query_path}/previousVisible"},
        "nextVisible" => %{"@path" => "#{query_path}/nextVisible"},
        "rangeText" => %{"@path" => "#{query_path}/_range_text"},
        "previousAction" => admin_page_action(table, -1, view),
        "nextAction" => admin_page_action(table, 1, view),
        "strings" => pager_strings(view)
      }
      |> put_page_size_options(table, view)
    ]
  end

  # Catalog 3.88: the pager's words in the reader's language. The renderer
  # fills in `%{page}`.
  defp pager_strings(view) do
    %{
      "previous" => t(view, msg("Previous")),
      "next" => t(view, msg("Next")),
      "page" => t(view, msg("Page %{page}"), page: "%{page}"),
      "results" => t(view, msg("Results")),
      "rowsPerPage" => t(view, msg("Rows per page"))
    }
  end

  # `page_size_options`: the sizes the reader may pick and the envelope the
  # renderer sends after writing the picked size to `pageSize` (the Apply
  # envelope: page 1).
  defp put_page_size_options(pagination, %{query: %{page_size_options: []}}, _view),
    do: pagination

  defp put_page_size_options(pagination, table, view) do
    Map.merge(pagination, %{
      "pageSizeOptions" => table.query.page_size_options |> Enum.uniq() |> Enum.sort(),
      "pageSizeAction" => %{
        "name" => "query",
        "context" =>
          %{"query" => %{"@path" => table.query_path}, "page" => 1}
          |> Map.put("component", to_string(table.name))
          |> put_contexts_binding(view)
      }
    })
  end

  defp admin_page_action(table, page_delta, view) do
    %{
      "name" => "query",
      "context" =>
        %{"query" => %{"@path" => table.query_path}, "pageDelta" => page_delta}
        |> Map.put("component", to_string(table.name))
        |> put_contexts_binding(view)
    }
  end

  # Catalog 3.47: a form bound to a context is part of the page (`inline`),
  # not a task opened from it.
  defp admin_record_panel(view, form) do
    %{
      "id" => "record_panel",
      "component" => "recordPanel",
      "mode" => %{"@path" => "/ui/panel/mode"},
      "title" => %{"@path" => "/ui/panel/title"},
      "recordId" => %{"@path" => "/ui/panel/record_id"},
      "children" =>
        Enum.map(form.fields, &"field_display_#{&1}") ++ ["form_section", "action_bar"]
    }
    |> maybe_put("inline", if(view.form_context, do: true))
  end

  defp admin_panel_descendants(view, form, options) do
    field_displays = Enum.map(form.fields, &admin_field_display(view, &1))

    form_section = %{
      "id" => "form_section",
      "component" => "formSection",
      "children" => form_field_children(view, form)
    }

    inputs =
      Enum.map(form.fields, fn field ->
        if searchable_select?(view, field) do
          searchable_select_components(view, field)
        else
          form_input(view, field, options)
        end
      end)

    errors = Enum.map(form.fields, &form_error/1)

    action_bar =
      %{
        "id" => "action_bar",
        "component" => "actionBar",
        "primaryLabel" => %{"@path" => "/ui/panel/primary_label"},
        "busy" => false,
        "action" => submit_action(view, "action_bar"),
        "children" => if(form.cancel_link, do: [], else: cancel_ids(view))
      }
      |> put_form_submit(view, form)

    # The bar's own prop: it paints the button and asks for nothing.
    action_bar =
      if ResolvedView.form_tone(view) == :danger,
        do: Map.put(action_bar, "destructive", true),
        else: action_bar

    field_displays ++
      [form_section | List.flatten(inputs) ++ errors ++ group_components(view, form)] ++
      [action_bar | if(form.cancel_link, do: [], else: cancel_components(view))]
  end

  # Catalog 3.100: a form's submit as the person goes through it
  # (AshA2ui.FormSubmit), each prop sent only when declared. The dialogs
  # take the editable document's wire shapes; the renderer fills in each
  # %{field} from /form, so the translation keeps it. A declared cancel link
  # replaces the stock Cancel button.
  defp put_form_submit(action_bar, view, form) do
    l10n = view.l10n
    fields = form.fields || []

    action_bar
    |> maybe_put("confirm", form_confirm(form.confirm_submit, l10n, fields))
    |> maybe_put("submitWorking", submit_working(form.submit_working, l10n, fields))
    |> maybe_put(
      "submitFailed",
      form.submit_failed &&
        form.submit_failed
        |> submit_failed(l10n, L10n.t(l10n, msg("Cancel")), fields)
        |> Map.put("messagePath", "/ui/panel/failed_message")
    )
    |> maybe_put("cancel", form_cancel(form.cancel_link, l10n))
    |> maybe_put("pinned", if(form.pin_action_bar, do: true))
    |> maybe_put(
      "required",
      if(form.submit_while_empty == false, do: %{"@path" => "/ui/panel/required"})
    )
  end

  defp form_confirm(nil, _l10n, _fields), do: nil

  defp form_confirm(confirm, l10n, fields) do
    %{
      "title" => kept_fields(l10n, confirm.title, fields),
      "cancelLabel" =>
        translate_declared(l10n, confirm.cancel_label) || L10n.t(l10n, msg("Cancel"))
    }
    |> maybe_put("body", confirm.body && kept_fields(l10n, confirm.body, fields))
    # Absent, the renderer says the bar's own submit label.
    |> maybe_put("confirmLabel", translate_declared(l10n, confirm.confirm_label))
  end

  defp form_cancel(nil, _l10n), do: nil

  defp form_cancel(link, l10n) do
    %{"label" => translate_declared(l10n, link.label) || L10n.t(l10n, msg("Cancel"))}
    |> maybe_put("href", link.href)
    |> maybe_put("pagePath", link.page && "/page/#{link.page}")
    |> maybe_put("live", link.live && Atom.to_string(link.live))
  end

  # A declared text translated in the metadata domain, each %{name} that
  # names one of `fields` kept for the renderer to fill in.
  defp kept_fields(l10n, text, fields) do
    names = AshA2ui.FormSubmit.placeholders(text)
    L10n.kept(l10n, text, Enum.filter(fields, &(to_string(&1) in names)))
  end

  defp admin_field_display(view, field) do
    display = %{
      "id" => "field_display_#{field}",
      "component" => "fieldDisplay",
      "label" => view.fields[field].label,
      # the view task's read-only display values (view_record writes them;
      # /form is the edit buffer and stays untouched in view mode)
      "value" => %{"@path" => "/ui/panel/record/#{field}"}
    }

    display
    |> put_mark(AshA2ui.Mark.sources(view.fields, [field]), field, "@path", "/ui/panel/record/")
    |> maybe_put("format", admin_display_format(view, field))
    |> put_link_binding(view, field, "/ui/panel/record/_links/#{field}")
    |> put_masked_binding(view, view.resource, field, %{
      "@path" => "/ui/panel/record/_masked/#{field}"
    })
    |> put_hidden_label(view, field)
  end

  # Catalog 3.12: the `masked` binding rides only on fields a field policy
  # covers — for a `source` field, any resource along the walk — so
  # surfaces over resources without field policies are byte-for-byte
  # unchanged. The value itself is the masked word when the field is
  # forbidden; the binding names the reason beside it (`AshA2ui.Masked`).
  defp put_masked_binding(component, view, resource, field, binding) do
    if masked_binding?(view, resource, field),
      do: Map.put(component, "masked", binding),
      else: component
  end

  defp masked_binding?(view, resource, field) do
    case view.fields[field] && view.fields[field].source do
      [_ | _] = source -> source_policies?(resource, source)
      _source -> field_policies_cover?(resource, field)
    end
  end

  defp field_policies_cover?(resource, field) do
    case Ash.Policy.Info.field_policies_for_field(resource, field) do
      nil -> false
      [] -> false
      _policies -> true
    end
  end

  # A `source` field is covered when any resource along its walk declares a
  # field policy for the step it reads: a forbidden relationship masks the
  # whole field, so does a forbidden leaf.
  defp source_policies?(resource, [attribute]), do: field_policies_cover?(resource, attribute)

  defp source_policies?(resource, [relationship | rest]) do
    if field_policies_cover?(resource, relationship) do
      true
    else
      case ResourceInfo.relationship(resource, relationship) do
        nil -> false
        rel -> source_policies?(rel.destination, rest)
      end
    end
  end

  # The optional format hint: boolean/datetime from the resolved widget,
  # number from the field type; text (the default) is omitted.
  defp admin_display_format(view, field), do: display_format(view, view.resource, field)

  # The FieldDisplay/column `format` of a field on `resource` (the surface's
  # resource for grids and panels, the context's for details).
  @datetime_types [
    Ash.Type.Date,
    Ash.Type.UtcDatetime,
    Ash.Type.UtcDatetimeUsec,
    Ash.Type.NaiveDatetime,
    Ash.Type.DateTime
  ]

  defp display_format(view, resource, field) do
    declared = view.fields[field]

    cond do
      AshA2ui.Links.link_field?(declared) and not resource_field?(resource, field) -> nil
      declared && declared.widget in [:check_box, :switch] -> "boolean"
      declared && declared.widget == :date_time_input -> "datetime"
      true -> type_format(attribute_type(resource, field))
    end
  end

  defp type_format(type) when type in @numeric_types, do: "number"
  defp type_format(type) when type in @datetime_types, do: "datetime"
  defp type_format(Ash.Type.Boolean), do: "boolean"
  defp type_format(_type), do: nil

  defp resource_field?(resource, field) do
    not is_nil(ResourceInfo.attribute(resource, field)) or
      not is_nil(ResourceInfo.calculation(resource, field)) or
      not is_nil(ResourceInfo.aggregate(resource, field))
  end

  # Admin details: the same Card/Column/heading shell as the basic
  # composition, with each field a FieldDisplay — typed formatting,
  # link-aware (`link` binds `/detail/<context>/_links/<field>`), and
  # list-aware (multi-line / bulleted text renders as a list).
  # Catalog 3.5: a `:detail` declaring an `alert` is drawn as one.
  defp admin_detail_components(view, %{component: %{alert: %AshA2ui.Alert{} = alert}} = detail) do
    path = detail.detail_path

    [
      %{
        "id" => "detail_#{detail.name}",
        "component" => "alertBanner",
        "variant" => to_string(alert.variant),
        "layout" => to_string(alert.layout)
      }
      |> maybe_put("title", alert.title && Label.translate(view.l10n, alert.title))
      |> put_alert_message(view, alert, path)
      |> maybe_put("linkHref", alert.link_href && %{"@path" => "#{path}/#{alert.link_href}"})
      |> maybe_put("linkLabel", alert.link_label && %{"@path" => "#{path}/#{alert.link_label}"})
      |> put_review_summary(detail, path)
    ]
  end

  defp admin_detail_components(view, detail) do
    base = "detail_#{detail.name}"
    resource = view.contexts[detail.context].resource
    receipts = receipt_sources(view, detail)
    marks = mark_sources(view, detail)

    fields =
      Enum.map(detail.fields, fn field ->
        %{
          "id" => "#{base}_field_#{field}",
          "component" => "fieldDisplay",
          "label" => detail_field_label(view, field),
          "value" => %{"@path" => "#{detail.detail_path}/#{field}"}
        }
        |> maybe_put("format", display_format(view, resource, field))
        |> put_link_binding(view, field, "#{detail.detail_path}/_links/#{field}")
        |> put_masked_binding(view, resource, field, %{
          "@path" => "#{detail.detail_path}/_masked/#{field}"
        })
        |> put_detail_badge(view, field, "#{detail.detail_path}/")
        |> put_detail_steps(view, field, "#{detail.detail_path}/")
        |> put_detail_review(view, field, "#{detail.detail_path}/")
        |> put_field_action(view, detail, field)
        |> put_receipt_action(view, receipts, field, "@path", "#{detail.detail_path}/")
        |> put_mark(marks, field, "@path", "#{detail.detail_path}/")
        |> put_edit(view, detail, field)
        |> put_preview(view, detail, field)
        |> put_mark_unsaved(view)
        |> put_empty_text(view, field, "@path", "#{detail.detail_path}/")
        |> put_field_note(view, field)
        |> put_field_help(view, field)
        |> put_hidden_label(view, field)
        |> maybe_put("hideWhenEmpty", hide_when_empty?(detail, field, marks) || nil)
      end)

    {heading_ids, heading} = detail_heading(view, detail, base)
    {record_ids, record} = chosen_record(view, detail, base, Enum.map(fields, & &1["id"]))

    [
      %{"id" => base, "component" => "Card", "child" => "#{base}_body"},
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" => heading_ids ++ record_ids
      }
      | heading ++ record ++ fields
    ]
  end

  # 3.85: the fields of a card that says in one line that there is no record
  # (`no_record_text`) are one child, drawn while there is one.
  defp chosen_record(_view, %{component: %{no_record_text: nil}}, _base, field_ids),
    do: {field_ids, []}

  defp chosen_record(view, %{component: component} = detail, base, field_ids) do
    none =
      case component.no_record_text do
        :default -> t(view, msg("Nothing is chosen."))
        text -> Label.translate(view.l10n, text)
      end

    {["#{base}_record"],
     [
       %{
         "id" => "#{base}_record",
         "component" => "chosenRecord",
         "record" => %{"@path" => detail.detail_path},
         "chosen" => %{"@path" => "/context/#{detail.context}/value"},
         "name" => %{"@path" => "#{detail.detail_path}/_record_name"},
         "child" => "#{base}_fields",
         "strings" => %{
           "none" => none,
           "unread" => t(view, msg("What is chosen could not be read.")),
           # The card puts the name in: it reads the record that is chosen when it draws.
           "shown" => t(view, msg("%{record} is shown."), record: "%{record}"),
           "unnamed" => t(view, msg("What is chosen is shown."))
         }
       },
       %{"id" => "#{base}_fields", "component" => "Column", "children" => field_ids}
     ]}
  end

  # Catalog 3.87: a table's field that is left out of a row while it has no value. A marked
  # field has something to say without one, its mark, so it is never left out.
  defp put_hide_empty(column, table, marks, field) do
    if field in table.component.hide_empty and channels(marks, field) == [],
      do: Map.put(column, "hideEmpty", true),
      else: column
  end

  # A marked field with no value still has something to say: its mark.
  defp hide_when_empty?(detail, field, marks),
    do: field in detail.component.hide_empty and channels(marks, field) == []

  # An alert's message: a record field's binding, or (catalog 3.42) the
  # declared text, translated; a text with a `message_link` is sent as its
  # parts instead (`messageLink`): the words around the link, split after
  # translation, and the link's words and address bound to the record.
  defp put_alert_message(banner, _view, %AshA2ui.Alert{message: nil}, _path), do: banner

  defp put_alert_message(banner, _view, %AshA2ui.Alert{message: field}, path)
       when is_atom(field),
       do: Map.put(banner, "message", %{"@path" => "#{path}/#{field}"})

  defp put_alert_message(banner, view, %AshA2ui.Alert{message_link: nil} = alert, _path),
    do: Map.put(banner, "message", AshA2ui.Alert.text(alert, view.l10n))

  defp put_alert_message(banner, view, %AshA2ui.Alert{message_link: link} = alert, path) do
    {before, rest} = alert |> AshA2ui.Alert.text(view.l10n) |> AshA2ui.Alert.split()

    Map.put(
      banner,
      "messageLink",
      %{
        "before" => before,
        "label" => %{"@path" => "#{path}/#{link.label}"},
        "href" => %{"@path" => "#{path}/#{link.href}"},
        "after" => rest
      }
      |> maybe_put("newTab", link.new_tab || nil)
    )
  end

  # Catalog 3.6: an alert's review summary: its link and count, computed
  # with the record (`AshA2ui.ReviewSummary`).
  defp put_review_summary(banner, %{component: %{review_summary: nil}}, _path), do: banner

  defp put_review_summary(banner, %{component: component}, path) do
    base = "#{path}/#{AshA2ui.ReviewSummary.key(component)}"

    Map.merge(banner, %{
      "count" => %{"@path" => "#{base}/count"},
      "linkHref" => %{"@path" => "#{base}/href"},
      "linkLabel" => %{"@path" => "#{base}/label"}
    })
  end

  defp table_suffix(view, table) do
    if ResolvedView.multi_table?(view), do: "_#{table.name}", else: ""
  end

  # Catalog 1.12: a badge field draws its value as a badge on a detail card,
  # each part bound to the `_badge_*` key a row layout's badge uses, under the
  # context's /detail path.
  defp put_detail_badge(display, view, field, base) do
    declared = view.fields[field]

    if ResolvedView.badge_field?(declared),
      do: put_badge_bindings(display, declared, base),
      else: display
  end

  # Catalog 1.17: a steps field draws its value as a numbered stepper,
  # bound to the normalized `_steps_<field>` list (see AshA2ui.Steps).
  defp put_detail_steps(display, view, field, base) do
    case view.fields[field] do
      %{steps: true} -> Map.put(display, "steps", %{"@path" => "#{base}_steps_#{field}"})
      _other -> display
    end
  end

  # Catalog 3.1: a review field binds how its value was filled in (state and
  # citation), the normalized `_review_<field>` (see AshA2ui.Review).
  defp put_detail_review(display, view, field, base) do
    case view.fields[field] do
      %{review: review} when not is_nil(review) ->
        Map.put(display, "review", %{"@path" => "#{base}_review_#{field}"})

      _other ->
        display
    end
  end

  # Catalog 3.2: a field action is a button beside the value, its entry
  # shaped like a dataGrid rowActions entry (label, action, context) and
  # sent the same way, as the ash_a2ui catalog's ashAction. The context
  # names the card and the field, never the Ash action (the server finds it
  # in the field's declaration); `actionVisible` binds whether the record
  # offers it.
  defp put_field_action(display, _view, %{component: %{world: :live}}, _field), do: display

  defp put_field_action(display, view, detail, field) do
    case view.fields[field] do
      %{field_action: action} when not is_nil(action) ->
        setting = Map.get(view.actions, action)
        base = detail.detail_path

        context =
          %{
            "component" => to_string(detail.name),
            "field" => to_string(field),
            "recordId" => %{"@path" => "#{base}/id"}
          }
          |> put_contexts_binding(view)

        entry =
          %{
            "label" => ResolvedView.action_label(view, action),
            "action" => "field_action",
            "context" => context
          }
          |> put_tone(setting && setting.tone)
          |> maybe_put("icon", setting && setting.icon)

        entry =
          if AshA2ui.Switch.toggle?(view.fields[field]),
            do: entry,
            else: entry |> put_ask(view, action, base) |> put_style(setting)

        put_field_action_control(display, view.fields[field], entry, base, field)

      _other ->
        display
    end
  end

  # Catalog 3.101: a switch's action is turned with the switch, which may be
  # turned while `_switch_<field>` (AshA2ui.Switch) says so; any other field
  # action is a button, offered while `_action_<field>` does.
  defp put_field_action_control(display, declared, entry, base, field) do
    if AshA2ui.Switch.toggle?(declared) do
      display
      |> Map.put("action", entry)
      |> Map.put("switch", true)
      |> Map.put("actionVisible", %{"@path" => "#{base}/#{AshA2ui.Switch.key(field)}"})
    else
      display
      |> Map.put("action", entry)
      |> Map.put("actionVisible", %{"@path" => "#{base}/_action_#{field}"})
    end
  end

  # Catalog 3.11: a field of an editable card opens as an input in place.
  # `edit` names the card, the field and the input (its kind, and a choice's
  # options); `editValue` binds the stored value the input starts from,
  # `editVisible` whether the record offers editing, `editDraft` the
  # person's unsaved change (`/ui/edits/<card>/values/<field>`, absent
  # while there is none) and `editError` a refused save's message for it.
  defp put_edit(display, view, %{editable: %{} = editable} = detail, field) do
    if field in editable.fields do
      base = detail.detail_path
      resource = view.contexts[detail.context].resource

      edit =
        %{
          "component" => to_string(detail.name),
          "field" => to_string(field),
          "recordId" => %{"@path" => "#{base}/id"}
        }
        |> Map.merge(field_edit_input(view, resource, detail, field))

      display
      |> Map.put("edit", edit)
      |> Map.put("editValue", %{"@path" => "#{base}/_edit_#{field}"})
      |> Map.put("editVisible", %{
        "@path" => "#{base}/#{edit_visible_key(editable, detail, field)}"
      })
      |> Map.put("editDraft", %{"@path" => "/ui/edits/#{detail.name}/values/#{field}"})
      |> Map.put("editError", %{"@path" => "/ui/edit_errors/#{detail.name}/#{field}"})
      |> put_edit_choice(detail, field)
    else
      display
    end
  end

  defp put_edit(display, _view, _detail, _field), do: display

  # Whether a field opens as an input follows its card, unless some of the
  # card's update actions do not accept it (`update_action_when`): then its
  # own flag, `_editable_<card>_<field>`.
  defp edit_visible_key(editable, detail, field) do
    if Map.has_key?(Map.get(editable, :partial, %{}), field),
      do: "_editable_#{detail.name}_#{field}",
      else: "_editable_#{detail.name}"
  end

  # Catalog 3.15: a recalculated field binds its value worked out again
  # with the unsaved changes applied (`/ui/preview/<context>/<field>`, a map
  # with its `value` and, for a steps field, its `steps`), absent while
  # there is none.
  defp put_preview(display, view, detail, field) do
    if field in ResolvedView.recalculated(view, detail.context),
      do: Map.put(display, "preview", %{"@path" => "/ui/preview/#{detail.context}/#{field}"}),
      else: display
  end

  # Catalog 3.96: a record choice binds its options (`/options/<card>.<field>`,
  # read as the actor; searched there) and the label of the record picked
  # (`/ui/edits/<card>/labels/<field>`, beside its value, absent while there
  # is none).
  defp put_edit_choice(display, detail, field) do
    if ResolvedView.edit_choice(detail, field) do
      display
      |> Map.put("editOptions", %{
        "@path" => "/options/#{ResolvedView.edit_choice_key(detail.name, field)}"
      })
      |> Map.put("editLabel", %{"@path" => "/ui/edits/#{detail.name}/labels/#{field}"})
    else
      display
    end
  end

  # The input an edited attribute takes, from its type: a choice of an
  # enum's or `one_of`'s values, a number, a date, else text. A field
  # edited through a relationship takes the related attribute's. A record
  # choice (catalog 3.96) is a record input: its search, when it declares
  # `option_search`, and the pick the server reads again.
  defp field_edit_input(view, resource, detail, field) do
    case ResolvedView.edit_choice(detail, field) do
      nil -> edit_input(view, resource, detail.editable.edits[field])
      source -> record_edit_input(view, detail, field, source)
    end
  end

  defp record_edit_input(view, detail, field, source) do
    key = ResolvedView.edit_choice_key(detail.name, field)

    %{
      "input" => "record",
      "select" => %{
        "action" => "option_select",
        "context" => %{"component" => to_string(detail.name), "field" => to_string(field)}
      },
      "noOptionsLabel" => L10n.t(view.l10n, msg("No matches"))
    }
    |> maybe_put(
      "search",
      if(source.search_fields != [],
        do: %{"action" => "option_search", "context" => %{"field" => key}}
      )
    )
  end

  defp edit_input(view, resource, edit) do
    {resource, attr} = ResolvedView.edit_target(resource, edit)

    case AshA2ui.TypeMapper.choices(resource, attr, view.l10n) do
      [_ | _] = choices ->
        %{
          "input" => "choice",
          "options" =>
            Enum.map(choices, fn {value, label} ->
              %{"value" => to_string(value), "label" => label}
            end)
        }

      [] ->
        %{"input" => edit_kind(resource, attr)}
    end
  end

  defp edit_kind(resource, attr) do
    case ResourceInfo.attribute(resource, attr) do
      %{type: type} -> type |> Ash.Type.get_type() |> edit_type_kind()
      nil -> "text"
    end
  end

  defp edit_type_kind(type) when type in [Ash.Type.Integer], do: "integer"
  defp edit_type_kind(type) when type in [Ash.Type.Decimal, Ash.Type.Float], do: "number"
  defp edit_type_kind(Ash.Type.Date), do: "date"
  defp edit_type_kind(_type), do: "text"

  # Catalog 3.37: the step bar, the page's last child.
  defp step_bar_children(%{step_bar: nil}), do: []
  defp step_bar_children(_view), do: [AshA2ui.StepBar.component_id()]

  defp step_bar_components(%{step_bar: nil}), do: []

  defp step_bar_components(%{step_bar: bar} = view) do
    actions =
      Enum.map(bar.actions, fn action ->
        %{action | tone: action.tone || ResolvedView.action_tone(view, action.run)}
      end)

    [
      AshA2ui.StepBar.component(
        %{bar | actions: actions},
        view.l10n,
        &step_bar_envelope(view, &1)
      )
    ]
  end

  # A step action that runs a row action: the invoke a row's own button
  # sends, on the selected row of its table.
  defp step_bar_envelope(view, action) do
    context =
      %{
        "action" => to_string(action.run),
        "recordId" => %{"@path" => AshA2ui.StepBar.selected_path(action.selection) <> "/id"},
        "component" => to_string(action.selection)
      }
      |> put_query_binding(view)
      |> put_contexts_binding(view)

    %{"label" => action.label, "action" => "invoke", "context" => context}
  end

  # Catalog 3.37: the addresses a step bar reads from a selected row. A
  # table is a plain map here (`table[:name]` is nil without one).
  defp step_bar_row_data(view, table, record),
    do: AshA2ui.StepBar.row_data(view.step_bar, table[:name], record)

  # Catalog 3.37: a `select_row` table's selected row, kept by the client
  # at /ui/selected/<table>, none at first.
  defp put_selected_rows(model, view) do
    case for(%{component: %{select_row: true}} = table <- view.tables, do: table.name) do
      [] -> model
      keys -> put_in(model, ["ui", "selected"], Map.new(keys, &{to_string(&1), nil}))
    end
  end

  defp put_select_row(grid, view, %{component: %{select_row: true}} = table) do
    Map.put(grid, "selectRow", %{
      "path" => AshA2ui.StepBar.selected_path(table.name),
      "label" => t(view, msg("Select")),
      "selectedLabel" => t(view, msg("Selected"))
    })
  end

  defp put_select_row(grid, _view, _table), do: grid

  # Catalog 3.11: the save bar, last in the page.
  defp save_bar_children(%{save_bar: nil}), do: []
  defp save_bar_children(_view), do: ["save_bar"]

  defp save_bar_components(%{save_bar: nil}), do: []

  defp save_bar_components(%{save_bar: bar} = view) do
    base = "/detail/#{bar.context}"

    context =
      %{"edits" => %{"@path" => "/ui/edits"}, "recordId" => %{"@path" => "#{base}/id"}}
      |> put_contexts_binding(view)

    [
      %{
        "id" => "save_bar",
        "component" => "saveBar",
        "saveLabel" => bar.save_label,
        "discardLabel" => bar.discard_label,
        "edits" => %{"@path" => "/ui/edits"},
        "record" => %{"@path" => base},
        "reviews" => save_bar_reviews(view, bar.context),
        "editReviews" => bar.edit_reviews,
        "action" => %{"action" => "save_changes", "context" => context}
      }
      |> maybe_put("message", bar.message)
      |> maybe_put("messageWaiting", bar.message_waiting)
      |> maybe_put("status", bar.status)
      |> maybe_put("statusOne", bar.status_one)
      |> maybe_put("statusReviewed", bar.status_reviewed)
      |> maybe_put("statusReviewedOne", bar.status_reviewed_one)
      |> maybe_put("domId", bar.id)
      |> maybe_put("confirm", save_bar_confirm(bar.confirm))
      |> maybe_put("showWhileWaiting", show_while_waiting(bar))
      |> maybe_put("showAlways", show_always(bar))
      |> maybe_put("messageSaved", bar.message_saved)
      |> maybe_put("leaveGuard", save_bar_leave_guard(bar.leave_guard))
      |> maybe_put("preview", save_bar_preview(view))
    ]
  end

  # Catalog 3.93: true, or the name of the record's field keeping the bar up.
  defp show_always(%{show_always: true}), do: true

  defp show_always(bar) do
    case AshA2ui.SaveBar.always_field(bar) do
      nil -> nil
      field -> to_string(field)
    end
  end

  # Catalog 3.93: the dialog a link out of the page opens while a change
  # waits under the bar, worded as an editable document's (3.31). Its words
  # were translated when the view resolved.
  defp save_bar_leave_guard(nil), do: nil

  defp save_bar_leave_guard(guard) do
    %{
      "title" => guard.title,
      "keepLabel" => guard.keep_label,
      "discardLabel" => guard.discard_label
    }
    |> maybe_put("body", guard.body)
  end

  # Catalog 3.15: the envelope the bar sends whenever the unsaved changes
  # change, for the server to work out the recalculated fields with them.
  # Only on a surface with recalculated fields.
  defp save_bar_preview(%{recalculated: recalculated}) when map_size(recalculated) == 0, do: nil

  defp save_bar_preview(view) do
    context = put_contexts_binding(%{"edits" => %{"@path" => "/ui/edits"}}, view)
    %{"action" => "preview_changes", "context" => context}
  end

  # Catalog 3.14: true, or the name of the record's field gating it.
  defp show_while_waiting(%{show_while_waiting: true}), do: true

  defp show_while_waiting(bar) do
    case AshA2ui.SaveBar.show_field(bar) do
      nil -> nil
      field -> to_string(field)
    end
  end

  # The fields under review the bar counts: every `review` field of a
  # detail of its context, with the card showing it.
  defp save_bar_reviews(view, context) do
    for detail <- view.details,
        detail.context == context,
        field <- detail.fields,
        match?(%{review: review} when not is_nil(review), view.fields[field]),
        uniq: true,
        do: %{"component" => to_string(detail.name), "field" => to_string(field)}
  end

  defp save_bar_confirm(nil), do: nil

  defp save_bar_confirm(confirm) do
    %{
      "title" => confirm.title,
      "cancelLabel" => confirm.cancel_label,
      "saveLabel" => confirm.save_label,
      "thenWhenClear" => confirm.then_when_clear
    }
    |> maybe_put("titleOne", confirm.title_one)
    |> maybe_put("message", confirm.message)
    |> maybe_put("messageOne", confirm.message_one)
    |> maybe_put("thenLabel", confirm.then_action && confirm.then_label)
    |> maybe_put("then", if(confirm.then_action, do: true))
    |> maybe_put("thenVisible", then_visible(confirm))
  end

  # 3.105: a confirm choosing its action per record names the record's
  # computed offer, so a renderer reads it as a declared `then_visible`.
  defp then_visible(%{then_action: action, then_action_when: [_ | _]}) when action != nil,
    do: AshA2ui.SaveBar.then_offered_key()

  defp then_visible(confirm), do: confirm.then_visible && to_string(confirm.then_visible)

  defp put_badge_bindings(display, %{name: field, badge_tones: tones, badge_help: help}, base) do
    display
    |> Map.put("badge", %{"@path" => "#{base}_badge_#{field}"})
    |> maybe_put("badgeTone", if(tones != [], do: %{"@path" => "#{base}_badge_tone_#{field}"}))
    |> maybe_put("badgeHelp", if(help != [], do: %{"@path" => "#{base}_badge_help_#{field}"}))
  end

  # Catalog 3.101: the field's help, an info mark beside its label. An
  # argument's help is its form input's, never a card's.
  defp put_field_help(display, view, field) do
    case view.fields[field] do
      %{help: help} when is_binary(help) and not is_map_key(view.arguments, field) ->
        Map.put(display, "help", Label.translate(view.l10n, help))

      _none ->
        display
    end
  end

  defp put_field_note(display, view, field) do
    case view.fields[field] do
      %{note: note} when is_binary(note) ->
        Map.put(display, "note", Label.translate(view.l10n, note))

      _none ->
        display
    end
  end

  # Catalog 3.68: the label is the value's name, and is not drawn.
  defp put_hidden_label(display, view, field) do
    case view.fields[field] do
      %{hide_label: true} -> Map.put(display, "hideLabel", true)
      _drawn -> display
    end
  end

  defp put_empty_text(display, view, field, binding, base) do
    case view.fields[field] do
      %{empty_text: text} when is_binary(text) ->
        Map.put(display, "emptyText", Label.translate(view.l10n, text))

      # Catalog 3.82: the record's own words for a value that it does not have.
      %{empty_text: {:calc, _name}} ->
        Map.put(display, "emptyReason", %{binding => "#{base}_empty_#{field}"})

      _none ->
        display
    end
  end

  # Root order: the optional surface title
  # (`surface_title`, emitted only when the declaration carries one) leads,
  # then the record-task panel (`form_slot`) — opening a create/view/edit
  # task puts the form front-and-center instead of below every table (the
  # visibility gate keeps it out of the browse layout, so the position only
  # matters when a task is open) — and the feedback region (`status_text`,
  # the single authoritative outcome line bound to /ui/feedback/message)
  # follows: a near-action home, above the tables, so an invoke success or
  # refusal is on screen without scrolling to the page bottom (the audit's
  # offscreen-feedback finding; the panel-first ordering carries it into
  # view when a task is
  # open). Tables/details follow.
  defp root_children(view, form) do
    context_children =
      for name <- view.context_order, view.contexts[name].picker, do: "context_#{name}"

    {component_children, _wrappers} = basic_section_children(view)

    form_child = if form, do: ["form_slot"], else: []

    title_child(view) ++
      world_notice_children(view) ++
      form_child ++
      ["status_text"] ++
      context_children ++
      diagram_children(view) ++ component_children ++ ["action_result_panel"]
  end

  defp basic_section_children(view) do
    view
    |> basic_pairs()
    |> with_baseline_notes(view)
    |> group_sections(view)
  end

  defp basic_pairs(view),
    do: Enum.map(view.components, &{&1, component_root_children(view, &1)})

  # The title child — present exactly when surface_title_components/1
  # emits the component (the same guard, so the two can never disagree).
  defp title_child(view) do
    if is_binary(view.title) and view.title != "", do: ["surface_title"], else: []
  end

  # A board's lanes share one root child, the board container, placed at
  # its first lane.
  defp component_root_children(view, %{name: :table, display: :board} = component) do
    table = Enum.find(view.tables, &(&1.component == component))

    case AshA2ui.Board.template_lanes(view.tables, table.section.template) do
      [^table | _rest] -> [board_id(table)]
      _later_lane -> []
    end
  end

  defp component_root_children(view, %{name: :table} = component) do
    table = Enum.find(view.tables, &(&1.component == component))
    sfx = table_suffix(view, table)

    if component.hide_when_empty,
      do: [table_gate_id(sfx)],
      else: table_root_ids(view, table, sfx)
  end

  defp component_root_children(_view, %{name: :detail} = component),
    do: [detail_root_id(component)]

  defp component_root_children(_view, %{name: :report} = component),
    do: ["report_#{AshA2ui.Component.key(component)}"]

  defp component_root_children(_view, %{name: :chart} = component),
    do: ["chart_#{AshA2ui.Component.key(component)}"]

  defp component_root_children(_view, %{name: :tape} = component), do: [tape_id(component)]
  defp component_root_children(_view, %{name: :receipt} = component), do: [receipt_id(component)]

  defp component_root_children(_view, %{name: :log_tail} = component),
    do: [log_tail_id(component)]

  defp component_root_children(_view, %{name: :tree} = component), do: [tree_id(component)]
  defp component_root_children(_view, %{name: :diff} = component), do: [diff_id(component)]
  defp component_root_children(_view, %{name: :graph} = component), do: [graph_id(component)]

  defp component_root_children(_view, _form), do: []

  # Catalog 3.106: a `hide_when_empty` card sits in a zero-or-one List over
  # its record's `_record_shown`, so it leaves the surface while its context
  # has no record, in every catalog, as a table's gate does.
  defp detail_root_id(%{hide_when_empty: true} = component),
    do: "detail_gate_#{AshA2ui.Component.key(component)}"

  defp detail_root_id(component), do: "detail_#{AshA2ui.Component.key(component)}"

  defp detail_gate_components(%{component: %{hide_when_empty: true} = component} = detail) do
    [
      %{
        "id" => detail_root_id(component),
        "component" => "List",
        "children" => %{
          "componentId" => "detail_#{detail.name}",
          "path" => detail_gate_path(detail)
        }
      }
    ]
  end

  defp detail_gate_components(_detail), do: []

  defp detail_gate_path(detail),
    do: "#{detail.detail_path}/#{ResolvedView.record_shown_key()}"

  # Catalog 3.106: the path a component's gate is templated over, or nil
  # for a component that is always drawn.
  defp gate_path(view, %{name: :table, hide_when_empty: true} = component) do
    case Enum.find(view.tables, &(&1.component == component)) do
      nil -> nil
      table -> Experience.rows_visible_path(view, table)
    end
  end

  defp gate_path(view, %{name: :detail, hide_when_empty: true} = component) do
    case Enum.find(view.details, &(&1.component == component)) do
      nil -> nil
      detail -> detail_gate_path(detail)
    end
  end

  defp gate_path(_view, _component), do: nil

  # Catalog 3.106: a run of components that share a section (or one without
  # a section), and the gates of its components when every one of them has
  # one and one of them is a card: the section is shown while any is open. `nil` for a run with a
  # component that is always drawn.
  defp section_runs(pairs, view) do
    pairs
    |> Enum.reject(fn {_component, ids} -> ids == [] end)
    |> Enum.chunk_by(fn {component, _ids} -> Map.get(component, :section) end)
    |> Enum.flat_map(fn [{first, _ids} | _rest] = run ->
      components = Enum.map(run, &elem(&1, 0))

      case Map.get(first, :section) do
        nil ->
          Enum.map(components, &{[&1], nil, gates(view, [&1])})

        _section ->
          [{components, "section_#{AshA2ui.Component.key(first)}", gates(view, components)}]
      end
    end)
  end

  # Only a run with a card that follows its record (3.106) is gated, so a
  # section of tables declaring `hide_when_empty` keeps its heading as it
  # did before.
  defp gates(view, components) do
    paths = Enum.map(components, &gate_path(view, &1))

    if Enum.all?(paths, &is_binary/1) and Enum.any?(components, &(&1.name == :detail)),
      do: Enum.uniq(paths)
  end

  # The entityPage's `sectionGates`: each section wrapper whose components
  # are all gated, with their gates.
  defp put_section_gates(root, runs) do
    gates =
      for {_components, wrapper, [_ | _] = paths} <- runs,
          is_binary(wrapper),
          into: %{},
          do: {wrapper, paths}

    if gates == %{}, do: root, else: Map.put(root, "sectionGates", gates)
  end

  defp table_root_ids(view, %{component: component} = table, sfx) do
    [heading_id(table, sfx)] ++
      child_if(query_controls?(table), "query#{sfx}_controls") ++
      create_button_ids(view, table, sfx) ++
      child_if(AshA2ui.Bulk.enabled?(table), AshA2ui.Bulk.toolbar_id(sfx)) ++
      child_if(AshA2ui.Calendar.calendar?(table), "calendar#{sfx}") ++
      card_header_ids(component, sfx) ++
      [collection_id(table, sfx)] ++
      empty_state_ids(view, table, sfx) ++
      child_if(table_footer(view, table), "table#{sfx}_card_footer") ++
      child_if(table.query, "query#{sfx}_pagination") ++
      child_if(table.export, "export#{sfx}_controls")
  end

  # `hide_when_empty`: the table's root children sit in a zero-or-one List
  # over its `_rows_visible` sentinel (see AshA2ui.Experience), so the
  # table, its headings and its empty state leave the surface while its
  # read is empty, in every catalog. The template is a Column of the ids
  # the table would otherwise put in the root.
  defp table_gate_id(sfx), do: "table_gate#{sfx}"

  defp table_gate_components(view, table, sfx, ids) do
    if table.component.hide_when_empty do
      [
        %{
          "id" => table_gate_id(sfx),
          "component" => "List",
          "children" => %{
            "componentId" => "#{table_gate_id(sfx)}_body",
            "path" => Experience.rows_visible_path(view, table)
          }
        },
        %{"id" => "#{table_gate_id(sfx)}_body", "component" => "Column", "children" => ids}
      ]
    else
      []
    end
  end

  defp collection_id(table, sfx) do
    if AshA2ui.Matrix.matrix?(table), do: "matrix#{sfx}", else: "records_list#{sfx}"
  end

  # `[id]` when the feature is present (truthy), `[]` otherwise.
  defp child_if(present, _id) when present in [nil, false], do: []
  defp child_if(_present, id), do: [id]

  # The result panel displays map-returning generic action results: a Column
  # wrapping a Text bound to /ui/feedback/resultText (see
  # topics/data-model-conventions). Empty text renders nothing.
  defp action_result_components do
    [
      %{
        "id" => "action_result_panel",
        "component" => "Column",
        "children" => ["action_result_text"]
      },
      %{
        "id" => "action_result_text",
        "component" => "Text",
        "text" => %{"@path" => "/ui/feedback/resultText"}
      }
    ]
  end

  # --- experience-layer affordances ---

  # The create affordance (only when the view declares a create action):
  # a Button dispatching `start_create`, placed right after the query
  # controls. A related table lists another resource's records, so the
  # surface's create affordance does not belong under it.
  defp create_button_ids(view, table, sfx) do
    if create_affordance?(view, table), do: ["create#{sfx}_button"], else: []
  end

  defp create_button_components(view, table, sfx) do
    if create_affordance?(view, table) do
      [
        %{
          "id" => "create#{sfx}_button",
          "component" => "Button",
          "variant" => "primary",
          "child" => "create#{sfx}_text",
          "action" => ash_action("start_create", %{}, "create#{sfx}_button")
        },
        %{
          "id" => "create#{sfx}_text",
          "component" => "Text",
          "text" => Experience.create_label(view)
        }
      ]
    else
      []
    end
  end

  @doc false
  # Whether `table` draws the surface's create button. Shared with
  # `AshA2ui.Manifest`.
  def create_affordance?(view, table),
    do: not is_nil(view.create_action) and not related_table?(view, table)

  # A related table (`resource` on the component) is a read-only view of
  # another resource's records, scoped by a context: the surface's task
  # panel (create / view / edit) works on the surface's own resource, so
  # neither its create affordance nor its View/Edit row controls apply.
  defp related_table?(view, table), do: table.resource != view.resource

  # The per-table empty state: a zero-or-one List over the root
  # `_empty_visible` sentinel (see AshA2ui.Experience) rendering the
  # "No <resource> records yet." Text — toggled by every records rewrite.
  defp empty_state_ids(_view, _table, sfx), do: ["empty_state#{sfx}"]

  defp empty_state_components(view, table, sfx) do
    [
      %{
        "id" => "empty_state#{sfx}",
        "component" => "List",
        "children" => %{
          "componentId" => "empty_state#{sfx}_text",
          "path" => Experience.empty_visible_path(view, table)
        }
      },
      %{
        "id" => "empty_state#{sfx}_text",
        "component" => "Text",
        "text" => %{"@path" => "_empty_message#{sfx}"}
      }
    ]
  end

  # Single-table headings show the humanized resource name (frozen); each
  # multi-table section is headed by its humanized component name — except
  # the expanded tables of a dynamic table set, which are headed by their
  # section record's label (see AshA2ui.Sections).
  defp table_components(view, table, sfx) do
    heading =
      case Map.get(table, :section) do
        %{label: label} ->
          label

        _not_a_section ->
          if ResolvedView.multi_table?(view) or table.component.label,
            do: AshA2ui.Experience.component_label(view, table.component, table.name),
            else: Label.translate(view.l10n, Label.resource_name(view.resource))
      end

    group_header_components(table, sfx) ++
      [
        %{
          "id" => "table_heading#{sfx}",
          "component" => "Text",
          "text" => heading(2, basic_table_label(table, heading))
        }
        | card_header_components(view, table.component, sfx) ++
            collection_components(view, table, sfx)
      ] ++ table_footer_components(view, table, sfx) ++ bulk_toolbar_components(view, table, sfx)
  end

  # Catalog 3.97: a table whose query's presets name it (`table_label`)
  # carries `presetLabel`, bound to `<query>/tableLabel`, which the runner
  # writes for the selected preset ("" for a preset without a name). The
  # renderer prefers it, and falls back to the literal `label`.
  defp preset_label_binding(table) do
    if table.query != nil and AshA2ui.Query.table_labels?(table.query),
      do: %{"@path" => "#{table.query_path}/tableLabel"}
  end

  # The basic heading is one Text, with no fallback between a binding and a
  # literal: it binds the preset's name only when every state of the query
  # has one (every preset names the table and a default_preset rules out
  # "All"); otherwise it keeps the literal heading. A section never gets
  # here with a named query (the verifier refuses one).
  defp basic_table_label(table, static) do
    if Map.get(table, :section) == nil and table.query != nil and
         AshA2ui.Query.every_state_named?(table.query),
       do: %{"@path" => "#{table.query_path}/tableLabel"},
       else: static
  end

  # A group of a list grouped by its own rows (`from_rows? true`) is headed
  # by a Row: its heading and its total (`/_lane_total_<group>`), as a board
  # lane is. Every other table's root child is its heading Text.
  defp heading_id(%{section: %{rows?: true}}, sfx), do: "group#{sfx}_header"
  defp heading_id(_table, sfx), do: "table_heading#{sfx}"

  defp group_header_components(%{section: %{rows?: true}} = table, sfx) do
    [
      %{
        "id" => "group#{sfx}_header",
        "component" => "Row",
        "align" => "center",
        "children" => ["table_heading#{sfx}", "group#{sfx}_total"]
      },
      %{
        "id" => "group#{sfx}_total",
        "component" => "Text",
        "text" => %{"@path" => AshA2ui.Board.total_path(table)},
        "variant" => "caption"
      }
    ]
  end

  defp group_header_components(_table, _sfx), do: []

  # A table's collection: the templated records list, or a matrix's grid
  # (see AshA2ui.Matrix).
  defp collection_components(view, %{matrix: %{} = matrix} = table, sfx) do
    cond do
      matrix.beside == [] -> AshA2ui.Matrix.components(table, sfx)
      Experience.admin?(view) -> [matrix_grid(view, table, sfx)]
      true -> marked_matrix_components(view, table, sfx)
    end
  end

  defp collection_components(_view, table, sfx) do
    [
      %{
        "id" => "records_list#{sfx}",
        "component" => "List",
        "children" => %{"componentId" => "record_row#{sfx}", "path" => table.records_path}
      }
    ]
  end

  # Catalog 3.65: a matrix whose cells have something beside their text, bound
  # whole. A cell's receipt is selected by the address it carries.
  defp matrix_grid(view, %{matrix: matrix} = table, sfx) do
    component = %{
      "id" => collection_id(table, sfx),
      "component" => "matrixGrid",
      "label" => Experience.collection_label(view, table),
      "matrix" => %{"@path" => AshA2ui.Matrix.path(table)},
      "beside" => Enum.map(matrix.beside, &to_string/1),
      "strings" => %{"unknown" => t(view, msg("Not known"))}
    }

    # Catalog 3.83: the heading over the headings of the rows is the column's name.
    component =
      if match?(%{hide_label: true}, view.fields[matrix.row_field]),
        do: Map.put(component, "hideCorner", true),
        else: component

    if cell_receipts?(view, table) do
      [%{context: context} | _same] = view.receipts

      Map.put(component, "receipt", %{
        "label" => receipt_button_label(view, matrix.cell_field),
        "action" => "context_select",
        "context" => receipt_context(view, %{"context" => to_string(context)})
      })
    else
      component
    end
  end

  defp cell_receipts?(view, %{matrix: matrix} = table),
    do:
      :receipt in matrix.beside and Map.has_key?(receipt_sources(view, table), matrix.cell_field)

  # The basic composition has its text in each cell, and under it the words of
  # what is beside it. The heading of a row has none of those.
  defp marked_matrix_components(view, %{matrix: matrix} = table, sfx) do
    cell = "#{collection_id(table, sfx)}_cell"

    texts =
      for channel <- AshA2ui.Mark.channels(), channel == :mark or channel in matrix.beside do
        %{
          "id" => "#{cell}_#{channel}",
          "component" => "Text",
          "text" => %{"@path" => "#{channel}/label"},
          "variant" => "caption"
        }
      end

    {receipt_ids, receipt} =
      if cell_receipts?(view, table),
        do: basic_receipt_slot(view, matrix.cell_field, cell, "receipt"),
        else: {[], []}

    Enum.flat_map(AshA2ui.Matrix.components(table, sfx), fn
      %{"id" => ^cell} = text ->
        [
          %{
            "id" => cell,
            "component" => "Column",
            "children" => ["#{cell}_text" | Enum.map(texts, & &1["id"])] ++ receipt_ids
          },
          %{text | "id" => "#{cell}_text"}
          | texts ++ receipt
        ]

      other ->
        [other]
    end)
  end

  # The bulk-action toolbar above the list (tables with bulk_actions only;
  # see AshA2ui.Bulk). Its action contexts carry the usual query/contexts
  # bindings, like row-action invokes.
  defp bulk_toolbar_components(view, table, sfx) do
    if AshA2ui.Bulk.enabled?(table) do
      AshA2ui.Bulk.toolbar_components(
        table,
        sfx,
        fn context -> context |> put_query_binding(view) |> put_contexts_binding(view) end,
        &ResolvedView.action_label(view, &1),
        view.l10n,
        &bulk_prompt_components(view, table, &1, &2, &3),
        &ResolvedView.action_tone(view, &1)
      )
    else
      []
    end
  end

  # A bulk action with prompt_fields asks once for the whole run: a Modal
  # (`<id>_modal`) whose trigger, the toolbar button, sends `prompt` with
  # `"bulk": true` (the server clears /prompt/values/<action> and /errors),
  # and whose content holds the prompt's inputs, bound to the same
  # /prompt/values/<action>/<field> paths a row prompt uses, and a Confirm
  # Button sending `bulk_invoke` with the selection and `"values"`. Every
  # selected record gets the same values. nil for an action without a
  # prompt (a plain toolbar button).
  defp bulk_prompt_components(view, table, action, base, context) do
    case Map.get(view.actions, action) do
      %{prompt_fields: [_ | _]} = setting ->
        {field_children, field_components} = prompt_field_components(view, action, base)
        label = ResolvedView.action_label(view, action)

        components =
          [
            %{
              "id" => "#{base}_button",
              "component" => "Button",
              "child" => "#{base}_text",
              "action" =>
                ash_action(
                  "prompt",
                  %{
                    "action" => to_string(action),
                    "component" => to_string(table.name),
                    "bulk" => true
                  },
                  "#{base}_button"
                )
            }
            |> put_button_tone(setting.tone),
            %{"id" => "#{base}_text", "component" => "Text", "text" => label},
            %{
              "id" => "#{base}_modal",
              "component" => "Modal",
              "trigger" => "#{base}_button",
              "content" => "#{base}_prompt"
            },
            %{
              "id" => "#{base}_prompt",
              "component" => "Column",
              "children" =>
                ["#{base}_prompt_title" | field_children] ++ ["#{base}_confirm_button"]
            },
            %{
              "id" => "#{base}_prompt_title",
              "component" => "Text",
              "text" => heading(3, prompt_title(view, action, setting))
            }
          ] ++
            field_components ++
            [
              %{
                "id" => "#{base}_confirm_button",
                "component" => "Button",
                "variant" => "primary",
                "child" => "#{base}_confirm_text",
                "action" =>
                  ash_action(
                    "bulk_invoke",
                    Map.put(context, "values", %{"@path" => "/prompt/values/#{action}"}),
                    "#{base}_confirm_button"
                  )
              }
              |> put_button_tone(setting.tone),
              %{
                "id" => "#{base}_confirm_text",
                "component" => "Text",
                "text" => label
              }
            ]

        {"#{base}_modal", components}

      _no_prompt ->
        nil
    end
  end

  # --- boards (display :board) ---

  # A board renders its template's lanes side by side: the container Column
  # (`board_<template>`: an h2 heading, the create affordance, and a Row of
  # lane Columns). Every lane Column carries layout weight 1, so the lanes
  # share the board's width equally instead of sizing to their cards (a
  # horizontal List wraps each child in an inline-block that shrinks to its
  # content). The AshA2ui merged catalog scrolls the lanes Row inside the
  # board below a minimum lane width (see priv/js/ash_a2ui_catalog.js and
  # `--a2ui-board-lane-min-width`). Each lane Column (`lane<sfx>`) holds a
  # header Row (the lane heading Text plus its total, bound to
  # `/_lane_total_<lane>`), the lane's query controls when its query
  # declares any, the card list, the empty state, the pagination and the
  # export controls. Card rows, row actions, visibility slots and the query
  # buttons are the list composition's, under the lane's runtime suffix.
  defp board_components(view) do
    view.tables
    |> Enum.filter(&AshA2ui.Board.lane?/1)
    |> Enum.flat_map(&board_lane_components(view, &1))
  end

  defp board_lane_components(view, table) do
    sfx = table_suffix(view, table)
    controls? = query_controls?(table)

    lane = %{
      "id" => "lane#{sfx}",
      "component" => "Column",
      "weight" => 1,
      "children" => lane_children(view, table, sfx, controls?)
    }

    header =
      lane_header_components(table, sfx) ++
        [
          %{
            "id" => "lane#{sfx}_total",
            "component" => "Text",
            "text" => %{"@path" => AshA2ui.Board.total_path(table)},
            "variant" => "caption"
          },
          %{
            "id" => "records_list#{sfx}",
            "component" => "List",
            "children" => %{"componentId" => "record_row#{sfx}", "path" => table.records_path}
          }
        ]

    controls = if controls?, do: query_control_components(view, table, sfx), else: []

    board_container_components(view, table) ++
      [lane | header] ++
      controls ++
      pagination_components(view, table, sfx) ++
      table_export_components(view, table, sfx) ++
      table_descendants(view, table, sfx) ++
      empty_state_components(view, table, sfx)
  end

  # A lane's header Row: its heading (h3) and total. A swimlaned board's
  # cell is headed by its stage column and its swimlane row instead, so its
  # header holds the cell total alone.
  defp lane_header_components(%{section: %{swimlane: %{}}}, sfx) do
    [
      %{
        "id" => "lane#{sfx}_header",
        "component" => "Row",
        "align" => "center",
        "children" => ["lane#{sfx}_total"]
      }
    ]
  end

  defp lane_header_components(table, sfx) do
    [
      %{
        "id" => "lane#{sfx}_header",
        "component" => "Row",
        "align" => "center",
        "children" => ["table_heading#{sfx}", "lane#{sfx}_total"]
      },
      %{
        "id" => "table_heading#{sfx}",
        "component" => "Text",
        "text" => heading(3, table.section.label)
      }
    ]
  end

  # The container is emitted once, with the template's first lane (on a
  # swimlaned board, its first cell).
  defp board_container_components(view, %{section: %{swimlane: %{}}} = table) do
    case AshA2ui.Board.template_lanes(view.tables, table.section.template) do
      [^table | _rest] = cells -> swimlane_board_components(view, table, cells)
      _later_cell -> []
    end
  end

  defp board_container_components(view, table) do
    case AshA2ui.Board.template_lanes(view.tables, table.section.template) do
      [^table | _rest] = lanes ->
        template = table.section.template
        board = board_id(table)

        [
          %{
            "id" => board,
            "component" => "Column",
            "children" =>
              ["#{board}_heading"] ++
                create_button_ids(view, table, "_#{template}") ++ ["#{board}_lanes"]
          },
          %{
            "id" => "#{board}_heading",
            "component" => "Text",
            "text" => heading(2, Label.resolve(view.l10n, nil, template))
          },
          %{
            "id" => "#{board}_lanes",
            "component" => "Row",
            "align" => "start",
            "children" => Enum.map(lanes, &"lane#{table_suffix(view, &1)}")
          }
        ] ++ create_button_components(view, table, "_#{template}")

      _later_lane ->
        []
    end
  end

  defp board_id(table), do: "board_#{table.section.template}"

  # A swimlaned board keeps the stage columns side by side and splits
  # vertically into swimlane rows. `board_<template>_lanes` is a Column
  # (inside the merged catalog's scroll frame): first
  # `board_<template>_stages`, a Row of stage Columns (`stage_<lane>`, weight
  # 1, each with a header Row of the stage heading and its
  # `/_lane_total_<lane>` total), then one `swimlane_<swimlane>` Column per
  # swimlane: a header Row (`swimlane_<swimlane>_heading` h3 and the
  # `/_swimlane_total_<swimlane>` total) over `swimlane_<swimlane>_cells`, a
  # Row of the swimlane's cell Columns (`lane_<cell>`) at weight 1, so each
  # cell sits under its stage. The swimlane's tone is data
  # (`/_swimlane_tone_<swimlane>`): the basic catalog has no colour props,
  # and the merged catalog paints the row from it.
  defp swimlane_board_components(view, table, cells) do
    template = table.section.template
    board = board_id(table)
    {rows, columns} = AshA2ui.Board.grid(cells)

    container = [
      %{
        "id" => board,
        "component" => "Column",
        "children" =>
          ["#{board}_heading"] ++
            create_button_ids(view, table, "_#{template}") ++ ["#{board}_lanes"]
      },
      %{
        "id" => "#{board}_heading",
        "component" => "Text",
        "text" => heading(2, Label.resolve(view.l10n, nil, template))
      },
      %{
        "id" => "#{board}_lanes",
        "component" => "Column",
        "children" =>
          ["#{board}_stages"] ++
            Enum.map(rows, fn {swimlane, _cells} -> "swimlane_#{swimlane}" end)
      },
      %{
        "id" => "#{board}_stages",
        "component" => "Row",
        "align" => "start",
        "children" => Enum.map(columns, fn {lane, _cells} -> "stage_#{lane}" end)
      }
    ]

    stages = Enum.flat_map(columns, fn {lane, [cell | _rest]} -> stage_components(lane, cell) end)

    swimlanes =
      Enum.flat_map(rows, fn {swimlane, [cell | _rest] = row_cells} ->
        swimlane_components(view, swimlane, cell.section.swimlane, row_cells)
      end)

    container ++ stages ++ swimlanes ++ create_button_components(view, table, "_#{template}")
  end

  defp stage_components(lane, cell) do
    [
      %{
        "id" => "stage_#{lane}",
        "component" => "Column",
        "weight" => 1,
        "children" => ["stage_#{lane}_header"]
      },
      %{
        "id" => "stage_#{lane}_header",
        "component" => "Row",
        "align" => "center",
        "children" => ["stage_#{lane}_heading", "stage_#{lane}_total"]
      },
      %{
        "id" => "stage_#{lane}_heading",
        "component" => "Text",
        "text" => heading(3, cell.section.label)
      },
      %{
        "id" => "stage_#{lane}_total",
        "component" => "Text",
        "text" => %{"@path" => AshA2ui.Board.stage_total_path(lane)},
        "variant" => "caption"
      }
    ]
  end

  defp swimlane_components(view, name, swimlane, cells) do
    id = "swimlane_#{name}"

    [
      %{
        "id" => id,
        "component" => "Column",
        "children" => ["#{id}_header", "#{id}_cells"]
      },
      %{
        "id" => "#{id}_header",
        "component" => "Row",
        "align" => "center",
        "children" => ["#{id}_heading", "#{id}_total"]
      },
      %{
        "id" => "#{id}_heading",
        "component" => "Text",
        "text" => heading(3, swimlane.label)
      },
      %{
        "id" => "#{id}_total",
        "component" => "Text",
        "text" => %{"@path" => AshA2ui.Board.swimlane_total_path(name)},
        "variant" => "caption"
      },
      %{
        "id" => "#{id}_cells",
        "component" => "Row",
        "align" => "start",
        "children" => Enum.map(cells, &"lane#{table_suffix(view, &1)}")
      }
    ]
  end

  defp lane_children(view, table, sfx, controls?) do
    ["lane#{sfx}_header"] ++
      ((controls? && ["query#{sfx}_controls"]) || []) ++
      ["records_list#{sfx}"] ++
      empty_state_ids(view, table, sfx) ++
      ((table.query && ["query#{sfx}_pagination"]) || []) ++
      ((table.export && ["export#{sfx}_controls"]) || [])
  end

  # Tables and lanes show query controls only when there is something to
  # control: a query used for page size or default sort alone adds no Card
  # (it would hold nothing but Apply). Presets drawn as tabs (`tabs?`) stand
  # outside the controls, so they leave nothing in them.
  defp query_controls?(table, tabs? \\ false)

  defp query_controls?(%{query: nil}, _tabs?), do: false

  defp query_controls?(%{query: query}, tabs?) do
    query.search_fields != [] or (preset_picker?(query) and not tabs?) or
      filter_pickers(query) != [] or query.range_filters != []
  end

  # --- calendars (display :calendar) ---

  # A calendar is a queried table whose read covers the visible window (see
  # AshA2ui.Calendar). The basic composition keeps the table's own list,
  # rows, pagination and empty state, and adds the window controls above
  # the list (`calendar<sfx>`, a Column):
  #
  #   * a nav Row: Previous / the window label / Next / Today, each a
  #     `query` Button (`windowDelta` -1/+1, `anchor` "today");
  #   * on month and week calendars, the days of the window that hold
  #     records (a horizontal List over `/query/<table>/window/marks`), each
  #     a `query` Button picking its day (`date`), then a Row with the
  #     picked day (or the window) and an "All days" Button clearing it.
  #
  # Each row starts with its `_calendar_when` text. The list itself is the
  # agenda: the window's records, or the picked day's.
  defp calendar_components(view, table, sfx) do
    if AshA2ui.Calendar.calendar?(table),
      do: basic_calendar_components(view, table, sfx),
      else: []
  end

  defp basic_calendar_components(view, table, sfx) do
    base = "calendar#{sfx}"
    window_path = "#{table.query_path}/window"
    days? = table.calendar.granularity != :day

    calendar = %{
      "id" => base,
      "component" => "Column",
      "children" => ["#{base}_nav"] ++ ((days? && ["#{base}_days", "#{base}_scope"]) || [])
    }

    nav = [
      %{
        "id" => "#{base}_nav",
        "component" => "Row",
        "align" => "center",
        "children" =>
          [
            "#{base}_prev_button",
            "#{base}_label",
            "#{base}_next_button",
            "#{base}_today_button"
          ] ++ granularity_button_ids(base, table)
      },
      %{
        "id" => "#{base}_label",
        "component" => "Text",
        "text" => heading(3, %{"@path" => "#{window_path}/label"})
      }
    ]

    sizes = granularity_buttons(base, table, view)

    buttons =
      calendar_button(
        "#{base}_prev",
        t(view, msg("Previous")),
        table,
        %{"windowDelta" => -1},
        view
      ) ++
        calendar_button("#{base}_next", t(view, msg("Next")), table, %{"windowDelta" => 1}, view) ++
        calendar_button(
          "#{base}_today",
          t(view, msg("Today")),
          table,
          %{"anchor" => "today"},
          view
        ) ++
        sizes

    days =
      if days? do
        [
          %{
            "id" => "#{base}_days",
            "component" => "List",
            "direction" => "horizontal",
            "children" => %{
              "componentId" => "#{base}_day_button",
              "path" => "#{window_path}/marks"
            }
          },
          %{
            "id" => "#{base}_scope",
            "component" => "Row",
            "align" => "center",
            "children" => ["#{base}_scope_label", "#{base}_all_button"]
          },
          %{
            "id" => "#{base}_scope_label",
            "component" => "Text",
            "text" => heading(4, %{"@path" => "#{window_path}/scopeLabel"})
          }
        ] ++
          day_button(base, table, view) ++
          calendar_button("#{base}_all", t(view, msg("All days")), table, %{"date" => ""}, view)
      else
        []
      end

    [calendar | nav] ++ buttons ++ days
  end

  # One Button per window size the calendar may switch to (none without a
  # switch). The ids carry "granularity" so the Day switch never meets the
  # per-day template Button (`<base>_day_button`).
  defp granularity_button_ids(base, table) do
    case AshA2ui.Calendar.switchable(table.calendar) do
      [_only] -> []
      sizes -> Enum.map(sizes, &"#{base}_granularity_#{&1}_button")
    end
  end

  defp granularity_buttons(base, table, view) do
    case AshA2ui.Calendar.switchable(table.calendar) do
      [_only] ->
        []

      sizes ->
        Enum.flat_map(sizes, fn size ->
          calendar_button(
            "#{base}_granularity_#{size}",
            granularity_label(view, size),
            table,
            %{"granularity" => to_string(size)},
            view
          )
        end)
    end
  end

  defp granularity_label(view, :month), do: t(view, msg("Month"))
  defp granularity_label(view, :week), do: t(view, msg("Week"))
  defp granularity_label(view, :day), do: t(view, msg("Day"))

  # A day of the window, templated over its mark (`date`, `label`).
  defp day_button(base, table, view) do
    [
      query_button("#{base}_day", table, %{"date" => %{"@path" => "date"}}, view),
      %{"id" => "#{base}_day_text", "component" => "Text", "text" => %{"@path" => "label"}}
    ]
  end

  defp calendar_button(id_prefix, label, table, context, view) do
    [
      query_button(id_prefix, table, context, view),
      %{"id" => "#{id_prefix}_text", "component" => "Text", "text" => label}
    ]
  end

  # Prepends the row's `_calendar_when` (calendars) or `_timeline_when`
  # (timelines) Text to the row: the content Row without a row_layout; under
  # one, a calendar's card header, and a timeline's card body, above the
  # header, so that its title keeps the width of the card.
  defp with_calendar_when(components, view, table, sfx) do
    when_path =
      cond do
        AshA2ui.Calendar.calendar?(table) -> "_calendar_when"
        AshA2ui.Timeline.timeline?(table) -> "_timeline_when"
        true -> nil
      end

    if when_path do
      when_id = "record_row#{sfx}_when"

      host_id =
        cond do
          is_nil(table.component.row_layout) -> "record_row#{sfx}_content"
          when_path == "_timeline_when" -> "record_row#{sfx}_body"
          true -> "record_row#{sfx}_header"
        end

      text =
        timeline_moment(
          %{
            "id" => when_id,
            "component" => "Text",
            "text" => %{"@path" => when_path},
            "variant" => "caption"
          },
          view,
          table
        )

      Enum.map(components, fn
        %{"id" => ^host_id, "children" => children} = host ->
          %{host | "children" => [when_id | children]}

        other ->
          other
      end) ++ [text]
    else
      components
    end
  end

  # The admin collection of a core table: its dataGrid, or on a calendar
  # the calendarView wrapping it.
  defp admin_collection_id(table, sfx) do
    if AshA2ui.Calendar.calendar?(table), do: "calendar#{sfx}", else: "data_grid#{sfx}"
  end

  # The admin calendar (catalog 1.3): a `calendarView` showing the window
  # as a month or week grid with the days that hold records marked, and
  # the table's own dataGrid (the window's records, or the picked day's)
  # as its child. Moving the window and picking a day dispatch
  # `windowAction` — the same `query` envelope the basic buttons send —
  # with `anchor` / `date` added by the renderer.
  defp admin_calendar_components(view, table, sfx) do
    if AshA2ui.Calendar.calendar?(table) do
      [
        %{
          "id" => "calendar#{sfx}",
          "component" => "calendarView",
          "label" => Experience.collection_label(view, table),
          "granularity" => to_string(table.calendar.granularity),
          "window" => %{"@path" => "#{table.query_path}/window"},
          "windowAction" => %{
            "name" => "query",
            "context" =>
              %{"query" => %{"@path" => table.query_path}, "component" => to_string(table.name)}
              |> put_contexts_binding(view)
          },
          "children" => ["data_grid#{sfx}"]
        }
        |> put_granularities(table)
      ]
    else
      []
    end
  end

  # Only a calendar that can switch size carries `granularities` (1.5).
  defp put_granularities(component, table) do
    case AshA2ui.Calendar.switchable(table.calendar) do
      [_only] -> component
      sizes -> Map.put(component, "granularities", Enum.map(sizes, &Atom.to_string/1))
    end
  end

  # --- editable documents (see AshA2ui.EditableDocument) ---

  # Catalog 3.22: each document's server state at /document/<name>, its
  # drafts at /ui/document/<name> and its check at /ui/document_check/<name>,
  # from the source called once per build (`:editable_document_values`).
  # Omitted entirely on surfaces without documents.
  defp put_editable_document_state(value, %{editable_documents: []}, _opts), do: value

  defp put_editable_document_state(value, view, opts) do
    loaded = Keyword.get(opts, :editable_document_values) || %{}

    states =
      Map.new(view.editable_documents, fn document ->
        {to_string(document.name),
         Map.get(loaded, document.name) ||
           AshA2ui.EditableDocument.state(document, view, :error)}
      end)

    value
    |> Map.put("document", Map.new(states, fn {name, state} -> {name, state.document} end))
    |> Map.update!("ui", fn ui ->
      Map.merge(ui, %{
        "document" => Map.new(states, fn {name, state} -> {name, state.draft} end),
        "document_check" => Map.new(states, fn {name, state} -> {name, state.check} end)
      })
    end)
  end

  defp editable_document_children(view),
    do:
      Enum.flat_map(view.editable_documents, fn document ->
        carried_upload_ids(view, document) ++ [editable_document_id(document)]
      end)

  defp editable_document_id(document), do: "editable_document_#{document.name}"

  # Catalog 3.43: the upload fields a carried document's page takes, drawn
  # above its bar in the order declared, each bound to /form/<field> as a
  # form's upload field is (AshA2ui.Upload). Their files go with the
  # document's submit.
  defp carried_upload_fields(view, %{carried: %{fields: [_ | _] = fields}}),
    do: Enum.filter(fields, &Map.has_key?(view.uploads, &1))

  defp carried_upload_fields(_view, _document), do: []

  defp carried_upload_ids(view, document),
    do: Enum.map(carried_upload_fields(view, document), &carried_upload_id/1)

  defp carried_upload_id(field), do: "carried_upload_#{field}"

  defp carried_upload_components(view, document) do
    for field <- carried_upload_fields(view, document) do
      label =
        case view.arguments do
          %{^field => %{label: label}} when is_binary(label) -> label
          _undeclared -> Label.resolve(view.l10n, nil, field)
        end

      file_upload(view, field, %{
        "id" => carried_upload_id(field),
        "label" => label,
        "value" => %{"@path" => "/form/#{field}"}
      })
    end
  end

  # The admin catalog's editableDocument (catalog 3.22): the document, the
  # drafts and the check as bindings, and the two envelopes the element
  # sends: document_check (quiet) with the drafts whenever a value is kept,
  # document_submit with the drafts and the surface's selections.
  defp editable_document_component(view, document) do
    name = to_string(document.name)
    draft = %{"@path" => AshA2ui.EditableDocument.draft_path(document)}
    l10n = view.l10n
    submit_label = translate_declared(l10n, document.submit_label) || L10n.t(l10n, msg("Submit"))

    %{
      "id" => editable_document_id(document),
      "component" => "editableDocument",
      "label" => AshA2ui.EditableDocument.label(document, l10n),
      "document" => %{"@path" => AshA2ui.EditableDocument.data_path(document)},
      "draft" => draft,
      "check" => %{"@path" => AshA2ui.EditableDocument.check_path(document)},
      "submitLabel" => submit_label,
      # The element fills in %{count}: it is bound to itself, so the
      # translation keeps it and no binding is missing.
      "pendingStatus" =>
        counted_declared(l10n, document.pending_status) ||
          L10n.t(l10n, msg("%{count} to review"), count: "%{count}"),
      "pendingStatusOne" =>
        counted_declared(l10n, document.pending_status_one) ||
          L10n.t(l10n, msg("1 to review")),
      "confirmLabel" => L10n.t(l10n, msg("Mark as reviewed")),
      "removeRowLabel" => L10n.t(l10n, msg("Remove row")),
      "checkAction" => %{
        "action" => "document_check",
        "context" => %{"document" => name, "draft" => draft}
      },
      "submitAction" => %{
        "action" => "document_submit",
        "context" => put_contexts_binding(%{"document" => name, "draft" => draft}, view)
      }
    }
    |> maybe_put("hint", translate_declared(l10n, document.hint))
    # 3.25: the submit waits until no value does. Sent only when declared,
    # so a document that lets the submit through keeps its 3.22 wire.
    |> maybe_put("submitWhilePending", if(document.submit_while_pending, do: nil, else: false))
    # 3.107: rows fields counted as one value waiting. Sent only when
    # declared, so every other document keeps its wire.
    |> maybe_put("pendingAsOne", pending_as_one(document.pending_as_one))
    |> maybe_put("confirmPending", confirm_pending(document.confirm_pending, l10n, submit_label))
    |> maybe_put("submitWorking", submit_working(document.submit_working, l10n))
    |> maybe_put("submitFailed", submit_failed(document.submit_failed, l10n))
    |> maybe_put("leaveGuard", leave_guard(document.leave_guard, l10n))
    |> maybe_put("secondaryAction", secondary_action(document.secondary_action, l10n))
    |> maybe_put("nextStep", next_step(document.next_step, l10n))
    |> maybe_put("carried", if(document.carried, do: true))
    |> maybe_put("carryKey", carry_key(document, view))
    |> maybe_put("firstPendingLabel", translate_declared(l10n, document.first_pending_label))
    |> maybe_put("stateHelp", state_help(document, l10n))
    |> put_record_choice_props(view, document)
  end

  defp pending_as_one([]), do: nil
  defp pending_as_one(names), do: Enum.map(names, &Atom.to_string/1)

  # Catalog 3.30: the confirmation a submit asks for while values wait. The
  # element fills in %{count}; it adds `confirmed: true` to the submit it
  # sends from the dialog, and the server sets the declared argument on
  # that submit only. Sent only when declared.
  defp confirm_pending(nil, _l10n, _submit_label), do: nil

  defp confirm_pending(confirm, l10n, submit_label) do
    %{
      "title" => L10n.counted(l10n, confirm.title),
      "confirmLabel" => translate_declared(l10n, confirm.confirm_label) || submit_label,
      "cancelLabel" =>
        translate_declared(l10n, confirm.cancel_label) || L10n.t(l10n, msg("Cancel"))
    }
    |> maybe_put("titleOne", counted_declared(l10n, confirm.title_one))
    |> maybe_put("body", counted_declared(l10n, confirm.body))
    |> maybe_put("bodyOne", counted_declared(l10n, confirm.body_one))
  end

  # Catalog 3.30: the dialog shown while the submit runs; the element fills
  # in %{title} (the document's title block as it stands). 3.100: a form's
  # (`fields` given) fills in each %{field} of the form, in its title too.
  defp submit_working(working, l10n, fields \\ nil)
  defp submit_working(nil, _l10n, _fields), do: nil

  defp submit_working(working, l10n, nil) do
    maybe_put(
      %{"title" => translate_declared(l10n, working.title)},
      "body",
      working.body && L10n.kept(l10n, working.body, [:title])
    )
  end

  defp submit_working(working, l10n, fields) do
    maybe_put(
      %{"title" => kept_fields(l10n, working.title, fields)},
      "body",
      working.body && kept_fields(l10n, working.body, fields)
    )
  end

  # Catalog 3.30: the dialog shown when the submit fails for a reason that
  # is not a value's error. 3.100: a form's says "Cancel" for the way back
  # and fills in each %{field} of the form.
  defp submit_failed(failed, l10n, back \\ nil, fields \\ nil)
  defp submit_failed(nil, _l10n, _back, _fields), do: nil

  defp submit_failed(failed, l10n, back, fields) do
    text = fn
      nil -> nil
      declared when is_nil(fields) -> translate_declared(l10n, declared)
      declared -> kept_fields(l10n, declared, fields)
    end

    %{
      "title" => text.(failed.title),
      "retryLabel" =>
        translate_declared(l10n, failed.retry_label) || L10n.t(l10n, msg("Try again")),
      "backLabel" =>
        translate_declared(l10n, failed.back_label) || back ||
          L10n.t(l10n, msg("Back to the document"))
    }
    |> maybe_put("body", text.(failed.body))
  end

  # Catalog 3.31: the dialog a link out of the page opens while the drafts
  # differ from those loaded (`/document/<name>/loaded`). Sent only when
  # declared.
  defp leave_guard(nil, _l10n), do: nil

  defp leave_guard(guard, l10n) do
    %{
      "title" => translate_declared(l10n, guard.title),
      "keepLabel" =>
        translate_declared(l10n, guard.keep_label) || L10n.t(l10n, msg("Keep editing")),
      "discardLabel" =>
        translate_declared(l10n, guard.discard_label) ||
          L10n.t(l10n, msg("Discard and leave"))
    }
    |> maybe_put("body", translate_declared(l10n, guard.body))
  end

  # Catalog 3.31: a link before the submit, addressed as a breadcrumb step
  # is (href, or the host page's value at /page/<key>, live or not). 3.36:
  # its words per the host page's value at /page/<label_page>, each
  # translated here; the renderer picks the entry, else `label`.
  defp secondary_action(nil, _l10n), do: nil

  defp secondary_action(action, l10n) do
    %{"label" => translate_declared(l10n, action.label)}
    |> maybe_put("href", action.href)
    |> maybe_put("pagePath", action.page && "/page/#{action.page}")
    |> maybe_put("live", action.live && Atom.to_string(action.live))
    |> maybe_put("labelPagePath", action.label_page && "/page/#{action.label_page}")
    |> maybe_put("labels", secondary_labels(action.labels, l10n))
  end

  defp secondary_labels([], _l10n), do: nil

  defp secondary_labels(labels, l10n),
    do:
      Map.new(labels, fn {value, text} -> {to_string(value), translate_declared(l10n, text)} end)

  # Catalog 3.40: the document as a step: the bar's primary button is a
  # link to the next page, addressed as the secondary action is.
  defp next_step(nil, _l10n), do: nil

  defp next_step(step, l10n) do
    %{"label" => translate_declared(l10n, step.label)}
    |> maybe_put("href", step.href)
    |> maybe_put("pagePath", step.page && "/page/#{step.page}")
    |> maybe_put("live", step.live && Atom.to_string(step.live))
  end

  # Catalog 3.40: the key the browser keeps the carried drafts under, on
  # a step and on the page that carries them; neither, none.
  defp carry_key(%{next_step: nil, carried: nil}, _view), do: nil
  defp carry_key(document, view), do: AshA2ui.EditableDocument.carry_key(document, view)

  # Catalog 3.31: the help on a value by its state while it waits. Sent only
  # when either is declared.
  defp state_help(document, l10n) do
    help =
      %{}
      |> maybe_put("filled", translate_declared(l10n, document.filled_help))
      |> maybe_put("missing", translate_declared(l10n, document.missing_help))

    if help == %{}, do: nil, else: help
  end

  # Catalog 3.24: a document with record choices carries the search envelope
  # (option_search, with the document's name; the element adds the choice's
  # key and the text) and the words for an empty option list. A document
  # without them carries neither, so its wire is unchanged.
  defp put_record_choice_props(component, view, document) do
    if AshA2ui.EditableDocument.record_choices?(document) do
      Map.merge(component, %{
        "searchAction" => %{
          "action" => "option_search",
          "context" => %{"document" => to_string(document.name)}
        },
        "noOptionsLabel" => L10n.t(view.l10n, msg("No matches"))
      })
    else
      component
    end
  end

  # --- live diagrams (see AshA2ui.Diagram) ---

  # Diagrams sit after the context pickers, before the tables, in
  # declaration order.
  defp diagram_children(view), do: Enum.map(view.diagrams, &diagram_id/1)

  defp diagram_id(diagram), do: "diagram_#{diagram.name}"

  # The admin catalog's liveDiagram (catalog 1.4): the mermaid source as a
  # static prop, the markers (keyed by node id) and the node list bound to
  # /diagram/<name>. The renderer loads mermaid only when it appears.
  defp admin_diagram_component(view, diagram) do
    path = AshA2ui.Diagram.data_path(diagram.name)

    %{
      "id" => diagram_id(diagram),
      "component" => "liveDiagram",
      "label" => AshA2ui.Diagram.label(diagram, view.l10n),
      "source" => diagram.rendered_source,
      "markers" => %{"@path" => "#{path}/markers"},
      "nodes" => %{"@path" => "#{path}/nodes"},
      "error" => %{"@path" => "#{path}/error"}
    }
    |> maybe_put("description", translate_declared(view.l10n, diagram.description))
  end

  # The basic composition (and any basic renderer's view of a diagram): a
  # heading, the unavailable message, and a List of the nodes that hold
  # markers, each a Card with the node label over a List of its markers
  # (initials, label, status). With `link_buttons: true` a linked marker's
  # label is a borderless Button dispatching "open_surface" with the
  # diagram's name — the handler accepts only a surface the diagram's own
  # markers link to for this actor.
  defp basic_diagram_components(view, diagram) do
    base = diagram_id(diagram)
    path = AshA2ui.Diagram.data_path(diagram.name)
    description = (diagram.description && ["#{base}_description"]) || []

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => ["#{base}_heading"] ++ description ++ ["#{base}_error", "#{base}_nodes"]
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(2, AshA2ui.Diagram.label(diagram, view.l10n))
      },
      %{"id" => "#{base}_error", "component" => "Text", "text" => %{"@path" => "#{path}/error"}},
      %{
        "id" => "#{base}_nodes",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_node", "path" => "#{path}/nodes"}
      },
      %{"id" => "#{base}_node", "component" => "Card", "child" => "#{base}_node_body"},
      %{
        "id" => "#{base}_node_body",
        "component" => "Column",
        "children" => ["#{base}_node_label", "#{base}_node_markers"]
      },
      %{
        "id" => "#{base}_node_label",
        "component" => "Text",
        "text" => heading(4, %{"@path" => "label"})
      },
      %{
        "id" => "#{base}_node_markers",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_marker", "path" => "markers"}
      }
    ] ++ description_components(view, diagram, base) ++ marker_components(view, diagram, base)
  end

  defp description_components(_view, %{description: nil}, _base), do: []

  defp description_components(view, diagram, base) do
    [
      %{
        "id" => "#{base}_description",
        "component" => "Text",
        "text" => Label.translate(view.l10n, diagram.description)
      }
    ]
  end

  defp marker_components(view, diagram, base) do
    label_id = "#{base}_marker_label"
    label_child = if diagram.link_buttons?, do: "#{label_id}_link", else: label_id

    [
      %{
        "id" => "#{base}_marker",
        "component" => "Row",
        "align" => "center",
        "children" => ["#{base}_marker_initials", label_child, "#{base}_marker_status"]
      },
      %{
        "id" => "#{base}_marker_initials",
        "component" => "Text",
        "text" => %{"@path" => "initials"},
        "variant" => "caption"
      },
      %{"id" => label_id, "component" => "Text", "text" => %{"@path" => "label"}},
      %{
        "id" => "#{base}_marker_status",
        "component" => "Text",
        "text" => %{"@path" => "statusLabel"},
        "variant" => "caption"
      }
    ] ++ marker_link_button(view, diagram, label_id)
  end

  defp marker_link_button(_view, %{link_buttons?: false}, _label_id), do: []

  defp marker_link_button(view, diagram, label_id) do
    [
      %{
        "id" => "#{label_id}_link",
        "component" => "Button",
        "variant" => "borderless",
        "child" => label_id,
        "action" =>
          ash_action(
            "open_surface",
            put_contexts_binding(
              %{
                "diagram" => to_string(diagram.name),
                "surface" => %{"@path" => "link/surface"},
                "recordId" => %{"@path" => "link/recordId"}
              },
              view
            ),
            "#{label_id}_link"
          )
      }
    ]
  end

  # --- query controls (search / filters / pagination) ---

  # The `"query"` action wire contract: every control sends
  # `{"query": {"@path": <the table's query path>}}` — the current query
  # state — plus the source `"component"` and either a literal page reset
  # (`"page" => 1`, Apply) or a relative page change (`"pageDelta" => -1 | 1`,
  # prev/next). The server validates everything against the declared
  # allowlist (`AshA2ui.QueryRunner`).
  defp query_components(view, table, sfx) do
    query_control_components(view, table, sfx) ++
      pagination_components(view, table, sfx)
  end

  # The search/preset/filter/range controls plus the Apply button — the
  # query section MINUS pagination (the admin emission composes its own
  # semantic pagination, so it consumes this variant directly).
  defp query_control_components(view, table, sfx, tabs? \\ false) do
    if query_controls?(table, tabs?),
      do: query_control_card(view, table, sfx, tabs?),
      else: []
  end

  defp query_control_card(view, table, sfx, tabs?) do
    query = table.query
    search = (query.search_fields != [] && [search_input(view, table, sfx)]) || []

    presets =
      if preset_picker?(query) and not tabs?,
        do: [preset_picker(view, query, table, sfx)],
        else: []

    filters = Enum.flat_map(filter_pickers(query), &filter_picker(view, table, &1, sfx))
    ranges = Enum.flat_map(query.range_filters, &range_inputs(view, table, &1, sfx))

    # Query controls render as a Card (`query<sfx>_controls`, the id root
    # children reference) over a `_body` Row — section chrome on every
    # renderer, same shape as form groups and the context/detail sections.
    # `controls_card false` emits the Row itself under the Card's id.
    card = %{
      "id" => "query#{sfx}_controls",
      "component" => "Card",
      "child" => "query#{sfx}_controls_body"
    }

    # `align: "end"` bottom-aligns the controls, so inputs with a label above
    # them and the Apply button without one sit on one baseline.
    controls = %{
      "id" =>
        if(query.controls_card == false,
          do: "query#{sfx}_controls",
          else: "query#{sfx}_controls_body"
        ),
      "component" => "Row",
      "align" => "end",
      "children" =>
        Enum.map(search ++ presets ++ filters ++ ranges, & &1["id"]) ++
          ["query#{sfx}_apply_button"]
    }

    chrome = if query.controls_card == false, do: [controls], else: [card, controls]

    chrome ++ search ++ presets ++ filters ++ ranges ++ apply_button(view, table, sfx)
  end

  # The search placeholder rides only on the admin catalog's TextField (the
  # basic TextField takes no placeholder); the label stays, as the input's
  # accessible name.
  defp search_input(view, table, sfx) do
    %{
      "id" => "query#{sfx}_search_input",
      "component" => "TextField",
      "label" => t(view, msg("Search")),
      "value" => %{"@path" => "#{table.query_path}/search"}
    }
    |> maybe_put(
      "placeholder",
      if(Experience.admin?(view),
        do: translate_declared(view.l10n, table.query.search_placeholder)
      )
    )
  end

  # The preset picker sends only the preset NAME over the wire — the
  # predicates live server-side. With a default_preset the option set is
  # closed (no "" escape back to the unscoped base read); without one an
  # "All" option ("" = no preset) comes first, mirroring the filter pickers.
  # A query's presets get a picker unless the page selects them itself
  # (`preset_picker false`); the presets apply either way.
  defp preset_picker?(query), do: query.presets != [] and query.preset_picker != false

  defp preset_picker(view, query, table, sfx) do
    options = preset_options(view, query)

    picker = %{
      "id" => "query#{sfx}_preset_picker",
      "component" => "ChoicePicker",
      "label" => t(view, msg("View")),
      "variant" => "mutuallyExclusive",
      "value" => %{"@path" => "#{table.query_path}/preset"},
      "options" => options
    }

    case {query.preset_counts, Experience.admin?(view)} do
      {false, _admin?} ->
        picker

      # The admin filterPicker draws a count after each option it has one for.
      {true, true} ->
        Map.merge(picker, %{"component" => "filterPicker", "counts" => preset_counts(table)})

      # The basic ChoicePicker has no counts: each preset's label is the one
      # the runner writes, with the count only where there is one.
      {true, false} ->
        %{picker | "options" => Enum.map(options, &counted_option(&1, table))}
    end
  end

  defp preset_options(view, query) do
    preset_options =
      Enum.map(
        query.presets,
        &%{"label" => AshA2ui.Query.preset_label(&1, view.l10n), "value" => to_string(&1.name)}
      )

    if query.default_preset do
      preset_options
    else
      [%{"label" => t(view, msg("All")), "value" => ""} | preset_options]
    end
  end

  defp preset_counts(table), do: %{"@path" => "#{table.query_path}/presetCounts"}

  # "Open (12)", or "Open" while the preset has no count: the query state's
  # `presetLabels`. "All" has no count.
  defp counted_option(%{"value" => ""} = option, _table), do: option

  defp counted_option(%{"value" => value} = option, table),
    do: %{option | "label" => %{"@path" => "#{table.query_path}/presetLabels/#{value}"}}

  @doc false
  # Admin catalog 3.90: whether `preset_display :tabs` draws the presets of
  # `table` as a row of tabs over its grid, in place of the picker in the
  # controls: under the admin catalog, on a table it draws as a `dataGrid`
  # (a board, a timeline or a table drawn with basic components keeps the
  # picker). The manifest asks it too.
  @spec preset_tabs?(ResolvedView.t(), ResolvedView.table()) :: boolean
  def preset_tabs?(view, %{query: %{preset_display: :tabs}, component: component} = table),
    do: component.display != :board and Experience.admin?(view) and admin_core_table?(table)

  def preset_tabs?(_view, _table), do: false

  # The options are the picker's. A chosen tab is written to `/query/preset`
  # and sends `action`, the Apply envelope (page 1), with it. On a query that
  # applies on change and has a controls card, its hidden Apply button
  # already sends that envelope when the preset changes, so the tabs have no
  # `action` and only write the preset. With `preset_counts`, `counts` binds
  # each preset's count.
  defp preset_tabs_components(_view, _table, _sfx, false), do: []

  defp preset_tabs_components(view, table, sfx, true) do
    query = table.query
    applied_on_change? = query.apply_on_change and query_controls?(table, true)

    [
      %{
        "id" => "query#{sfx}_preset_tabs",
        "component" => "presetTabs",
        "label" => t(view, msg("View")),
        "options" => preset_options(view, query),
        "value" => %{"@path" => "#{table.query_path}/preset"}
      }
      |> maybe_put("action", if(not applied_on_change?, do: preset_tabs_action(view, table)))
      |> maybe_put("counts", if(query.preset_counts, do: preset_counts(table)))
    ]
  end

  defp preset_tabs_action(view, table) do
    %{
      "name" => "query",
      "context" =>
        %{"query" => %{"@path" => table.query_path}, "page" => 1}
        |> Map.put("component", to_string(table.name))
        |> put_contexts_binding(view)
    }
  end

  # Every filter gets a picker unless the page sets it itself
  # (`hidden_filters`); the filter applies either way.
  defp filter_pickers(query), do: AshA2ui.Query.filter_names(query) -- query.hidden_filters

  # A filter's ChoicePicker. Multi-select filters (`multi_select_filters`)
  # take `multipleSelection` and no "All" option. The admin catalog's
  # picker also carries what the basic one cannot: the hint, the facet
  # counts binding, grouped options, and a path filter's options bound from
  # the query state (`dynamicOptions`). Under the basic catalog groups
  # flatten to their leaves and path filters get no picker.
  defp filter_picker(view, table, name, sfx) do
    query = table.query
    admin? = Experience.admin?(view)
    path? = AshA2ui.Query.path_filter?(query, name)
    multi? = AshA2ui.Query.multi_select?(query, name)

    if path? and not admin? do
      []
    else
      all = if multi?, do: [], else: [%{"label" => t(view, msg("All")), "value" => ""}]
      options = if path?, do: [], else: filter_options(view, query, name, admin?)

      [
        %{
          "id" => "query#{sfx}_filter_#{name}",
          "component" => "ChoicePicker",
          "label" => filter_label(view, query, name),
          "variant" => if(multi?, do: "multipleSelection", else: "mutuallyExclusive"),
          "value" => %{"@path" => "#{table.query_path}/filters/#{name}"},
          "options" => all ++ options
        }
        |> put_admin_filter_hints(admin?, view, table, name)
      ]
    end
  end

  defp put_admin_filter_hints(picker, false, _view, _table, _name), do: picker

  # Under the admin catalog a filter picker is the admin catalog's
  # filterPicker: a ChoicePicker with a hint, facet counts, dynamic options
  # and grouped options. It has its own name because two catalogs declaring
  # one component name make a mixed surface ambiguous.
  defp put_admin_filter_hints(picker, true, view, table, name) do
    query = table.query

    picker
    |> Map.put("component", "filterPicker")
    |> maybe_put("hint", filter_hint(view, query, name))
    |> maybe_put(
      "counts",
      if(name in AshA2ui.Query.faceted_filters(query),
        do: %{"@path" => "#{table.query_path}/facets/#{name}"}
      )
    )
    |> maybe_put(
      "dynamicOptions",
      if(AshA2ui.Query.path_filter?(query, name),
        do: %{"@path" => "#{table.query_path}/options/#{name}"}
      )
    )
  end

  defp filter_hint(view, query, name) do
    case Keyword.get(query.filter_hints, name) do
      nil -> nil
      hint -> Label.translate(view.l10n, hint)
    end
  end

  # `filter_labels`, else the field's declared label, else the humanized
  # name (the field label defaults to the same humanized name).
  defp filter_label(view, query, name) do
    case {Keyword.get(query.filter_labels, name), view.fields[name]} do
      {label, _field} when is_binary(label) -> Label.translate(view.l10n, label)
      {_none, %{label: label}} when is_binary(label) -> label
      _none -> Label.resolve(view.l10n, nil, name)
    end
  end

  defp filter_options(view, query, field, admin?) do
    resource = view.resource

    options =
      if attribute_type(resource, field) == Ash.Type.Boolean do
        [
          %{"label" => t(view, msg("True")), "value" => "true"},
          %{"label" => t(view, msg("False")), "value" => "false"}
        ]
      else
        choice_options(view, resource, field)
      end

    case {Keyword.get(query.filter_groups, field), admin?} do
      {groups, true} when is_list(groups) and groups != [] ->
        group_options(view, query, field, groups, options)

      _ungrouped ->
        options
    end
  end

  # Grouped options: each group (`{"label", "value", "group": true}`) is
  # placed where its first leaf would be, followed by its leaves in the
  # group's order, each carrying `"parent"`. Ungrouped options keep their
  # place.
  defp group_options(view, query, field, groups, options) do
    by_value = Map.new(options, &{&1["value"], &1})

    parent_of =
      for {group, leaves} <- groups, leaf <- leaves, into: %{} do
        {to_string(leaf), group}
      end

    {emitted, _seen} =
      Enum.reduce(options, {[], MapSet.new()}, fn option, {acc, seen} ->
        value = option["value"]

        case Map.get(parent_of, value) do
          nil ->
            {[option | acc], seen}

          group ->
            emit_group({acc, seen}, group, {view, query, field, groups, by_value})
        end
      end)

    Enum.reverse(emitted)
  end

  # A group is emitted once, at its first leaf: its option and its leaves
  # (each carrying `"parent"`), reversed for `group_options/5`'s accumulator.
  defp emit_group({acc, seen}, group, ctx) do
    if MapSet.member?(seen, group) do
      {acc, seen}
    else
      {group_with_leaves(ctx, group) ++ acc, MapSet.put(seen, group)}
    end
  end

  defp group_with_leaves({view, query, field, groups, by_value}, group) do
    leaves =
      groups
      |> Keyword.fetch!(group)
      |> Enum.map(&Map.put(by_value[to_string(&1)], "parent", to_string(group)))

    group_option = %{
      "label" => group_label(view, query, field, group),
      "value" => to_string(group),
      "group" => true
    }

    Enum.reverse(leaves) ++ [group_option]
  end

  defp group_label(view, query, field, group) do
    declared = query.group_labels |> Keyword.get(field, []) |> Keyword.get(group)

    (declared && Label.translate(view.l10n, declared)) ||
      Map.get(ResolvedView.choice_labels(view, view.resource, field), to_string(group)) ||
      Label.resolve(view.l10n, nil, group)
  end

  # Each range_filters field emits a from/to TextField pair bound to the
  # frozen /query/ranges/<field>/from|to paths; the shared Apply button
  # submits them with the rest of the query state.
  defp range_inputs(view, table, field, sfx) do
    label = Label.resolve(view.l10n, nil, field)

    Enum.map([{"from", msg("%{field} from")}, {"to", msg("%{field} to")}], fn {side, template} ->
      %{
        "id" => "query#{sfx}_range_#{field}_#{side}",
        "component" => "TextField",
        "label" => t(view, template, field: label),
        "value" => %{"@path" => "#{table.query_path}/ranges/#{field}/#{side}"}
      }
    end)
  end

  defp apply_button(view, table, sfx) do
    [
      query_button("query#{sfx}_apply", table, %{"page" => 1}, view),
      %{"id" => "query#{sfx}_apply_text", "component" => "Text", "text" => t(view, msg("Apply"))}
    ]
  end

  defp pagination_components(_view, %{query: nil}, _sfx), do: []

  # Pagination: the row hides behind the `_pagination_visible` sentinel
  # (a zero-or-one List, same technique as the row-action visibility slots —
  # see AshA2ui.Experience), the prev/next buttons each hide behind their
  # own sentinel, and the page number becomes the result-range text. The
  # Button ids are unchanged so themes keep working; the slot paths are
  # absolute because the sentinels live on the /query state itself, not on
  # the template item.
  defp pagination_components(view, table, sfx) do
    query_path = table.query_path

    [
      %{
        "id" => "query#{sfx}_pagination",
        "component" => "List",
        "children" => %{
          "componentId" => "query#{sfx}_pagination_row",
          "path" => "#{query_path}/_pagination_visible"
        }
      },
      %{
        "id" => "query#{sfx}_pagination_row",
        "component" => "Row",
        "children" => [
          "query#{sfx}_prev_slot",
          "query#{sfx}_page_text",
          "query#{sfx}_next_slot"
        ]
      },
      %{
        "id" => "query#{sfx}_prev_slot",
        "component" => "List",
        "children" => %{
          "componentId" => "query#{sfx}_prev_button",
          "path" => "#{query_path}/_previous_visible"
        }
      },
      query_button("query#{sfx}_prev", table, %{"pageDelta" => -1}, view),
      %{
        "id" => "query#{sfx}_prev_text",
        "component" => "Text",
        "text" => t(view, msg("Previous"))
      },
      %{
        "id" => "query#{sfx}_page_text",
        "component" => "Text",
        "text" => %{"@path" => "#{query_path}/_range_text"}
      },
      %{
        "id" => "query#{sfx}_next_slot",
        "component" => "List",
        "children" => %{
          "componentId" => "query#{sfx}_next_button",
          "path" => "#{query_path}/_next_visible"
        }
      },
      query_button("query#{sfx}_next", table, %{"pageDelta" => 1}, view),
      %{"id" => "query#{sfx}_next_text", "component" => "Text", "text" => t(view, msg("Next"))}
    ]
  end

  defp query_button(id_prefix, table, context, view) do
    context =
      context
      |> Map.put("query", %{"@path" => table.query_path})
      |> Map.put("component", to_string(table.name))
      |> put_contexts_binding(view)

    %{
      "id" => "#{id_prefix}_button",
      "component" => "Button",
      "child" => "#{id_prefix}_text",
      "action" => ash_action("query", context, "#{id_prefix}_button")
    }
  end

  # Write-action contexts carry the current /query (on multi-table surfaces:
  # the whole per-table state map) so success refreshes can re-read with the
  # client's active search/filters/sort/page.
  defp put_query_binding(context, view) do
    if Enum.any?(view.tables, & &1.query) do
      Map.put(context, "query", %{"@path" => "/query"})
    else
      context
    end
  end

  # Action contexts on context-enabled surfaces carry the current /context
  # map, so server reads (refreshes, query, context cascades) run under the
  # client's active selections. Context-less surfaces are unchanged (frozen
  # contract).
  defp put_contexts_binding(context, view) do
    if ResolvedView.contexts?(view) do
      Map.put(context, "contexts", %{"@path" => "/context"})
    else
      context
    end
  end

  # A matrix templates no record rows (see AshA2ui.Matrix).
  defp table_descendants(view, table, sfx) do
    if AshA2ui.Matrix.matrix?(table),
      do: [],
      else: record_row_descendants(view, table, sfx)
  end

  defp record_row_descendants(view, table, sfx) do
    {action_ids, action_components} =
      table.row_actions
      |> Enum.map(&row_action_components(view, table, &1, sfx))
      |> Enum.unzip()

    # The context-select button (master/detail hook) rides along with the
    # row-action anchors in either layout, as do the View/Edit row controls.
    {context_select_ids, context_select_components} = context_select_button(view, table, sfx)
    {control_ids, control_components} = row_controls(view, table, sfx)

    action_ids = action_ids ++ context_select_ids ++ control_ids

    row_components =
      case table.component.row_layout do
        nil -> flat_row_components(view, table, action_ids, sfx)
        layout -> card_row_components(view, table, layout, action_ids, sfx)
      end

    # Bulk tables add the row CheckBox, calendars the row's date text
    # (no-ops otherwise).
    row_components =
      row_components
      |> AshA2ui.Bulk.with_row_checkbox(table, sfx, view.l10n)
      |> with_calendar_when(view, table, sfx)

    row_components ++
      List.flatten(action_components) ++ context_select_components ++ control_components
  end

  # The row controls tail: View — only when a form panel exists to show
  # the record in (a View button on a formless surface is dead wire weight
  # — the audit's 7 dead buttons) — plus Edit when the view declares an
  # update action. Related tables get neither (see related_table?/2).
  defp row_controls(view, table, sfx) do
    if record_controls?(view, table),
      do: view_edit_controls(view, table, sfx),
      else: {[], []}
  end

  defp view_edit_controls(view, table, sfx) do
    {view_id, view_components} =
      record_control(table, "view#{sfx}_button", "view_record", t(view, msg("View")))

    {edit_ids, edit_components} =
      if view.update_action do
        {id, components} =
          record_control(table, "edit#{sfx}_button", "start_edit", t(view, msg("Edit")))

        {[id], components}
      else
        {[], []}
      end

    {[view_id | edit_ids], view_components ++ edit_components}
  end

  # Whether the surface has a record-task panel for view_record to open:
  # the form component's panel is the only view target.
  # A form bound to a context is no target: it edits its context's record.
  defp form_target?(%{form_context: context}) when not is_nil(context), do: false

  defp form_target?(view) do
    Enum.any?(view.components, &(&1.name == :form))
  end

  # Whether a table's rows get the View/Edit task controls: a panel to open
  # them in, over the surface's own resource.
  @doc false
  # Whether `table`'s rows carry the View (and Edit) record controls.
  # Shared with `AshA2ui.Manifest`.
  def record_controls?(view, table), do: form_target?(view) and not related_table?(view, table)

  # One record control: a Button dispatching `event` with the row's
  # recordId binding, plus its label Text.
  defp record_control(table, id, event, label) do
    components = [
      %{
        "id" => id,
        "component" => "Button",
        "child" => "#{id}_text",
        "action" =>
          ash_action(
            event,
            %{
              "recordId" => %{"@path" => "id"},
              "component" => to_string(table.name)
            },
            id
          )
      },
      %{"id" => "#{id}_text", "component" => "Text", "text" => label}
    ]

    {id, components}
  end

  # Each record renders as a Card (chrome themed via --a2ui-card-*)
  # wrapping the actual Row of labeled cells; the List template still points
  # at record_row, so this stays invisible to the data model and actions.
  defp flat_row_components(view, table, action_ids, sfx) do
    fields = table.component.fields
    cell_ids = Enum.map(fields, &cell_id(&1, sfx))

    card = %{
      "id" => "record_row#{sfx}",
      "component" => "Card",
      "child" => "record_row#{sfx}_content"
    }

    row = %{
      "id" => "record_row#{sfx}_content",
      "component" => "Row",
      "children" => cell_ids ++ action_ids
    }

    [card, row | Enum.flat_map(fields, &cell(view, table, &1, sfx))]
  end

  # Card-style rows (row_layout): the templated record_row becomes a Card
  # whose Column body holds a header Row — the title Text (weight 1) and a
  # right-hand Row of the badge Text (when declared) plus the row's action
  # anchors and select button — above the meta grid (see grid_components/4:
  # Rows of equal-weight Columns, each a caption label over the bound value).
  defp card_row_components(view, table, layout, action_ids, sfx) do
    base = "record_row#{sfx}"
    marks = mark_sources(view, table)

    badge =
      if layout.badge do
        [
          %{
            "id" => "#{base}_badge",
            "component" => "Text",
            "text" => %{"@path" => "_badge_#{layout.badge}"},
            "variant" => "caption"
          }
        ]
      else
        []
      end

    {meta_row_ids, meta_components} =
      grid_components("#{base}_meta", layout.columns, card_meta_fields(layout), fn field ->
        {value_id, value_components} =
          linked_value(
            table,
            field,
            put_cell_format(
              %{
                "id" => "#{base}_meta_value_#{field}",
                "component" => "Text",
                "text" => cell_text(view.fields[field])
              },
              view,
              table,
              field
            ),
            ""
          )

        {mark_ids, mark} = basic_mark(marks, field, "#{base}_meta_#{field}", "")

        {receipt_ids, receipt} =
          basic_receipt_button(view, table, field, "#{base}_meta_#{field}", "")

        {["#{base}_meta_label_#{field}", value_id | mark_ids ++ receipt_ids],
         [
           %{
             "id" => "#{base}_meta_label_#{field}",
             "component" => "Text",
             "text" => view.fields[field].label,
             "variant" => "caption"
           }
           | value_components ++ mark ++ receipt
         ]}
      end)

    {title_id, title_components} =
      linked_value(
        table,
        layout.title,
        put_cell_format(
          %{
            "id" => "#{base}_title",
            "component" => "Text",
            "text" => heading(4, cell_text(view.fields[layout.title])),
            "weight" => 1
          },
          view,
          table,
          layout.title
        ),
        ""
      )

    {mark_ids, mark} = basic_mark(marks, layout.title, "#{base}_title", "")
    {badge_mark_ids, badge_mark} = basic_mark(marks, layout.badge, "#{base}_badge", "")

    # The title's mark is beside the title, where it is not read as the badge's.
    {heading_id, heading} =
      if mark_ids == [] do
        {title_id, []}
      else
        heading = %{
          "id" => "#{base}_heading",
          "component" => "Row",
          "align" => "center",
          "children" => [title_id | mark_ids]
        }

        {heading["id"], [heading]}
      end

    {receipt_ids, receipt} =
      basic_receipt_button(view, table, layout.title, "#{base}_title", "")

    [
      %{"id" => base, "component" => "Card", "child" => "#{base}_body"},
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" => ["#{base}_header" | meta_row_ids]
      },
      %{
        "id" => "#{base}_header",
        "component" => "Row",
        "justify" => "spaceBetween",
        "align" => "center",
        "children" => [heading_id, "#{base}_header_right"]
      }
    ] ++
      title_components ++
      [
        %{
          "id" => "#{base}_header_right",
          "component" => "Row",
          "align" => "center",
          "children" => Enum.map(badge, & &1["id"]) ++ badge_mark_ids ++ receipt_ids ++ action_ids
        }
      ] ++ heading ++ mark ++ badge ++ badge_mark ++ receipt ++ meta_components
  end

  # The basic card has no leading or trailing slot, disclosure or group
  # header: those fields join its metadata grid.
  defp card_meta_fields(layout) do
    Enum.uniq(
      Enum.reject([layout.leading, layout.group_by, layout.group_subtitle], &is_nil/1) ++
        layout.meta ++ layout.trailing ++ layout.expand
    )
  end

  # An N-column grid: items chunked into Rows of `columns` equal-weight cell
  # Columns (each holding the ids `cell_fun` returns for its item), the last
  # row padded with empty spacer Columns so cells stay aligned.
  defp grid_components(base, columns, items, cell_fun) do
    items
    |> Enum.chunk_every(columns)
    |> Enum.with_index()
    |> Enum.map(fn {row_items, index} ->
      cells =
        Enum.map(row_items, fn item ->
          {children, components} = cell_fun.(item)

          {"#{base}_cell_#{item}",
           [
             %{
               "id" => "#{base}_cell_#{item}",
               "component" => "Column",
               "weight" => 1,
               "children" => children
             }
             | components
           ]}
        end)

      spacers =
        for spacer <- length(row_items)..(columns - 1)//1 do
          {"#{base}_spacer_#{index}_#{spacer}",
           [
             %{
               "id" => "#{base}_spacer_#{index}_#{spacer}",
               "component" => "Column",
               "weight" => 1,
               "children" => []
             }
           ]}
        end

      {cell_ids, cell_components} = Enum.unzip(cells ++ spacers)

      {"#{base}_row_#{index}",
       [
         %{
           "id" => "#{base}_row_#{index}",
           "component" => "Row",
           "children" => cell_ids
         }
         | List.flatten(cell_components)
       ]}
    end)
    |> Enum.unzip()
    |> then(fn {row_ids, components} -> {row_ids, List.flatten(components)} end)
  end

  # A table with `select_context` gets a per-row Button dispatching
  # `context_select` for the named context with the row's id — the
  # master/detail hook: the row's record becomes the context's selection,
  # cascading like a picker selection would.
  defp context_select_button(_view, %{select_context: nil}, _sfx), do: {[], []}

  defp context_select_button(view, table, sfx) do
    name = table.select_context
    base = "row_context#{sfx}_button"

    components = [
      %{
        "id" => base,
        "component" => "Button",
        "child" => "row_context#{sfx}_text",
        "action" =>
          ash_action(
            "context_select",
            %{
              "context" => to_string(name),
              "value" => %{"@path" => "id"}
            }
            |> put_query_binding(view)
            |> put_contexts_binding(view),
            base
          )
      },
      %{
        "id" => "row_context#{sfx}_text",
        "component" => "Text",
        "text" => context_select_label(view, name)
      }
    ]

    {[base], components}
  end

  # The select_context row button's label, in both compositions: it makes
  # the row's record the context's selection (filling the detail panels and
  # related tables bound to it) — "Select <context>", not "View", which is
  # the task panel's own row control.
  defp context_select_label(view, name),
    do:
      Label.translate(
        view.l10n,
        "Select " <> String.downcase(Label.humanize(name)),
        "select_context"
      )

  # A cell is a labeled pair: a caption Text with the humanized field name
  # and a body Text bound to the field value — so generated rows read
  # "Name: Fido" instead of a bare value soup. Fields listed in the table's
  # `editable` config render as editable cells instead (see
  # editable_cell/4).
  defp cell(view, table, field_name, sfx) do
    if field_name in editable_fields(table) do
      editable_cell(view, table, field_name, sfx)
    else
      field = view.fields[field_name]
      base = cell_base(field_name, sfx)
      {mark_ids, mark} = view |> mark_sources(table) |> basic_mark(field_name, base, "")
      {receipt_ids, receipt} = basic_receipt_button(view, table, field_name, base, "")

      {value_id, value_components} =
        linked_value(
          table,
          field_name,
          put_cell_format(
            %{"id" => "#{base}_value", "component" => "Text", "text" => cell_text(field)},
            view,
            table,
            field_name
          ),
          ""
        )

      [
        %{
          "id" => cell_id(field_name, sfx),
          "component" => "Row",
          "children" => ["#{base}_label", value_id | mark_ids ++ receipt_ids]
        },
        %{
          "id" => "#{base}_label",
          "component" => "Text",
          "text" => Label.resolve(view.l10n, nil, field_name),
          "variant" => "caption"
        }
        | value_components ++ mark ++ receipt
      ]
    end
  end

  # A cell's component ids: `table_cell<sfx>_<field>` followed by the part's
  # role (`_row` for the cell's own Row, `_label`, `_value`, `_input`, ...).
  # Every id ends in a role and no role ends another, so two fields can
  # never share an id (`status` and `status_label` give
  # `table_cell_status_label` and `table_cell_status_label_row`).
  defp cell_base(field_name, sfx), do: "table_cell#{sfx}_#{field_name}"
  defp cell_id(field_name, sfx), do: cell_base(field_name, sfx) <> "_row"

  # A to-one reference link in the basic catalog: the value Text becomes
  # the child of a borderless Button (`<value id>_link`, any layout weight
  # moved onto it) dispatching `open_surface` with the field name and the
  # bound `_links/<field>` surface and record id (`links_prefix` is "" for
  # template-relative rows, "/detail/<context>/" for details). The server
  # validates the field/surface pair (not the record id — the opened
  # surface authorizes its read) and the transport navigates — the
  # `open_surface_url` / `:open_surface` contract the admin catalog's link
  # cells reach through `"a2ui:open_surface"` (see `AshA2ui.LiveRenderer`).
  # A row without a link for the field (nil reference, unreadable target)
  # sends no surface, which the handler acknowledges without navigating.
  # Fields that do not link in this render keep the bare value Text.
  defp linked_value(scope, field, %{"id" => value_id} = value, links_prefix) do
    if MapSet.member?(Map.get(scope, :openable_links, MapSet.new()), field) do
      {weight, value} = Map.pop(value, "weight")

      button =
        %{
          "id" => "#{value_id}_link",
          "component" => "Button",
          "variant" => "borderless",
          "child" => value_id,
          "action" =>
            ash_action(
              "open_surface",
              %{
                "field" => to_string(field),
                "surface" => %{"@path" => "#{links_prefix}_links/#{field}/surface"},
                "recordId" => %{"@path" => "#{links_prefix}_links/#{field}/recordId"}
              },
              "#{value_id}_link"
            )
        }
        |> maybe_put("weight", weight)

      {button["id"], [button, value]}
    else
      {value_id, [value]}
    end
  end

  defp editable_fields(table) do
    case Map.get(table, :editable) do
      %{fields: fields} -> fields
      _not_editable -> []
    end
  end

  # An editable cell (inline cell editing): a TextField bound to the
  # template-relative field path — edits stay in the client row until
  # committed — a Save Button dispatching `edit_cell` with the row's id and
  # this field's current value, and an error Text bound to the row's
  # reserved `_error_<field>` mirror (written by the handler when the
  # commit's validation fails; empty otherwise). The Save's outcome is the
  # surface's /ui/feedback, like every other write.
  defp editable_cell(view, table, field_name, sfx) do
    field = view.fields[field_name]
    base = cell_base(field_name, sfx)
    {receipt_ids, receipt} = basic_receipt_button(view, table, field_name, base, "")

    [
      %{
        "id" => cell_id(field_name, sfx),
        "component" => "Row",
        "align" => "center",
        "children" => ["#{base}_input", "#{base}_save_button", "#{base}_error" | receipt_ids]
      },
      %{
        "id" => "#{base}_input",
        "component" => "TextField",
        "label" => field.label,
        "value" => %{"@path" => to_string(field_name)}
      },
      %{
        "id" => "#{base}_save_button",
        "component" => "Button",
        "child" => "#{base}_save_text",
        "action" =>
          ash_action(
            "edit_cell",
            %{
              "recordId" => %{"@path" => "id"},
              "component" => to_string(table.name),
              "field" => to_string(field_name),
              "value" => %{"@path" => to_string(field_name)}
            }
            |> put_query_binding(view)
            |> put_contexts_binding(view),
            "#{base}_save_button"
          )
      },
      %{"id" => "#{base}_save_text", "component" => "Text", "text" => t(view, msg("Save"))},
      %{
        "id" => "#{base}_error",
        "component" => "Text",
        "text" => %{"@path" => "_error_#{field_name}"},
        "variant" => "caption"
      }
      | receipt
    ]
  end

  # Template-relative binding: paths inside a List item template resolve
  # against the item object, so plain "<field>" (no leading /).
  defp cell_text(%{format: :date} = field) do
    %{
      "@call" => "formatDate",
      "args" => %{
        "value" => %{"@path" => to_string(field.name)},
        "format" => "MMM d, yyyy"
      }
    }
  end

  defp cell_text(field), do: %{"@path" => to_string(field.name)}

  # A timeline's moment on an admin surface is written as the page's datetime fields are: the
  # ISO value, with the format a renderer writes in the reader's language and time zone
  # (`put_cell_format/4`). Elsewhere it is the calendar's text, which reads as it is sent.
  defp timeline_moment(text, view, table) do
    if Experience.admin?(view) and AshA2ui.Timeline.timeline?(table) do
      text
      |> Map.put("text", %{"@path" => "_timeline_at"})
      |> Map.put("@metadata", %{"extensions" => %{"ash_a2ui" => %{"format" => "datetime"}}})
    else
      text
    end
  end

  # A moment or a day in a list with bulk actions, or on a timeline, on an admin surface is
  # written as the dataGrid writes it. The basic Text has no word for that, so it is said
  # where the specification lets a vendor add to a component, as a button's tone is: a
  # renderer that does not read it draws the value as it is sent.
  defp put_cell_format(text, view, table, field) do
    if Experience.admin?(view) and
         (AshA2ui.Bulk.enabled?(table) or AshA2ui.Timeline.timeline?(table)) and
         view.fields[field].format != :date and
         display_format(view, table.resource, field) == "datetime" do
      Map.put(text, "@metadata", %{"extensions" => %{"ash_a2ui" => %{"format" => "datetime"}}})
    else
      text
    end
  end

  # One row action's components plus the id placed in the row's children:
  # a plain invoke Button by default; a Modal (trigger button + prompt
  # content) when the action declares prompt_fields; either wrapped in a
  # visibility slot (a List templated over the row-relative
  # `_visible_<action>` path) when the action declares visible_when.
  defp row_action_components(view, table, action, sfx) do
    setting = Map.get(view.actions, action)
    prompt? = match?(%{prompt_fields: [_ | _]}, setting)
    conditional? = match?(%{visible_when: [_ | _]}, setting)
    base = "row_action#{sfx}_#{action}"

    inner_id = if prompt?, do: "#{base}_modal", else: "#{base}_button"
    anchor_id = if conditional?, do: "#{base}_slot", else: inner_id

    button =
      if prompt? do
        prompt_trigger_button(view, table, action, base) ++
          prompt_components(view, table, action, base, setting)
      else
        invoke_button(view, table, action, base)
      end

    slot = if conditional?, do: [visibility_slot(base, inner_id, action)], else: []

    {anchor_id, button ++ slot}
  end

  defp invoke_button(view, table, action, base) do
    [
      %{
        "id" => "#{base}_button",
        "component" => "Button",
        "child" => "#{base}_text",
        "action" =>
          ash_action(
            "invoke",
            %{
              "action" => to_string(action),
              "recordId" => %{"@path" => "id"},
              "component" => to_string(table.name)
            }
            |> put_query_binding(view)
            |> put_contexts_binding(view),
            "#{base}_button"
          )
      }
      |> put_button_tone(ResolvedView.action_tone(view, action)),
      %{
        "id" => "#{base}_text",
        "component" => "Text",
        "text" => ResolvedView.action_label(view, action)
      }
    ]
  end

  # The Modal's trigger: opening is client-side (interacting with the
  # trigger), while the `prompt` event lets the server pre-fill
  # /prompt/values/<action> and clear stale /errors.
  defp prompt_trigger_button(view, table, action, base) do
    [
      %{
        "id" => "#{base}_button",
        "component" => "Button",
        "child" => "#{base}_text",
        "action" =>
          ash_action(
            "prompt",
            %{
              "action" => to_string(action),
              "recordId" => %{"@path" => "id"},
              "component" => to_string(table.name)
            },
            "#{base}_button"
          )
      }
      |> put_button_tone(ResolvedView.action_tone(view, action)),
      %{
        "id" => "#{base}_text",
        "component" => "Text",
        "text" => ResolvedView.action_label(view, action)
      }
    ]
  end

  # The Modal and its content: a title, one input per prompt field bound to
  # the absolute /prompt/values/<action>/<field> path (template-relative
  # paths cannot reach the shared prompt state), a per-field error Text, and
  # the confirm Button whose invoke context carries the "values" binding.
  defp prompt_components(view, table, action, base, setting) do
    title = prompt_title(view, action, setting)
    {field_children, field_components} = prompt_field_components(view, action, base)

    [
      %{
        "id" => "#{base}_modal",
        "component" => "Modal",
        "trigger" => "#{base}_button",
        "content" => "#{base}_prompt"
      },
      %{
        "id" => "#{base}_prompt",
        "component" => "Column",
        "children" => ["#{base}_prompt_title" | field_children] ++ ["#{base}_confirm_button"]
      },
      %{
        "id" => "#{base}_prompt_title",
        "component" => "Text",
        "text" => heading(3, title)
      }
    ] ++
      field_components ++
      [
        %{
          "id" => "#{base}_confirm_button",
          "component" => "Button",
          "variant" => "primary",
          "child" => "#{base}_confirm_text",
          "action" =>
            ash_action(
              "invoke",
              %{
                "action" => to_string(action),
                "recordId" => %{"@path" => "id"},
                "component" => to_string(table.name),
                "values" => %{"@path" => "/prompt/values/#{action}"}
              }
              |> put_query_binding(view)
              |> put_contexts_binding(view),
              "#{base}_confirm_button"
            )
        }
        |> put_button_tone(setting.tone),
        %{
          "id" => "#{base}_confirm_text",
          "component" => "Text",
          "text" => ResolvedView.action_label(view, action)
        }
      ]
  end

  # One prompt's inputs, shared by both compositions: per prompt field the
  # widget a form field of that type gets (see ResolvedView.prompt_field)
  # and its error Text. Returns {child ids, components}.
  defp prompt_field_components(view, action, base) do
    fields = Map.get(view.prompts, action, [])

    children =
      Enum.flat_map(fields, &[prompt_input_id(base, &1), "#{base}_prompt_error_#{&1.name}"])

    components =
      Enum.flat_map(fields, fn field ->
        prompt_input(view, action, base, field) ++
          [
            %{
              "id" => "#{base}_prompt_error_#{field.name}",
              "component" => "Text",
              "text" => %{"@path" => "/errors/#{field.name}"},
              "variant" => "caption"
            }
          ]
      end)

    {children, components}
  end

  defp prompt_input_id(base, field) do
    if searchable_prompt_field?(field) or scoped_prompt_field?(field),
      do: "#{base}_prompt_select_#{field.name}",
      else: "#{base}_prompt_input_#{field.name}"
  end

  defp prompt_input(view, action, base, field) do
    props = %{
      "id" => "#{base}_prompt_input_#{field.name}",
      "label" => field.label,
      "value" => %{"@path" => "/prompt/values/#{action}/#{field.name}"}
    }

    case field.widget do
      :select ->
        prompt_select_input(view, action, base, field, props)

      :choice_picker ->
        options =
          Enum.map(field.choices, fn {value, label} ->
            %{"label" => label, "value" => to_string(value)}
          end)

        [choice_picker(props, options)]

      # Catalog 3.101: a prompt draws a switch as its check box, and long
      # text as the multiline input.
      widget when widget in [:check_box, :switch] ->
        [Map.put(props, "component", "CheckBox")]

      :text_area ->
        [props |> Map.put("component", "TextField") |> Map.put("variant", "longText")]

      :date_time_input ->
        [
          props
          |> Map.put("component", "DateTimeInput")
          |> Map.put("enableDate", true)
          |> Map.put("enableTime", not field.date_only?)
        ]

      _text_field ->
        text_field = Map.put(props, "component", "TextField")
        [if(field.numeric?, do: Map.put(text_field, "variant", "number"), else: text_field)]
    end
  end

  # A relationship prompt field: the per-row option list when scoped, the
  # searchable composite with option_search, else a ChoicePicker over the
  # surface-wide options.
  defp prompt_select_input(view, action, base, field, props) do
    cond do
      scoped_prompt_field?(field) -> scoped_prompt_select_components(view, action, base, field)
      searchable_prompt_field?(field) -> prompt_select_components(view, action, base, field)
      true -> [choice_picker(props, Map.get(field, :options, []))]
    end
  end

  defp choice_picker(props, options) do
    props
    |> Map.put("component", "ChoicePicker")
    |> Map.put("variant", "mutuallyExclusive")
    |> Map.put("options", options)
  end

  # A searchable relationship prompt field: the searchable-select composite
  # (label, selected label, search controls, result list) over prompt-scoped
  # state — the selection writes /prompt/values/<action>/<field> server-side
  # (option_select with "prompt"), never the form.
  defp prompt_select_components(view, action, base, field) do
    id = "#{base}_prompt_select_#{field.name}"
    state = "/prompt/select/#{action}/#{field.name}"

    [
      %{
        "id" => id,
        "component" => "Column",
        "children" => ["#{id}_label", "#{id}_selected", "#{id}_controls", "#{id}_options"]
      },
      %{"id" => "#{id}_label", "component" => "Text", "text" => heading(4, field.label)},
      %{
        "id" => "#{id}_selected",
        "component" => "Text",
        "text" => %{"@path" => "#{state}/label"}
      },
      %{
        "id" => "#{id}_controls",
        "component" => "Row",
        "children" => ["#{id}_search_input", "#{id}_search_button"]
      }
    ] ++
      search_controls(view, id, to_string(field.name), "#{state}/search") ++
      option_list(id, "/options/#{field.name}", %{
        "name" => "option_select",
        "context" => %{
          "field" => to_string(field.name),
          "value" => %{"@path" => "value"},
          "prompt" => to_string(action)
        }
      })
  end

  # A relationship prompt field scoped per row (the action's
  # `prompt_options`): the option-list composite over the prompt's own
  # options, `/prompt/options/<action>/<field>`, which the `prompt` pre-fill
  # writes for the row it opens on (a basic ChoicePicker takes literal
  # options only, and inlining them would list every row's options). Its
  # option_select — and, when searchable, its option_search — carries the
  # row the prompt is open on (`/prompt/record/<action>`, written by the
  # pre-fill), which the server re-reads before evaluating the scope.
  defp scoped_prompt_select_components(view, action, base, field) do
    id = "#{base}_prompt_select_#{field.name}"
    state = "/prompt/select/#{action}/#{field.name}"
    record = %{"@path" => "/prompt/record/#{action}"}
    searchable? = searchable_prompt_field?(field)

    controls =
      if searchable? do
        [
          %{
            "id" => "#{id}_controls",
            "component" => "Row",
            "children" => ["#{id}_search_input", "#{id}_search_button"]
          }
          | id
            |> then(&search_controls(view, &1, to_string(field.name), "#{state}/search"))
            |> Enum.map(&scope_search_event(&1, "#{id}_search_button", action, record))
        ]
      else
        []
      end

    children =
      ["#{id}_label", "#{id}_selected"] ++
        if(searchable?, do: ["#{id}_controls"], else: []) ++ ["#{id}_options"]

    [
      %{"id" => id, "component" => "Column", "children" => children},
      %{"id" => "#{id}_label", "component" => "Text", "text" => heading(4, field.label)},
      %{"id" => "#{id}_selected", "component" => "Text", "text" => %{"@path" => "#{state}/label"}}
    ] ++
      controls ++
      option_list(id, "/prompt/options/#{action}/#{field.name}", %{
        "name" => "option_select",
        "context" => %{
          "field" => to_string(field.name),
          "value" => %{"@path" => "value"},
          "prompt" => to_string(action),
          "recordId" => record
        }
      })
  end

  defp scope_search_event(%{"id" => id} = component, id, action, record) do
    update_in(component, ["action", "functionCall", "args", "context"], fn context ->
      context
      |> Map.put("prompt", to_string(action))
      |> Map.put("recordId", record)
    end)
  end

  defp scope_search_event(component, _search_button_id, _action, _record), do: component

  # Zero-or-one nested template: `_visible_<action>` on the row is either
  # [] or [%{"id" => id}], so the slot renders the action only when the
  # server computed it visible (and the item's "id" keeps the
  # template-relative recordId binding working).
  defp visibility_slot(base, inner_id, action) do
    %{
      "id" => "#{base}_slot",
      "component" => "List",
      "children" => %{"componentId" => inner_id, "path" => "_visible_#{action}"}
    }
  end

  defp form_components(view, form) do
    field_children = form_field_children(view, form)
    nested_children = Enum.map(form.nested_forms, &"nested_#{&1.name}")

    # The panel's content splits by task mode: the editable form fields
    # live behind the /ui/panel/form_visible gate (create/edit), the
    # read-only record display behind /ui/panel/view_visible (view) — so a
    # view task renders the derived display, never an empty editable form.
    #
    # The panel is carded: the form is the heaviest task surface on
    # the page and floated uncared on the page background (the CLIN-10
    # audit's finding #3) while the group sections 30 lines below already
    # had the Card anatomy. The `form` id is kept (the hook's panel-reveal
    # PANEL_IDS contract) — it becomes the Card, its content moves under a
    # `form_body` Column, and the submit/cancel pair gains a footer zone
    # (Divider + `form_footer` Column) so the card closes like the digest's
    # CardFooter instead of trailing loose buttons.
    body_children = [
      "form_title",
      "panel_view_slot",
      "form_fields_slot",
      "form_footer_divider",
      "form_footer"
    ]

    footer_components = [
      %{"id" => "form_footer_divider", "component" => "Divider"},
      %{
        "id" => "form_footer",
        "component" => "Column",
        "children" => ["form_submit_slot" | cancel_ids(view)]
      }
    ]

    [
      %{
        "id" => "form_slot",
        "component" => "List",
        "children" => %{"componentId" => "form", "path" => "/ui/panel/visible"}
      },
      %{"id" => "form", "component" => "Card", "child" => "form_body"},
      %{
        "id" => "form_body",
        "component" => "Column",
        "children" => body_children
      }
      | footer_components ++ panel_mode_slots(view, form, field_children, nested_children)
    ] ++ group_components(view, form) ++ wizard_components(view, form)
  end

  # The mode-gated panel content: the read-only record display (view
  # task) and the editable form fields (create/edit tasks), each behind its
  # zero-or-one sentinel — exactly one of them renders at a time. The
  # submit/cancel pair keeps its own gating (submit_visible / the open
  # panel), so view offers Cancel alone while edit offers the pair.
  defp panel_mode_slots(view, form, field_children, nested_children) do
    List.flatten([
      %{
        "id" => "panel_view_slot",
        "component" => "List",
        "children" => %{"componentId" => "panel_view", "path" => "/ui/panel/view_visible"}
      },
      panel_view(view, form),
      %{
        "id" => "form_fields_slot",
        "component" => "List",
        "children" => %{"componentId" => "form_fields", "path" => "/ui/panel/form_visible"}
      },
      %{
        "id" => "form_fields",
        "component" => "Column",
        "children" => field_children ++ nested_children
      }
    ])
  end

  # The view task's derived display: one caption/value pair per form field,
  # bound to the `/ui/panel/record` values the handler writes on
  # view_record — the same values the form would have shown, but as bound
  # Texts (nothing editable). Nested-form rows are edit machinery and stay
  # out of the display.
  defp panel_view(view, form) do
    marks = AshA2ui.Mark.sources(view.fields, form.fields)

    rows =
      Enum.flat_map(form.fields, fn field ->
        {mark_ids, mark} = basic_mark(marks, field, "panel_view_#{field}", "/ui/panel/record/")

        [
          %{
            "id" => "panel_view_#{field}",
            "component" => "Row",
            "children" => ["panel_view_#{field}_label", "panel_view_#{field}_value" | mark_ids]
          },
          %{
            "id" => "panel_view_#{field}_label",
            "component" => "Text",
            "text" => view.fields[field].label,
            "variant" => "caption"
          },
          %{
            "id" => "panel_view_#{field}_value",
            "component" => "Text",
            "text" => %{"@path" => "/ui/panel/record/#{field}"}
          }
          | mark
        ]
      end)

    [
      %{
        "id" => "panel_view",
        "component" => "Column",
        "children" => Enum.map(form.fields, &"panel_view_#{&1}")
      }
      | rows
    ]
  end

  defp field_anchor_ids(view, field) do
    anchor =
      if searchable_select?(view, field),
        do: "form_select_#{field}",
        else: "form_input_#{field}"

    [anchor, "form_error_#{field}"]
  end

  # A stepped form's fields render inside its wizard pages.
  defp form_field_children(_view, %{steps: [_ | _]}), do: AshA2ui.Wizard.field_children()

  # The ordering contract with groups: walking the form's effective field
  # order, an ungrouped field renders its input/error pair in place, and a
  # group renders (whole, in the group's own field order) at the position of
  # its first member — later members are already covered by the group.
  defp form_field_children(view, %{groups: []} = form) do
    Enum.flat_map(form.fields, &field_anchor_ids(view, &1))
  end

  defp form_field_children(view, form) do
    form.fields
    |> Enum.flat_map_reduce(MapSet.new(), fn field, seen ->
      case Enum.find(form.groups, &(field in &1.fields)) do
        nil -> {field_anchor_ids(view, field), seen}
        %{name: name} -> group_anchor(name, seen)
      end
    end)
    |> elem(0)
  end

  # The group anchor appears once — at its first member's position.
  defp group_anchor(name, seen) do
    if MapSet.member?(seen, name) do
      {[], seen}
    else
      {["form_group_#{name}"], MapSet.put(seen, name)}
    end
  end

  # One Card-wrapped section per group: a heading Text (h3) over the fields.
  # Single-column groups hold the input/error pairs directly; multi-column
  # groups lay them out in the shared grid shape (see grid_components/4).
  defp group_components(view, form) do
    Enum.flat_map(form.groups, &group_section(view, &1))
  end

  defp group_section(view, group) do
    base = "form_group_#{group.name}"
    {grid_children, grid_components} = group_grid(view, group, base)

    [
      %{"id" => base, "component" => "Card", "child" => "#{base}_body"},
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" => ["#{base}_heading" | grid_children]
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(3, group.label)
      }
    ] ++ grid_components
  end

  defp group_grid(view, %{columns: 1} = group, _base) do
    {Enum.flat_map(group.fields, &field_anchor_ids(view, &1)), []}
  end

  defp group_grid(view, group, base) do
    grid_components(base, group.columns, group.fields, fn field ->
      {field_anchor_ids(view, field), []}
    end)
  end

  # Stepped forms (see AshA2ui.Wizard): the wizard Column, its step pages
  # and Back/Next controls. Inputs stay the encoder's own field anchors.
  defp wizard_components(view, form),
    do: AshA2ui.Wizard.components(view, form, &field_anchor_ids(view, &1))

  @doc false
  # Whether a form field renders the searchable-select composite. Shared
  # with `AshA2ui.Manifest`.
  def searchable_select?(view, field_name) do
    match?(%{search_fields: [_ | _]}, view.selects[field_name])
  end

  defp form_descendants(_view, nil, _options), do: []

  defp form_descendants(view, form, options) do
    inputs =
      Enum.map(form.fields, fn field ->
        if searchable_select?(view, field) do
          searchable_select_components(view, field)
        else
          form_input(view, field, options)
        end
      end)

    nested =
      Enum.flat_map(form.nested_forms, fn entity ->
        nested_form_components(view, view.nested_forms[entity.name], options)
      end)

    errors = Enum.map(form.fields, &form_error/1)

    List.flatten(inputs) ++ nested ++ errors ++ form_task_descendants(view)
  end

  # The form's task affordances: the panel heading (bound to
  # /ui/panel/title), the submit gated behind the /ui/panel/submit_visible
  # sentinel with its label bound to /ui/panel/primary_label (so it
  # disappears in view mode), and the Cancel button dispatching
  # `cancel_record_task`.
  defp form_task_descendants(view) do
    [
      %{
        "id" => "form_title",
        "component" => "Text",
        "text" => heading(3, %{"@path" => "/ui/panel/title"})
      },
      %{
        "id" => "form_submit_slot",
        "component" => "List",
        "children" => %{
          "componentId" => "form_submit_button",
          "path" => "/ui/panel/submit_visible"
        }
      }
    ] ++
      submit_button(view, %{"@path" => "/ui/panel/primary_label"}) ++
      cancel_components(view)
  end

  # A form bound to a context has no Cancel: it is always open on its record
  # (AshA2ui.ContextForm).
  defp cancel_ids(%{form_context: nil}), do: ["form_cancel_button"]
  defp cancel_ids(_view), do: []

  # The Cancel button (basic form and the admin ActionBar secondary):
  # dispatches the existing cancel_record_task envelope.
  defp cancel_components(%{form_context: context}) when not is_nil(context), do: []

  defp cancel_components(view) do
    [
      %{
        "id" => "form_cancel_button",
        "component" => "Button",
        "child" => "form_cancel_text",
        "action" => ash_action("cancel_record_task", %{}, "form_cancel_button")
      },
      %{"id" => "form_cancel_text", "component" => "Text", "text" => t(view, msg("Cancel"))}
    ]
  end

  defp submit_button(view, label) do
    [
      %{
        "id" => "form_submit_button",
        "component" => "Button",
        "variant" => "primary",
        "child" => "form_submit_text",
        "action" => submit_action(view, "form_submit_button")
      }
      |> put_button_tone(ResolvedView.form_tone(view)),
      %{"id" => "form_submit_text", "component" => "Text", "text" => label}
    ]
  end

  # The submit_form action, shared by the basic submit button and the admin
  # ActionBar's primary action.
  defp submit_action(view, source_component_id) do
    context =
      %{
        "values" => %{"@path" => "/form"},
        "recordId" => %{"@path" => "/form/id"}
      }
      |> put_query_binding(view)
      |> put_contexts_binding(view)

    ash_action("submit_form", context, source_component_id)
  end

  # --- searchable selects ---

  # A relationship select with `option_search` renders as a composite instead
  # of a static ChoicePicker: the current selection's label (bound to
  # /select/<field>/label), a search TextField (bound to
  # /select/<field>/search) with a Button dispatching `option_search`, and a
  # result List templated over /options/<field> whose per-option Button
  # dispatches `option_select` with the template-relative option "value".
  # Selection round-trips through the server, which validates the value
  # against the destination (authorized read) and writes /form/<field> plus
  # the resolved label — labels never come from the client.
  defp searchable_select_components(view, field_name) do
    base = "form_select_#{field_name}"
    field = view.fields[field_name]

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => [
          "#{base}_label",
          "#{base}_selected",
          "#{base}_controls",
          "#{base}_options"
        ]
      },
      %{"id" => "#{base}_label", "component" => "Text", "text" => heading(4, field.label)},
      %{
        "id" => "#{base}_selected",
        "component" => "Text",
        "text" => %{"@path" => "/select/#{field_name}/label"}
      },
      %{
        "id" => "#{base}_controls",
        "component" => "Row",
        "children" => ["#{base}_search_input", "#{base}_search_button"]
      }
    ] ++
      search_controls(view, base, to_string(field_name)) ++
      option_list(base, "/options/#{field_name}", %{
        "name" => "option_select",
        "context" => %{
          "field" => to_string(field_name),
          "value" => %{"@path" => "value"}
        }
      })
  end

  # The shared search input + button pair: the button's `option_search`
  # context carries the current search text via a data binding and the
  # select/picker name as "field".
  defp search_controls(view, base, name, search_path \\ nil) do
    search_path = search_path || "/select/#{name}/search"

    [
      %{
        "id" => "#{base}_search_input",
        "component" => "TextField",
        "label" => t(view, msg("Search")),
        "value" => %{"@path" => search_path}
      },
      %{
        "id" => "#{base}_search_button",
        "component" => "Button",
        "child" => "#{base}_search_text",
        "action" =>
          ash_action(
            "option_search",
            %{
              "field" => name,
              "search" => %{"@path" => search_path}
            },
            "#{base}_search_button"
          )
      },
      %{"id" => "#{base}_search_text", "component" => "Text", "text" => t(view, msg("Search"))}
    ]
  end

  # The option result List: templated over the options path, one Button per
  # option whose child Text binds the template-relative "label" and whose
  # ashAction context carries the template-relative "value".
  defp option_list(base, options_path, call) do
    [
      %{
        "id" => "#{base}_options",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_option_button", "path" => options_path}
      },
      %{
        "id" => "#{base}_option_button",
        "component" => "Button",
        "variant" => "borderless",
        "child" => "#{base}_option_text",
        "action" => ash_action(call["name"], call["context"], "#{base}_option_button")
      },
      %{
        "id" => "#{base}_option_text",
        "component" => "Text",
        "text" => %{"@path" => "label"}
      }
    ]
  end

  # --- contexts and details ---

  # A picker context renders as a surface-level composite mirroring the
  # searchable-select pattern: a Card (`context_<name>`, the root child)
  # over a `_body` Column holding a label, the current selection (bound to
  # /context/<name>/label) with a Clear button (`context_clear`), a search
  # TextField (bound to /context/<name>/search) with a Button dispatching
  # `context_search` when the context declares option_search, and a result
  # List templated over /options/<name> whose per-option Button dispatches
  # `context_select` with the template-relative option "value". Every
  # context action carries the current /context map (and /query state on
  # query-enabled surfaces) so the server cascades under the client's
  # active state. Pickerless contexts (`picker false`) emit nothing — they
  # are selected through a table's `select_context` button.
  defp context_picker_components(_view, %{picker: false}), do: []

  defp context_picker_components(view, context) do
    base = "context_#{context.name}"
    name = to_string(context.name)
    searchable? = context.search_fields != []

    # The section renders as a Card (keeping the frozen `context_<name>` id
    # root children reference) over a `_body` Column holding the composite —
    # card chrome for every renderer; enhanced catalogs (see
    # priv/js/ash_a2ui_catalog.js) upgrade the body to a combobox.
    card = %{
      "id" => base,
      "component" => "Card",
      "child" => "#{base}_body"
    }

    section = %{
      "id" => "#{base}_body",
      "component" => "Column",
      "children" =>
        ["#{base}_label", "#{base}_selected_row"] ++
          ((searchable? && ["#{base}_controls"]) || []) ++ ["#{base}_options"]
    }

    header = [
      card,
      section,
      %{
        "id" => "#{base}_label",
        "component" => "Text",
        "text" => heading(3, context.label)
      },
      %{
        "id" => "#{base}_selected_row",
        "component" => "Row",
        "children" => ["#{base}_selected", "#{base}_clear_button"]
      },
      %{
        "id" => "#{base}_selected",
        "component" => "Text",
        "text" => %{"@path" => "/context/#{name}/label"}
      },
      %{
        "id" => "#{base}_clear_button",
        "component" => "Button",
        "variant" => "borderless",
        "child" => "#{base}_clear_text",
        "action" =>
          ash_action(
            "context_clear",
            %{"context" => name}
            |> put_query_binding(view)
            |> put_contexts_binding(view),
            "#{base}_clear_button"
          )
      },
      %{"id" => "#{base}_clear_text", "component" => "Text", "text" => t(view, msg("Clear"))}
    ]

    controls =
      if searchable? do
        [
          %{
            "id" => "#{base}_controls",
            "component" => "Row",
            "children" => ["#{base}_search_input", "#{base}_search_button"]
          },
          %{
            "id" => "#{base}_search_input",
            "component" => "TextField",
            "label" => t(view, msg("Search")),
            "value" => %{"@path" => "/context/#{name}/search"}
          },
          %{
            "id" => "#{base}_search_button",
            "component" => "Button",
            "child" => "#{base}_search_text",
            "action" =>
              ash_action(
                "context_search",
                %{
                  "context" => name,
                  "search" => %{"@path" => "/context/#{name}/search"}
                }
                |> put_contexts_binding(view),
                "#{base}_search_button"
              )
          },
          %{
            "id" => "#{base}_search_text",
            "component" => "Text",
            "text" => t(view, msg("Search"))
          }
        ]
      else
        []
      end

    options =
      option_list(base, "/options/#{name}", %{
        "name" => "context_select",
        "context" =>
          %{
            "context" => name,
            "value" => %{"@path" => "value"}
          }
          |> put_query_binding(view)
          |> put_contexts_binding(view)
      })

    header ++ controls ++ options
  end

  # The basic alert's message (3.42: a declared text, its link's words
  # in the sentence).
  defp basic_alert_message(_view, %AshA2ui.Alert{message: field}, path) when is_atom(field),
    do: %{"@path" => "#{path}/#{field}"}

  defp basic_alert_message(view, %AshA2ui.Alert{message_link: nil} = alert, _path),
    do: AshA2ui.Alert.text(alert, view.l10n)

  defp basic_alert_message(view, %AshA2ui.Alert{message_link: link} = alert, path) do
    {before, rest} = alert |> AshA2ui.Alert.text(view.l10n) |> AshA2ui.Alert.split()

    # A literal `${` in the words is escaped, so it is drawn as typed.
    escape = &String.replace(&1, "${", "\\${")

    %{
      "@call" => "formatString",
      "args" => %{
        "value" => escape.(before) <> "${" <> path <> "/#{link.label}}" <> escape.(rest)
      }
    }
  end

  # A :detail component renders its context's selected record: a heading
  # and one label/value Row per field, each value Text bound to the
  # absolute /detail/<context>/<field> path (an unselected context renders
  # empty values — the server writes %{}).
  # An alert (catalog 3.5) in the basic catalog: its title and message in a
  # Card, the link left out. A message text's `message_link` (3.42) leaves
  # its words in the sentence, not linked.
  defp detail_components(view, %{component: %{alert: %AshA2ui.Alert{} = alert}} = detail) do
    base = "detail_#{detail.name}"

    title =
      if alert.title,
        do: [
          %{
            "id" => "#{base}_title",
            "component" => "Text",
            "text" => heading(4, Label.translate(view.l10n, alert.title))
          }
        ],
        else: []

    message =
      if alert.message,
        do: [
          %{
            "id" => "#{base}_message",
            "component" => "Text",
            "text" => basic_alert_message(view, alert, detail.detail_path)
          }
        ],
        else: []

    [
      %{"id" => base, "component" => "Card", "child" => "#{base}_body"},
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" => Enum.map(title ++ message, & &1["id"])
      }
      | title ++ message
    ]
  end

  defp detail_components(view, detail) do
    base = "detail_#{detail.name}"
    marks = mark_sources(view, detail)

    field_rows =
      Enum.flat_map(detail.fields, fn field ->
        {value_id, value_components} = detail_value(view, detail, base, field)

        {mark_ids, mark} =
          basic_mark(marks, field, "#{base}_field_#{field}", "#{detail.detail_path}/")

        {receipt_ids, receipt} =
          basic_receipt_button(
            view,
            detail,
            field,
            "#{base}_field_#{field}",
            "#{detail.detail_path}/"
          )

        [
          %{
            "id" => "#{base}_field_#{field}",
            "component" => "Row",
            "children" => ["#{base}_label_#{field}", value_id | mark_ids ++ receipt_ids]
          },
          %{
            "id" => "#{base}_label_#{field}",
            "component" => "Text",
            "text" => heading(5, detail_field_label(view, field))
          }
          | value_components ++ mark ++ receipt
        ]
      end)

    {heading_ids, heading} = detail_heading(view, detail, base)

    [
      %{
        "id" => base,
        "component" => "Card",
        "child" => "#{base}_body"
      },
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" => heading_ids ++ Enum.map(detail.fields, &"#{base}_field_#{&1}")
      }
      | heading ++ field_rows
    ]
  end

  # A steps field (catalog 1.17) falls back to one plain Text row per step,
  # templated over the normalized `_steps_<field>` list: each row is the
  # step's whole `line` ("1. Placed · Complete · 3 Nov 2026").
  defp detail_value(view, detail, base, field) do
    case view.fields[field] do
      %{steps: true} -> steps_value(detail, base, field)
      _other -> plain_detail_value(view, detail, base, field)
    end
  end

  defp steps_value(detail, base, field) do
    value_id = "#{base}_value_#{field}"

    {value_id,
     [
       %{
         "id" => value_id,
         "component" => "Column",
         "children" => %{
           "componentId" => "#{base}_step_#{field}",
           "path" => "#{detail.detail_path}/_steps_#{field}"
         }
       },
       %{
         "id" => "#{base}_step_#{field}",
         "component" => "Text",
         "text" => %{"@path" => "line"}
       }
     ]}
  end

  defp plain_detail_value(view, detail, base, field) do
    linked_value(
      detail,
      field,
      %{
        "id" => "#{base}_value_#{field}",
        "component" => "Text",
        "text" => %{"@path" => detail_value_path(view, detail, field)}
      },
      "#{detail.detail_path}/"
    )
  end

  # A detail card's heading: its label, else its humanized name — none when
  # it sits in a `section` without a label of its own (the section's heading
  # names it).
  defp detail_heading(_view, %{component: %{section: section, label: nil}}, _base)
       when is_binary(section),
       do: {[], []}

  defp detail_heading(view, detail, base) do
    {["#{base}_heading"],
     [
       %{
         "id" => "#{base}_heading",
         "component" => "Text",
         "text" =>
           heading(3, AshA2ui.Experience.component_label(view, detail.component, detail.name))
       }
     ]}
  end

  # A badge field shows its badge text (the declared or humanized label), not
  # the raw value.
  defp detail_value_path(view, detail, field) do
    if ResolvedView.badge_field?(view.fields[field]),
      do: "#{detail.detail_path}/_badge_#{field}",
      else: "#{detail.detail_path}/#{field}"
  end

  defp detail_field_label(view, field) do
    case view.fields[field] do
      %{label: label} when is_binary(label) -> label
      _undeclared -> Label.resolve(view.l10n, nil, field)
    end
  end

  # --- reports ---

  # A :report component renders as a Card (`report_<name>`, the root child)
  # over a Column: a heading, one TextField per param (bound to the reserved
  # /report/<name>/params/<param> path), a Run Button dispatching the
  # `"report"` action with the current params, and a result List templated
  # over /report/<name>/rows — each row a Row of caption-labeled cells, one
  # per declared field, bound template-relative to the row map's keys.
  defp report_components(view, report) do
    base = "report_#{report.name}"

    param_inputs =
      Enum.map(report.params, fn param ->
        %{
          "id" => "#{base}_param_#{param}",
          "component" => "TextField",
          "label" => report_field_label(view, param),
          "value" => %{"@path" => "#{report.path}/params/#{param}"}
        }
        |> maybe_put(
          "placeholder",
          if(AshA2ui.Experience.admin?(view),
            do: translate_declared(view.l10n, Keyword.get(report.param_placeholders, param))
          )
        )
      end)

    cells =
      Enum.flat_map(report.fields, fn field ->
        cell_base = "#{base}_cell_#{field}"

        [
          %{
            "id" => cell_base,
            "component" => "Row",
            "children" => ["#{cell_base}_label", "#{cell_base}_value"]
          },
          %{
            "id" => "#{cell_base}_label",
            "component" => "Text",
            "text" => report_field_label(view, field),
            "variant" => "caption"
          },
          %{
            "id" => "#{cell_base}_value",
            "component" => "Text",
            "text" => %{"@path" => to_string(field)}
          }
        ]
      end)

    export_section =
      if report.export do
        export_components(view, report, "#{base}_export", %{
          "component" => to_string(report.name),
          "params" => %{"@path" => "#{report.path}/params"}
        })
      else
        []
      end

    [
      %{"id" => base, "component" => "Card", "child" => "#{base}_body"},
      %{
        "id" => "#{base}_body",
        "component" => "Column",
        "children" =>
          ["#{base}_heading"] ++
            Enum.map(report.params, &"#{base}_param_#{&1}") ++
            ["#{base}_run_button", "#{base}_loading", "#{base}_list"] ++
            ((report.export && ["#{base}_export_controls"]) || [])
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" =>
          heading(3, AshA2ui.Experience.component_label(view, report.component, report.name))
      },
      %{
        "id" => "#{base}_run_button",
        "component" => "Button",
        "child" => "#{base}_run_text",
        "action" =>
          ash_action(
            "report",
            %{
              "component" => to_string(report.name),
              "params" => %{"@path" => "#{report.path}/params"}
            },
            "#{base}_run_button"
          )
      },
      %{"id" => "#{base}_run_text", "component" => "Text", "text" => t(view, msg("Run"))},
      # Shown only while the reserved /ui/loading_visible holds its one entry
      # (AshA2ui.Loading): the rows are on their way, so an empty list is not
      # "no rows". A renderer may draw the item as a spinner; the stock fallback
      # is the Row with its text.
      %{
        "id" => "#{base}_loading",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_loading_item", "path" => "/ui/loading_visible"}
      },
      %{
        "id" => "#{base}_loading_item",
        "component" => "Row",
        "children" => ["#{base}_loading_text"]
      },
      %{"id" => "#{base}_loading_text", "component" => "Text", "text" => t(view, msg("Loading"))},
      %{
        "id" => "#{base}_list",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_row", "path" => "#{report.path}/rows"}
      },
      %{
        "id" => "#{base}_row",
        "component" => "Card",
        "child" => "#{base}_row_content"
      },
      %{
        "id" => "#{base}_row_content",
        "component" => "Row",
        "children" => Enum.map(report.fields, &"#{base}_cell_#{&1}")
      }
    ] ++ param_inputs ++ cells ++ export_section
  end

  defp report_field_label(view, field) do
    case {view.fields[field], view.arguments[field]} do
      {%{label: label}, _argument} when is_binary(label) -> label
      {_field, %{label: label}} when is_binary(label) -> label
      _undeclared -> Label.resolve(view.l10n, nil, field)
    end
  end

  # --- charts ---

  # A :chart component renders as a Card (`chart_<name>`, the root child)
  # over the admin catalog's `chart`: the declared shape (type, x, series,
  # band, and from 3.51 events, rules and what the rows are), the points
  # bound to the reserved /chart/<name>/points, the declared params as
  # TextFields, and a Run Button dispatching the `"chart"` action carried on
  # the chart component itself. The renderer draws the plot and the
  # captioned, visually hidden data table; the encoder ships structure only.
  defp chart_components(view, chart) do
    base = "chart_#{chart.name}"
    title = AshA2ui.Experience.component_label(view, chart.component, chart.name)

    [
      %{
        "id" => base,
        "component" => "chart",
        "type" => to_string(chart.type),
        "title" => Chart.title(chart.component, title, view.l10n),
        "x" => chart_key(view, chart.x),
        "series" =>
          Enum.map(chart.y, fn key ->
            Map.update!(
              chart_key(view, key),
              "label",
              &Chart.series_label(chart.component, &1, view.l10n)
            )
          end),
        "strings" => Chart.strings(view.l10n),
        "points" => %{"@path" => "#{chart.path}/points"},
        # The controls the element draws: one input per declared param,
        # bound to the reserved /chart/<name>/params/<param> paths, and the
        # Run button's action envelope.
        "params" =>
          Enum.map(chart.params, fn param ->
            %{
              "key" => Atom.to_string(param),
              "label" => report_field_label(view, param),
              "path" => "#{chart.path}/params/#{param}"
            }
            |> maybe_put(
              "placeholder",
              translate_declared(view.l10n, Keyword.get(chart.param_placeholders, param))
            )
          end),
        # A bare event, the documentPane's toggleAction shape: the element
        # sends it through dispatchActionSpec, which wraps the catalog id.
        "runAction" => %{
          "name" => "chart",
          "context" => %{
            "component" => to_string(chart.name),
            "params" => %{"@path" => "#{chart.path}/params"}
          }
        }
      }
      |> maybe_put("band", Chart.band_shape(chart.band))
      |> maybe_put("events", chart.events && %{"key" => Atom.to_string(chart.events)})
      |> put_true("simulated", chart.component.simulated)
      |> put_true("synthetic", chart.component.synthetic)
      |> put_calibration(view, chart)
    ]
  end

  # 3.51: a calibration's bucket count, and with `rules` the thresholds and
  # the row keys that say where they come from and how old they are.
  defp put_calibration(wire, view, %{type: :calibration, rules: []}),
    do: Map.put(wire, "count", chart_key(view, Chart.count_key()))

  defp put_calibration(wire, view, %{type: :calibration, rules: rules}) do
    [source, age] = Chart.band_facts(rules)

    Map.merge(wire, %{
      "count" => chart_key(view, Chart.count_key()),
      "rules" => Enum.map(rules, &chart_key(view, &1)),
      "bandSource" => chart_key(view, source),
      "bandAge" => chart_key(view, age)
    })
  end

  defp put_calibration(wire, _view, _chart), do: wire

  defp put_true(wire, key, true), do: Map.put(wire, key, true)
  defp put_true(wire, _key, _not_declared), do: wire

  defp chart_key(view, key),
    do: %{"key" => Atom.to_string(key), "label" => report_field_label(view, key)}

  # --- tapes (see AshA2ui.Tape) ---

  defp tape_id(component), do: "tape_#{AshA2ui.Component.key(component)}"

  # The admin catalog's timeScrubber (3.52): the state bound whole, so a
  # refresh moves the window, the moments and the words together.
  defp tape_component(view, tape) do
    %{
      "id" => tape_id(tape.component),
      "component" => "timeScrubber",
      "label" => AshA2ui.Experience.component_label(view, tape.component, tape.name),
      "tape" => %{"@path" => tape.path},
      # A bare event, as the chart's runAction: the element adds the moment.
      "moveAction" => %{"name" => "tape", "context" => %{"component" => to_string(tape.name)}},
      "strings" => AshA2ui.Tape.strings(view.l10n, world_of(view, tape))
    }
  end

  # The basic composition: the moment shown, what the tape has to say, a
  # date and time field with its button, the way back to now, and the
  # moments as a list of buttons.
  defp basic_tape_components(view, tape) do
    base = tape_id(tape.component)
    context = %{"component" => to_string(tape.name)}

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading readout notices controls moments), &"#{base}_#{&1}")
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(2, AshA2ui.Experience.component_label(view, tape.component, tape.name))
      },
      %{
        "id" => "#{base}_readout",
        "component" => "Text",
        "text" => %{"@path" => "#{tape.path}/readout"}
      },
      %{
        "id" => "#{base}_notices",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_notice", "path" => "#{tape.path}/notices"}
      },
      %{
        "id" => "#{base}_notice",
        "component" => "Text",
        "text" => %{"@path" => "text"},
        "variant" => "caption"
      },
      %{
        "id" => "#{base}_controls",
        "component" => "Row",
        "align" => "end",
        "children" => Enum.map(~w(input show now), &"#{base}_#{&1}")
      },
      %{
        "id" => "#{base}_input",
        "component" => "DateTimeInput",
        "label" => t(view, msg("Moment (UTC)")),
        "value" => %{"@path" => "#{tape.path}/input"},
        "enableDate" => true,
        "enableTime" => true
      },
      %{
        "id" => "#{base}_moments",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_moment", "path" => "#{tape.path}/marks"}
      },
      %{
        "id" => "#{base}_moment",
        "component" => "Row",
        "align" => "center",
        "children" => ["#{base}_mark", "#{base}_mark_when"]
      },
      %{
        "id" => "#{base}_mark_when",
        "component" => "Text",
        "text" => %{"@path" => "when"},
        "variant" => "caption"
      }
    ] ++
      tape_button(
        "#{base}_show",
        t(view, msg("Show this moment")),
        Map.put(context, "at", %{"@path" => "#{tape.path}/input"})
      ) ++
      tape_button("#{base}_now", t(view, msg("Return to now")), Map.put(context, "now", true)) ++
      tape_button(
        "#{base}_mark",
        %{"@path" => "label"},
        Map.put(context, "at", %{"@path" => "at"})
      )
  end

  defp tape_button(id, text, context) do
    [
      %{
        "id" => id,
        "component" => "Button",
        "child" => "#{id}_text",
        "action" => ash_action("tape", context, id)
      },
      %{"id" => "#{id}_text", "component" => "Text", "text" => text}
    ]
  end

  # --- graphs (see AshA2ui.Graph) ---

  defp graph_id(component), do: "graph_#{AshA2ui.Component.key(component)}"

  # The outline of a graph is a tree, every branch of it open.
  defp graph_outline(graph),
    do: %{name: graph.name, context: graph.context, path: "#{graph.path}/outline"}

  # The admin catalog's graphView (3.58), and the treeView it has beside the drawing.
  defp graph_components(view, graph) do
    id = graph_id(graph.component)
    outline = graph_outline(graph)

    choosing = %{
      "selected" => %{"@path" => "/context/#{graph.context}/value"},
      "selectAction" => %{
        "action" => "context_select",
        "context" => tree_select_context(view, outline)
      }
    }

    [
      Map.merge(choosing, %{
        "id" => id,
        "component" => "graphView",
        "label" => AshA2ui.Experience.component_label(view, graph.component, graph.name),
        "graph" => %{"@path" => graph.path},
        "child" => "#{id}_outline",
        "strings" => AshA2ui.Graph.strings(view.l10n)
      }),
      Map.merge(choosing, %{
        "id" => "#{id}_outline",
        "component" => "treeView",
        "label" => t(view, msg("As a list")),
        "tree" => %{"@path" => outline.path},
        "strings" => AshA2ui.Tree.strings(view.l10n)
      })
    ]
  end

  # The basic composition has no drawing: the outline has everything.
  defp basic_graph_components(view, graph) do
    base = graph_id(graph.component)
    outline = graph_outline(graph)
    text = &%{"id" => "#{base}_#{&1}", "component" => "Text", "text" => &2}

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading notices counts outline), &"#{base}_#{&1}")
      },
      text.(
        "heading",
        heading(2, AshA2ui.Experience.component_label(view, graph.component, graph.name))
      ),
      basic_bound_list("#{base}_notices", "#{base}_notice", "#{graph.path}/notices"),
      text.("notice", %{"@path" => "text"}),
      text.("counts", %{"@path" => "#{graph.path}/counts"}),
      basic_bound_list("#{base}_outline", "#{base}_outline_1", "#{outline.path}/nodes")
      | Enum.flat_map(
          1..AshA2ui.Tree.basic_levels(),
          &basic_tree_node(
            view,
            outline,
            "#{base}_outline_#{&1}",
            "#{base}_outline_#{&1 + 1}",
            &1
          )
        )
    ]
  end

  # --- comparisons (see AshA2ui.Diff) ---

  defp diff_id(component), do: "diff_#{AshA2ui.Component.key(component)}"

  # The admin catalog's diffView (3.57): the state bound whole, and what the button of
  # a line with a receipt does.
  defp diff_component(view, diff) do
    component = %{
      "id" => diff_id(diff.component),
      "component" => "diffView",
      "label" => AshA2ui.Experience.component_label(view, diff.component, diff.name),
      "diff" => %{"@path" => diff.path},
      "strings" => AshA2ui.Diff.strings(view.l10n)
    }

    if diff_receipts?(view, diff),
      do: Map.put(component, "receiptAction", diff_receipt_action(view)),
      else: component
  end

  # A receipt explains a value of the world it reads, as with a field's (see
  # receipt_sources/2), and one button cannot open receipts of two contexts.
  defp diff_receipts?(%{receipts: receipts}, %{component: %{world: world}}) do
    match?([_context], receipts |> Enum.map(& &1.context) |> Enum.uniq()) and
      Enum.all?(receipts, &(&1.component.world == world))
  end

  defp diff_receipt_action(%{receipts: [%{context: context} | _same]} = view) do
    %{
      "label" => t(view, msg("Where this line came from")),
      "action" => "context_select",
      "context" => receipt_context(view, %{"context" => to_string(context)})
    }
  end

  # The basic composition: for each part the lines of one side, then of the other.
  defp basic_diff_components(view, diff) do
    base = diff_id(diff.component)
    path = diff.path
    text = &%{"id" => "#{base}_#{&1}", "component" => "Text", "text" => &2}

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading title notices counts hunks), &"#{base}_#{&1}")
      },
      text.(
        "heading",
        heading(2, AshA2ui.Experience.component_label(view, diff.component, diff.name))
      ),
      text.("title", %{"@path" => "#{path}/title"}),
      text.("counts", %{"@path" => "#{path}/counts"}),
      text.("notice", %{"@path" => "text"}),
      basic_bound_list("#{base}_notices", "#{base}_notice", "#{path}/notices"),
      basic_bound_list("#{base}_hunks", "#{base}_hunk", "#{path}/hunks"),
      %{
        "id" => "#{base}_hunk",
        "component" => "Column",
        "children" => Enum.map(~w(header notes left right), &"#{base}_#{&1}")
      },
      text.("header", %{"@path" => "header"}),
      basic_bound_list("#{base}_notes", "#{base}_notice", "notes")
      | Enum.flat_map(~w(left right), &basic_diff_side(view, diff, base, &1))
    ]
  end

  defp basic_diff_side(view, diff, base, side) do
    id = "#{base}_#{side}"

    {receipt_ids, receipt} =
      if diff_receipts?(view, diff), do: basic_diff_receipt(view, id), else: {[], []}

    [
      %{"id" => id, "component" => "Column", "children" => ["#{id}_top", "#{id}_lines"]},
      %{
        "id" => "#{id}_top",
        "component" => "Row",
        "children" => ["#{id}_label", "#{id}_links"]
      },
      %{
        "id" => "#{id}_label",
        "component" => "Text",
        "text" => %{"@path" => "#{diff.path}/#{side}/label"},
        "variant" => "caption"
      },
      basic_bound_list("#{id}_links", "#{id}_link", "#{diff.path}/#{side}/link"),
      %{"id" => "#{id}_link", "component" => "Text", "text" => %{"@path" => "markdown"}},
      basic_bound_list("#{id}_lines", "#{id}_line", side),
      %{
        "id" => "#{id}_line",
        "component" => "Row",
        "children" => ["#{id}_text" | receipt_ids]
      },
      %{"id" => "#{id}_text", "component" => "Text", "text" => %{"@path" => "text"}}
      | receipt
    ]
  end

  defp basic_diff_receipt(view, id) do
    id = "#{id}_receipt"
    button = "#{id}_button"

    {[id],
     [
       basic_bound_list(id, button, "receipt"),
       %{
         "id" => button,
         "component" => "Button",
         "variant" => "borderless",
         "child" => "#{id}_text",
         "action" => ash_action("context_select", receipt_select(view, "address"), button)
       },
       %{
         "id" => "#{id}_text",
         "component" => "Text",
         "text" => diff_receipt_action(view)["label"]
       }
     ]}
  end

  # --- trees (see AshA2ui.Tree) ---

  defp tree_id(component), do: "tree_#{AshA2ui.Component.key(component)}"

  # The admin catalog's treeView (3.56): the state bound whole, the event that
  # opens an entry and the one that chooses it.
  defp tree_component(view, tree) do
    %{
      "id" => tree_id(tree.component),
      "component" => "treeView",
      "label" => AshA2ui.Experience.component_label(view, tree.component, tree.name),
      "tree" => %{"@path" => tree.path},
      "selected" => %{"@path" => "/context/#{tree.context}/value"},
      "openAction" => %{"action" => "tree", "context" => tree_context(view, tree)},
      "selectAction" => %{
        "action" => "context_select",
        "context" => tree_select_context(view, tree)
      },
      "strings" => AshA2ui.Tree.strings(view.l10n)
    }
  end

  defp tree_context(view, tree),
    do: put_contexts_binding(%{"tree" => to_string(tree.name)}, view)

  defp tree_select_context(view, tree) do
    %{"context" => to_string(tree.context)}
    |> put_query_binding(view)
    |> put_contexts_binding(view)
  end

  # The basic composition: lists in lists. Its templates are written out level by
  # level, so it has AshA2ui.Tree.basic_levels/0 of them; the state opens no
  # deeper there, and says so.
  defp basic_tree_components(view, tree) do
    base = tree_id(tree.component)

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading notices nodes), &"#{base}_#{&1}")
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(2, AshA2ui.Experience.component_label(view, tree.component, tree.name))
      },
      basic_bound_list("#{base}_notices", "#{base}_notice", "#{tree.path}/notices"),
      %{"id" => "#{base}_notice", "component" => "Text", "text" => %{"@path" => "text"}},
      basic_bound_list("#{base}_nodes", "#{base}_1", "#{tree.path}/nodes")
      | Enum.flat_map(
          1..AshA2ui.Tree.basic_levels(),
          &basic_tree_node(view, tree, "#{base}_#{&1}", "#{base}_#{&1 + 1}", &1)
        )
    ]
  end

  defp basic_bound_list(id, template, path) do
    %{
      "id" => id,
      "component" => "List",
      "children" => %{"componentId" => template, "path" => path}
    }
  end

  defp basic_tree_node(view, tree, id, below, level) do
    last? = level == AshA2ui.Tree.basic_levels()

    select_context =
      view |> tree_select_context(tree) |> Map.put("value", %{"@path" => "id"})

    open_context =
      view
      |> tree_context(tree)
      |> Map.merge(%{
        "open" => %{"@path" => "#{tree.path}/open"},
        "path" => %{"@path" => "path"},
        "to" => %{"@path" => "to"}
      })

    [
      %{
        "id" => id,
        "component" => "Column",
        "children" =>
          Enum.map(~w(row link meta notes), &"#{id}_#{&1}") ++
            if(last?, do: [], else: ["#{id}_below"])
      },
      %{
        "id" => "#{id}_row",
        "component" => "Row",
        "align" => "center",
        "children" => Enum.map(~w(label words toggle select), &"#{id}_#{&1}")
      },
      %{"id" => "#{id}_label", "component" => "Text", "text" => %{"@path" => "label"}},
      basic_bound_list("#{id}_words", "#{id}_word", "words"),
      %{
        "id" => "#{id}_word",
        "component" => "Text",
        "text" => %{"@path" => "text"},
        "variant" => "caption"
      },
      basic_bound_list("#{id}_toggle", "#{id}_toggle_button", "toggle"),
      %{
        "id" => "#{id}_toggle_button",
        "component" => "Button",
        "variant" => "borderless",
        "child" => "#{id}_toggle_text",
        "action" => ash_action("tree", open_context, "#{id}_toggle_button")
      },
      %{"id" => "#{id}_toggle_text", "component" => "Text", "text" => %{"@path" => "text"}},
      basic_bound_list("#{id}_select", "#{id}_select_button", "select"),
      %{
        "id" => "#{id}_select_button",
        "component" => "Button",
        "variant" => "borderless",
        "child" => "#{id}_select_text",
        "action" => ash_action("context_select", select_context, "#{id}_select_button")
      },
      %{
        "id" => "#{id}_select_text",
        "component" => "Text",
        "text" => context_select_label(view, tree.context)
      },
      basic_bound_list("#{id}_link", "#{id}_link_text", "link"),
      %{"id" => "#{id}_link_text", "component" => "Text", "text" => %{"@path" => "markdown"}},
      basic_bound_list("#{id}_meta", "#{id}_fact", "meta"),
      %{
        "id" => "#{id}_fact",
        "component" => "Row",
        "children" => ["#{id}_fact_label", "#{id}_fact_text"]
      },
      %{
        "id" => "#{id}_fact_label",
        "component" => "Text",
        "text" => %{"@path" => "label"},
        "variant" => "caption"
      },
      %{"id" => "#{id}_fact_text", "component" => "Text", "text" => %{"@path" => "text"}},
      basic_bound_list("#{id}_notes", "#{id}_note", "notes"),
      %{"id" => "#{id}_note", "component" => "Text", "text" => %{"@path" => "text"}}
    ] ++ if(last?, do: [], else: [basic_bound_list("#{id}_below", below, "nodes")])
  end

  # --- log tails (see AshA2ui.LogTail) ---

  defp log_tail_id(component), do: "log_tail_#{AshA2ui.Component.key(component)}"

  # The admin catalog's logTail (3.54): the state bound whole. It holds at most
  # `limit` lines, so an append replaces it.
  defp log_tail_component(view, tail) do
    %{
      "id" => log_tail_id(tail.component),
      "component" => "logTail",
      "label" => AshA2ui.Experience.component_label(view, tail.component, tail.name),
      "log" => %{"@path" => tail.path},
      "limit" => tail.limit,
      "follow" => tail.follow,
      "strings" => AshA2ui.LogTail.strings(view.l10n)
    }
  end

  # The basic composition: what the log has to say, and its lines as one
  # block of preformatted text.
  defp basic_log_tail_components(view, tail) do
    base = log_tail_id(tail.component)

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading readout notices block), &"#{base}_#{&1}")
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(2, AshA2ui.Experience.component_label(view, tail.component, tail.name))
      },
      %{
        "id" => "#{base}_readout",
        "component" => "Text",
        "text" => %{"@path" => "#{tail.path}/readout"},
        "variant" => "caption"
      },
      %{
        "id" => "#{base}_notices",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_notice", "path" => "#{tail.path}/notices"}
      },
      %{"id" => "#{base}_notice", "component" => "Text", "text" => %{"@path" => "text"}},
      %{
        "id" => "#{base}_block",
        "component" => "Text",
        "text" => %{"@path" => "#{tail.path}/block"}
      }
    ]
  end

  # --- receipts (see AshA2ui.Receipt) ---

  defp receipt_id(component), do: "receipt_#{AshA2ui.Component.key(component)}"

  # The admin catalog's receiptDrawer (3.53): the state bound whole. Placed in
  # a layout's column it is a pane there; anywhere else it opens over the page.
  defp receipt_component(view, receipt) do
    placed? =
      view.layout && Enum.any?(view.layout.columns, &(receipt.name in (&1.components || [])))

    %{
      "id" => receipt_id(receipt.component),
      "component" => "receiptDrawer",
      "label" => receipt_label(view, receipt),
      "receipt" => %{"@path" => receipt.path},
      "presentation" => if(placed?, do: "pane", else: "drawer"),
      "closeAction" => %{
        "label" => t(view, msg("Close")),
        "action" => "context_clear",
        "context" => receipt_context(view, %{"context" => to_string(receipt.context)})
      },
      "strings" => AshA2ui.Receipt.strings(view.l10n)
    }
  end

  defp receipt_label(view, receipt),
    do: AshA2ui.Experience.component_label(view, receipt.component, receipt.name)

  defp receipt_context(view, context),
    do: context |> put_query_binding(view) |> put_contexts_binding(view)

  defp receipt_select(view, address) do
    # The compiler checked that every receipt of the surface has one context.
    [%{context: context} | _same] = view.receipts
    receipt_context(view, %{"context" => to_string(context), "value" => %{"@path" => address}})
  end

  defp receipt_button_label(view, field) do
    t(view, msg("Receipt for %{field}"), field: detail_field_label(view, field))
  end

  # A receipt explains a value of the world it reads: a component of the other
  # one (`world :live`) has no button to it.
  defp receipt_sources(view, %{component: component} = scope) do
    names = Map.get(scope, :fields) || component.fields

    if Enum.any?(view.receipts, &(&1.component.world != component.world)),
      do: %{},
      else: AshA2ui.Receipt.sources(view.fields, names, AshA2ui.Matrix.beside(component))
  end

  # Catalog 3.53: a field with a receipt is drawn with a button that selects
  # its address: `receipt` is the entry, shaped like a rowActions entry, and
  # `receiptAddress` binds the address, without which there is no button.
  defp put_receipt_action(display, view, sources, field, binding, base) do
    if Map.has_key?(sources, field) do
      address = "#{base}_receipt_#{field}/0/address"

      Map.merge(display, %{
        "receipt" => %{
          "label" => receipt_button_label(view, field),
          "action" => "context_select",
          "context" => receipt_select(view, address)
        },
        "receiptAddress" => %{binding => address}
      })
    else
      display
    end
  end

  # Catalog 3.62: the value's mark, the `{mark, label}` its record carries
  # (`AshA2ui.Mark`). 3.64: its assurance and its disagreement, each a
  # `{value, label}` (`AshA2ui.Gauge`). 3.67: the value against its limit
  # (`AshA2ui.Meter`). 3.71: what each source says of it (`AshA2ui.Claims`). 3.76:
  # its yes or its no (`AshA2ui.Sign`).
  defp put_mark(display, marks, field, binding, base) do
    for channel <- channels(marks, field), into: display do
      {to_string(channel), %{binding => "#{base}_#{channel}_#{field}"}}
    end
  end

  # Catalog 3.77: the title's gauges at the foot of its row.
  defp put_gauge_place(column, %{title: field, gauges: :foot}, field),
    do: Map.put(column, "gaugePlace", "foot")

  defp put_gauge_place(column, _layout, _field), do: column

  # Catalog 3.81: the title's mark beside it, as its sign.
  defp put_mark_place(column, %{title: field, mark_place: :beside}, field),
    do: Map.put(column, "markPlace", "beside")

  defp put_mark_place(column, _layout, _field), do: column

  # What the record says is of the value it holds. A change that is not saved is
  # drawn in its place, and nothing vouches for that one.
  defp put_mark_unsaved(display, view)
       when is_map_key(display, "edit") or is_map_key(display, "preview") do
    for channel <- AshA2ui.Mark.channels(),
        channel not in [:claims, :sign] and is_map_key(display, to_string(channel)),
        into: display,
        do: {"#{channel}Unsaved", not_known(channel, view.l10n)}
  end

  defp put_mark_unsaved(display, _view), do: display

  defp not_known(:mark, l10n), do: AshA2ui.Mark.label(:unknown, l10n)
  defp not_known(:meter, l10n), do: AshA2ui.Meter.unknown(l10n)["words"]
  defp not_known(kind, l10n), do: AshA2ui.Gauge.label(kind, nil, l10n)

  defp channels(marks, field),
    do: Enum.filter(AshA2ui.Mark.channels(), &Map.has_key?(marks, {&1, field}))

  defp mark_sources(view, %{component: component} = scope) do
    names = Map.get(scope, :fields) || component.fields
    AshA2ui.Mark.sources(view.fields, names, AshA2ui.Matrix.beside(component))
  end

  # The basic catalog has no outline, ticks or bar to draw: each is its words,
  # beside the value. The ids for the value's row, and the components.
  defp basic_mark(marks, field, owner, base) do
    texts =
      for channel <- channels(marks, field) do
        %{
          "id" => "#{owner}_#{channel}",
          "component" => "Text",
          "text" => %{"@path" => "#{base}_#{channel}_#{field}/label"},
          "variant" => "caption"
        }
      end

    {Enum.map(texts, & &1["id"]), texts}
  end

  # The basic composition's button, in a slot the record fills when the value
  # has an address: the ids for the value's row, and the components.
  defp basic_receipt_button(view, scope, field, owner, base) do
    if Map.has_key?(receipt_sources(view, scope), field),
      do: basic_receipt_slot(view, field, owner, "#{base}_receipt_#{field}"),
      else: {[], []}
  end

  defp basic_receipt_slot(view, field, owner, path) do
    id = "#{owner}_receipt"

    {[id],
     [
       %{
         "id" => id,
         "component" => "List",
         "children" => %{"componentId" => "#{id}_button", "path" => path}
       },
       %{
         "id" => "#{id}_button",
         "component" => "Button",
         "variant" => "borderless",
         "child" => "#{id}_text",
         "action" => ash_action("context_select", receipt_select(view, "address"), "#{id}_button")
       },
       %{
         "id" => "#{id}_text",
         "component" => "Text",
         "text" => receipt_button_label(view, field)
       }
     ]}
  end

  # The basic composition: what the receipt has to say as a whole, its steps
  # as a list, each with its rows under it, where it was cut, and the way back.
  defp basic_receipt_components(view, receipt) do
    base = receipt_id(receipt.component)
    path = receipt.path

    [
      %{
        "id" => base,
        "component" => "Column",
        "children" => Enum.map(~w(heading subject notices steps cut close), &"#{base}_#{&1}")
      },
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(2, receipt_label(view, receipt))
      },
      %{
        "id" => "#{base}_subject",
        "component" => "Text",
        "text" => %{"@path" => "#{path}/subject"}
      },
      %{
        "id" => "#{base}_notices",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_notice", "path" => "#{path}/notices"}
      },
      %{"id" => "#{base}_notice", "component" => "Text", "text" => %{"@path" => "text"}},
      %{
        "id" => "#{base}_steps",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_step", "path" => "#{path}/steps"}
      },
      %{
        "id" => "#{base}_step",
        "component" => "Column",
        "children" => ["#{base}_step_title", "#{base}_step_rows"]
      },
      %{
        "id" => "#{base}_step_title",
        "component" => "Text",
        "text" => heading(3, %{"@path" => "title"})
      },
      %{
        "id" => "#{base}_step_rows",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_row", "path" => "rows"}
      },
      %{
        "id" => "#{base}_row",
        "component" => "Row",
        "children" => ["#{base}_row_label", "#{base}_row_text"]
      },
      %{
        "id" => "#{base}_row_label",
        "component" => "Text",
        "text" => %{"@path" => "label"},
        "variant" => "caption"
      },
      %{"id" => "#{base}_row_text", "component" => "Text", "text" => %{"@path" => "text"}},
      %{"id" => "#{base}_cut", "component" => "Text", "text" => %{"@path" => "#{path}/cut"}},
      %{
        "id" => "#{base}_close",
        "component" => "Button",
        "child" => "#{base}_close_text",
        "action" =>
          ash_action(
            "context_clear",
            receipt_context(view, %{"context" => to_string(receipt.context)}),
            "#{base}_close"
          )
      },
      %{"id" => "#{base}_close_text", "component" => "Text", "text" => t(view, msg("Close"))}
    ]
  end

  defp table_export_components(_view, %{export: nil}, _sfx), do: []

  defp table_export_components(view, table, sfx) do
    context =
      %{"component" => to_string(table.name)}
      |> put_query_binding(view)
      |> put_contexts_binding(view)

    export_components(view, table, "export#{sfx}", context)
  end

  # The shared export chrome of a table or report: an optional CheckBox per
  # exportable column (bound to the reserved /export/<name>/columns/<field>
  # paths — the frozen column-selection state) and the Export CSV Button
  # dispatching the "export" client action. A successful export answers
  # with the `downloadFile` callRendererFunction (see AshA2ui.Export).
  defp export_components(view, component, base, context) do
    export = component.export

    checkboxes =
      if export.column_select do
        Enum.map(export.columns, fn column ->
          %{
            "id" => "#{base}_column_#{column}",
            "component" => "CheckBox",
            "label" => report_field_label(view, column),
            "value" => %{"@path" => "/export/#{component.name}/columns/#{column}"}
          }
        end)
      else
        []
      end

    context =
      if export.column_select do
        Map.put(context, "columns", %{"@path" => "/export/#{component.name}/columns"})
      else
        context
      end

    [
      %{
        "id" => "#{base}_controls",
        "component" => "Row",
        "align" => "center",
        "children" => Enum.map(checkboxes, & &1["id"]) ++ ["#{base}_button"]
      },
      %{
        "id" => "#{base}_button",
        "component" => "Button",
        "child" => "#{base}_button_text",
        "action" => ash_action("export", context, "#{base}_button")
      },
      %{
        "id" => "#{base}_button_text",
        "component" => "Text",
        "text" => t(view, msg("Export CSV"))
      }
    ] ++ checkboxes
  end

  # --- nested forms ---

  # One nested-form section per `nested_form` entity: a heading, the current
  # rows (a List templated over /form/<argument> — every row map carries the
  # server-generated "_row" key the remove button's context binds), and the
  # mode-specific add mechanism. All row mutations round-trip through the
  # stateless `nested_add` / `nested_remove` actions, whose contexts carry
  # the current rows via a {"@path": "/form/<argument>"} binding; the server
  # rewrites the array wholesale.
  defp nested_form_components(view, nested, options) do
    base = "nested_#{nested.argument}"

    header = [
      %{
        "id" => "#{base}_heading",
        "component" => "Text",
        "text" => heading(3, nested.label)
      }
    ]

    case nested.mode do
      :create_inline ->
        [nested_section(base, ["#{base}_heading", "#{base}_rows", "#{base}_add_button"])] ++
          header ++
          nested_rows(view, base, nested, create_inline_row(view, nested, base)) ++
          nested_add_button(view, base, nested, %{
            "argument" => to_string(nested.argument),
            "rows" => %{"@path" => "/form/#{nested.argument}"}
          })

      :pick_existing ->
        picker = pick_existing_picker(view, nested, base, options)

        [nested_section(base, ["#{base}_heading", "#{base}_rows" | picker.children])] ++
          header ++ nested_rows(view, base, nested, pick_existing_row(base)) ++ picker.components
    end
  end

  defp nested_section(base, children) do
    %{"id" => base, "component" => "Column", "children" => children}
  end

  defp nested_rows(view, base, nested, {row_children, row_components}) do
    [
      %{
        "id" => "#{base}_rows",
        "component" => "List",
        "children" => %{"componentId" => "#{base}_row", "path" => "/form/#{nested.argument}"}
      },
      %{"id" => "#{base}_row", "component" => "Row", "children" => row_children}
    ] ++ row_components ++ nested_remove_button(view, base, nested)
  end

  # create_inline rows: one widget-mapped input per nested field bound to the
  # template-relative field path (conforming renderers resolve it to the
  # index-addressed /form/<argument>/<index>/<field> for two-way binding),
  # plus a per-field error Text bound to the row's "_error_<field>" mirror.
  defp create_inline_row(view, nested, base) do
    children =
      Enum.flat_map(nested.fields, fn field ->
        ["#{base}_input_#{field}", "#{base}_row_error_#{field}"]
      end) ++ ["#{base}_remove_button"]

    inputs = Enum.map(nested.fields, &nested_input(view, nested, base, &1))

    errors =
      Enum.map(nested.fields, fn field ->
        %{
          "id" => "#{base}_row_error_#{field}",
          "component" => "Text",
          "text" => %{"@path" => "_error_#{field}"},
          "variant" => "caption"
        }
      end)

    {children, inputs ++ errors}
  end

  defp pick_existing_row(base) do
    {
      ["#{base}_row_label", "#{base}_remove_button"],
      [
        %{
          "id" => "#{base}_row_label",
          "component" => "Text",
          "text" => %{"@path" => "label"}
        }
      ]
    }
  end

  # The pick_existing add mechanism: with option_search a search input +
  # result List whose option Buttons dispatch `nested_add` directly with the
  # template-relative option "value"; without one a ChoicePicker of the
  # loaded options (inline, limit-capped — the basic catalog constraint) bound to
  # /select/<argument>/picked plus an Add button carrying that binding.
  defp pick_existing_picker(view, %{search_fields: [_ | _]} = nested, base, _options) do
    name = to_string(nested.argument)

    %{
      children: ["#{base}_controls", "#{base}_options"],
      components:
        [
          %{
            "id" => "#{base}_controls",
            "component" => "Row",
            "children" => ["#{base}_search_input", "#{base}_search_button"]
          }
        ] ++
          search_controls(view, base, name) ++
          option_list(base, "/options/#{nested.argument}", %{
            "name" => "nested_add",
            "context" => %{
              "argument" => name,
              "value" => %{"@path" => "value"},
              "rows" => %{"@path" => "/form/#{nested.argument}"}
            }
          })
    }
  end

  defp pick_existing_picker(view, nested, base, options) do
    picker = %{
      "id" => "#{base}_picker",
      "component" => "ChoicePicker",
      "label" => t(view, msg("Add")),
      "variant" => "mutuallyExclusive",
      "value" => %{"@path" => "/select/#{nested.argument}/picked"},
      "options" => Map.fetch!(options, nested.argument)
    }

    %{
      children: ["#{base}_picker", "#{base}_add_button"],
      components:
        [picker] ++
          nested_add_button(view, base, nested, %{
            "argument" => to_string(nested.argument),
            "value" => %{"@path" => "/select/#{nested.argument}/picked"},
            "rows" => %{"@path" => "/form/#{nested.argument}"}
          })
    }
  end

  defp nested_add_button(view, base, _nested, context) do
    [
      %{
        "id" => "#{base}_add_button",
        "component" => "Button",
        "child" => "#{base}_add_text",
        "action" => ash_action("nested_add", context, "#{base}_add_button")
      },
      %{"id" => "#{base}_add_text", "component" => "Text", "text" => t(view, msg("Add"))}
    ]
  end

  defp nested_remove_button(view, base, nested) do
    [
      %{
        "id" => "#{base}_remove_button",
        "component" => "Button",
        "child" => "#{base}_remove_text",
        "action" =>
          ash_action(
            "nested_remove",
            %{
              "argument" => to_string(nested.argument),
              "row" => %{"@path" => "_row"},
              "rows" => %{"@path" => "/form/#{nested.argument}"}
            },
            "#{base}_remove_button"
          )
      },
      %{"id" => "#{base}_remove_text", "component" => "Text", "text" => t(view, msg("Remove"))}
    ]
  end

  # Nested inputs widget-map against the *destination* resource's attribute
  # types (the parent surface's field entities don't apply inside rows).
  defp nested_input(view, nested, base, field) do
    binding = %{"@path" => to_string(field)}
    label = Label.resolve(view.l10n, nil, field)
    id = "#{base}_input_#{field}"
    base_props = %{"id" => id, "label" => label, "value" => binding}

    type = attribute_type(nested.destination, field)
    constraints = attribute_constraints(nested.destination, field)

    case AshA2ui.TypeMapper.widget_for(type || Ash.Type.String, constraints) do
      :check_box ->
        Map.put(base_props, "component", "CheckBox")

      :choice_picker ->
        base_props
        |> Map.put("component", "ChoicePicker")
        |> Map.put("variant", "mutuallyExclusive")
        |> Map.put("options", choice_options(view, nested.destination, field))

      :date_time_input ->
        base_props
        |> Map.put("component", "DateTimeInput")
        |> Map.put("enableDate", true)
        |> Map.put("enableTime", not date_only?(nested.destination, field))

      _text_field ->
        text_field = Map.put(base_props, "component", "TextField")

        if numeric?(nested.destination, field) do
          Map.put(text_field, "variant", "number")
        else
          text_field
        end
    end
  end

  defp form_input(view, field_name, options) do
    field = view.fields[field_name]
    binding = %{"@path" => "/form/#{field_name}"}

    base = %{"id" => "form_input_#{field_name}", "label" => field.label, "value" => binding}

    case field.widget do
      :check_box ->
        base
        |> Map.put("component", "CheckBox")
        |> put_input_help(view, field)

      # Catalog 3.101: a boolean drawn as a switch; the basic catalog keeps
      # its check box.
      :switch ->
        base
        |> Map.put("component", "CheckBox")
        |> put_admin(view, "variant", "switch")
        |> put_input_help(view, field)

      :text_area ->
        base
        |> Map.put("component", "TextField")
        |> Map.put("variant", "longText")
        |> maybe_put("placeholder", argument_placeholder(view, field_name))
        |> put_text_limit(view, field)
        |> put_input_help(view, field)
        |> put_required(view, field)

      :file_upload ->
        file_upload(view, field_name, base)

      :choice_picker ->
        base
        |> Map.put("component", "ChoicePicker")
        |> Map.put("variant", "mutuallyExclusive")
        |> Map.put("options", picker_options(view, field_name, options))

      :date_time_input ->
        base
        |> Map.put("component", "DateTimeInput")
        |> Map.put("enableDate", true)
        |> Map.put("enableTime", not date_only?(view.resource, field_name))

      _text_field ->
        text_field =
          base
          |> Map.put("component", "TextField")
          |> maybe_put("placeholder", argument_placeholder(view, field_name))
          |> put_text_limit(view, field)
          |> put_input_help(view, field)
          |> put_required(view, field)

        if numeric?(view.resource, field_name) do
          Map.put(text_field, "variant", "number")
        else
          text_field
        end
    end
  end

  # Catalog 3.103: a text field the surface marks `required` says so on its
  # input (the admin TextField marks its label); sent only when declared, and
  # only on a TextField, the one input whose admin schema has the prop. Any
  # other input marked required is held for by the actionBar all the same.
  defp put_required(component, view, %{required: true}),
    do: put_admin(component, view, "required", true)

  defp put_required(component, _view, _field), do: component

  # Catalog 3.101: a prop only the admin catalog declares (the basic
  # inputs' schemas are strict).
  defp put_admin(component, view, key, value) do
    if Experience.admin?(view), do: Map.put(component, key, value), else: component
  end

  # Catalog 3.101: a text input's character limit (AshA2ui.LongText), with
  # the counter's words for a screen reader.
  defp put_text_limit(component, view, field) do
    max =
      AshA2ui.LongText.max_length(field, view.resource, [view.create_action, view.update_action])

    if Experience.admin?(view) do
      counter = t(view, msg("%{count} of %{max} characters"), count: "%{count}", max: "%{max}")
      Map.merge(component, AshA2ui.LongText.props(max, counter))
    else
      component
    end
  end

  # Catalog 3.101: the field's help (or its argument's), an info mark
  # beside the input's label.
  defp put_input_help(component, view, %{help: help}) when is_binary(help),
    do: put_admin(component, view, "help", Label.translate(view.l10n, help))

  defp put_input_help(component, _view, _field), do: component

  # Catalog 3.41: a form field that takes files (AshA2ui.Upload). The
  # admin fileUpload binds the files' descriptions at /form/<field> (and,
  # like the admin inputs, reads /errors/<field> itself); the basic catalog
  # has no upload input and draws nothing.
  defp file_upload(view, field_name, base) do
    case view.uploads do
      %{^field_name => upload} ->
        if Experience.admin?(view) do
          argument = Map.get(view.arguments, field_name)

          base
          |> Map.put("component", "fileUpload")
          |> Map.merge(
            AshA2ui.Upload.props(
              upload,
              view.l10n,
              argument && argument.placeholder,
              argument && argument.help
            )
          )
        else
          %{"id" => base["id"], "component" => "Column", "children" => []}
        end

      _not_an_upload ->
        %{"id" => base["id"], "component" => "Column", "children" => []}
    end
  end

  # An action argument's declared placeholder (`argument` entity), translated.
  defp argument_placeholder(view, name) do
    case view.arguments do
      %{^name => %{placeholder: placeholder}} -> placeholder
      _undeclared -> nil
    end
  end

  defp form_error(field_name) do
    %{
      "id" => "form_error_#{field_name}",
      "component" => "Text",
      "text" => %{"@path" => "/errors/#{field_name}"},
      "variant" => "caption"
    }
  end

  # Relationship selects use the loaded option list; enum-constrained
  # attributes keep their static `one_of` options. The basic-catalog
  # ChoicePicker only accepts a literal options array (each option's `value`
  # is a plain string, no data binding), so loaded options are emitted inline
  # here and mirrored at /options/<field> in the data model.
  defp picker_options(view, field_name, options) do
    if Map.has_key?(view.selects, field_name) do
      Map.fetch!(options, field_name)
    else
      choice_options(view, view.resource, field_name)
    end
  end

  defp choice_options(view, resource, field_name) do
    resource
    |> AshA2ui.TypeMapper.choices(field_name, view.l10n)
    |> Enum.map(fn {value, label} -> %{"label" => label, "value" => to_string(value)} end)
  end

  defp numeric?(resource, field_name),
    do: attribute_type(resource, field_name) in @numeric_types

  defp date_only?(resource, field_name),
    do: attribute_type(resource, field_name) == Ash.Type.Date

  # Filterable fields may be attributes or (expression-backed) calculations;
  # both carry a type + constraints for picker options and variants.
  defp attribute_type(resource, field_name) do
    case ResourceInfo.attribute(resource, field_name) ||
           ResourceInfo.calculation(resource, field_name) do
      %{type: type} -> Ash.Type.get_type(type)
      nil -> nil
    end
  end

  defp attribute_constraints(resource, field_name) do
    case ResourceInfo.attribute(resource, field_name) ||
           ResourceInfo.calculation(resource, field_name) do
      %{constraints: constraints} when is_list(constraints) -> constraints
      _ -> []
    end
  end

  # --- /query state ---

  # The initial data model carries the query state under "query": the single
  # table's state map, or (multi-table) an object keyed by table component
  # name covering every query-attached table. Callers that ran the queries
  # (AshA2ui.Info) pass the real state via `:query_state`; direct encoder
  # calls fall back to the declared defaults with counts derived from the
  # records at hand. Omitted entirely when no table declares a query.
  defp put_query_state(value, view, opts) do
    query_tables = Enum.filter(view.tables, & &1.query)

    cond do
      query_tables == [] ->
        value

      ResolvedView.multi_table?(view) ->
        states = Keyword.get(opts, :query_state) || %{}

        Map.put(
          value,
          "query",
          Map.new(query_tables, fn table ->
            rows = value["records"][to_string(table.name)] || []

            {to_string(table.name),
             Map.get(states, table.name) || default_state(view, table, rows)}
          end)
        )

      true ->
        state =
          Keyword.get(opts, :query_state) ||
            default_state(view, hd(query_tables), value["records"])

        Map.put(value, "query", state)
    end
  end

  defp default_state(view, table, records) do
    AshA2ui.QueryRunner.state(
      table.query,
      AshA2ui.QueryRunner.default_params(table),
      length(records),
      false,
      view.l10n
    )
  end

  # The reserved /prompt state: one empty values map per prompt-enabled row
  # action, so the Modal inputs always have a bindable path. Omitted
  # entirely on surfaces without prompts (frozen shape unchanged).
  defp put_prompt_state(value, view) do
    prompt_values =
      for {name, %{prompt_fields: [_ | _] = fields}} <- view.actions, into: %{} do
        {to_string(name), Map.new(fields, &{to_string(&1), ""})}
      end

    prompt_selects =
      for {name, fields} <- view.prompts,
          composite =
            Enum.filter(fields, &(searchable_prompt_field?(&1) or scoped_prompt_field?(&1))),
          composite != [],
          into: %{} do
        {to_string(name),
         Map.new(composite, &{to_string(&1.name), %{"search" => "", "label" => ""}})}
      end

    # Scoped prompt fields (prompt_options): the row's options and the row
    # itself, both written by the `prompt` pre-fill; empty until a prompt
    # opens.
    prompt_options =
      for {name, fields} <- view.prompts,
          scoped = Enum.filter(fields, &scoped_prompt_field?/1),
          scoped != [],
          into: %{} do
        {to_string(name), Map.new(scoped, &{to_string(&1.name), []})}
      end

    state =
      %{"values" => prompt_values}
      |> put_unless_empty("select", prompt_selects)
      |> put_unless_empty("options", prompt_options)
      |> put_unless_empty("record", Map.new(prompt_options, fn {name, _fields} -> {name, ""} end))

    if prompt_values == %{}, do: value, else: Map.put(value, "prompt", state)
  end

  defp put_unless_empty(map, _key, empty) when map_size(empty) == 0, do: map
  defp put_unless_empty(map, key, value), do: Map.put(map, key, value)

  defp searchable_prompt_field?(%{widget: :select, select: %{search_fields: [_ | _]}}), do: true
  defp searchable_prompt_field?(_field), do: false

  defp scoped_prompt_field?(%{widget: :select, select: %{scope: %{}}}), do: true
  defp scoped_prompt_field?(_field), do: false

  # The reserved /ui/wizard state (step 0) — only on surfaces whose form
  # declares steps (frozen shape unchanged everywhere else).
  defp put_wizard_state(value, view) do
    if AshA2ui.Wizard.stepped?(view) do
      Map.update!(value, "ui", &Map.put(&1, "wizard", AshA2ui.Wizard.state(view, 0)))
    else
      value
    end
  end

  # A form bound to a context opens on its record (`AshA2ui.ContextForm`):
  # its state, built with the record, replaces the form's and the panel's
  # initial values (`:context_form_state`, from `AshA2ui.Info`).
  defp put_context_form_state(value, opts) do
    case Keyword.get(opts, :context_form_state) do
      nil ->
        value

      state ->
        Enum.reduce(state, value, fn
          {"/form", form}, acc -> Map.put(acc, "form", form)
          {"/select", select}, acc -> Map.put(acc, "select", select)
          {"/ui/" <> key, ui}, acc -> put_in(acc, ["ui", key], ui)
        end)
    end
  end

  # --- experience-layer state ---

  # The experience layer's part of the initial data model: the `/ui`
  # task-mode region (intent / panel / feedback, see AshA2ui.Experience),
  # per-table empty-state sentinels, and the pagination sentinels on every
  # query state. Sentinels are re-derived from the rows at hand, so explicit
  # `:query_state` opts (states carried from the client) are adorned the
  # same way.
  defp put_experience_state(value, view, opts) do
    value
    |> Map.update!("ui", &Map.merge(&1, Experience.ui_data(view)))
    |> put_empty_state(view, opts)
    |> put_pagination_sentinels(view)
  end

  defp put_empty_state(value, view, opts) do
    Enum.reduce(view.tables, value, fn table, acc ->
      rows = if unread?(table, opts), do: :unread, else: rows_at(value, view, table)
      Map.merge(acc, Experience.empty_data(view, table, rows))
    end)
  end

  defp unread?(table, opts), do: table.name in Keyword.get(opts, :unread, [])

  defp put_pagination_sentinels(value, view) do
    query_tables = Enum.filter(view.tables, & &1.query)

    cond do
      query_tables == [] ->
        value

      ResolvedView.multi_table?(view) ->
        Map.update!(value, "query", fn states ->
          Map.new(states, &adorned_table_state(&1, value, view, query_tables))
        end)

      true ->
        [single] = query_tables

        Map.update!(
          value,
          "query",
          &adorned_query_state(view, &1, value |> rows_at(view, single) |> length())
        )
    end
  end

  # The pagination sentinels plus — when the admin catalog is selected —
  # the plain boolean pagination props the semantic Pagination component
  # binds (a no-op under the basic catalog).
  defp adorned_query_state(view, state, count) do
    state
    |> Experience.with_pagination_sentinels(count, view.l10n)
    |> Experience.with_admin_pagination_booleans(count, view)
  end

  defp adorned_table_state({name, state}, value, view, query_tables) do
    table = Enum.find(query_tables, &(to_string(&1.name) == name))
    count = value |> rows_at(view, table) |> length()

    {name, adorned_query_state(view, state, count)}
  end

  defp rows_at(value, view, table) do
    if ResolvedView.multi_table?(view) do
      value["records"][to_string(table.name)] || []
    else
      value["records"] || []
    end
  end

  # Matrix tables carry their grid at the reserved /_matrix_<table> path
  # (see AshA2ui.Matrix); a no-op on surfaces without matrices.
  defp put_matrix_data(value, view) do
    view.tables
    |> Enum.filter(&AshA2ui.Matrix.matrix?/1)
    |> Enum.reduce(value, fn table, value ->
      Map.put(
        value,
        String.trim_leading(AshA2ui.Matrix.path(table), "/"),
        matrix_data(view, table, rows_at(value, view, table), state_at(value, view, table))
      )
    end)
    |> without_places(view)
  end

  defp state_at(_value, _view, %{query: nil}), do: nil

  defp state_at(value, view, table) do
    if ResolvedView.multi_table?(view),
      do: value["query"][to_string(table.name)],
      else: value["query"]
  end

  # The records as they are sent: what only the grid of a matrix needs is in it.
  defp without_places(value, view) do
    multi? = ResolvedView.multi_table?(view)

    Enum.reduce(view.tables, value, fn table, value ->
      at = if multi?, do: ["records", to_string(table.name)], else: ["records"]

      if AshA2ui.Matrix.matrix?(table),
        do: update_in(value, at, &AshA2ui.Matrix.records(table, &1 || [])),
        else: value
    end)
  end

  @doc false
  # The grid of a matrix table over its serialized rows, with the field
  # labels this surface shows (shared with AshA2ui.ActionHandler's refresh).
  @spec matrix_data(ResolvedView.t(), ResolvedView.table(), [map]) :: map
  def matrix_data(view, table, rows, query_state \\ nil) do
    config = table.matrix

    labels =
      Map.new([config.row_field], fn field ->
        {field,
         (view.fields[field] && view.fields[field].label) ||
           Label.resolve(view.l10n, nil, field)}
      end)

    AshA2ui.Matrix.data(table, rows, labels, view.l10n, query_state)
  end

  # Board lanes, and groups over a table's own rows, carry their total at
  # the reserved /_lane_total_<lane> path (see AshA2ui.Board); a no-op on
  # surfaces without either.
  # A swimlaned board adds its swimlane-row and stage-column totals (sums of
  # their cells') and each swimlane's tone at /_swimlane_tone_<swimlane>.
  defp put_lane_totals(value, view, opts) do
    lanes = Enum.filter(view.tables, &AshA2ui.Board.counted?/1)

    totals =
      Map.new(lanes, fn table ->
        rows = rows_at(value, view, table)
        state = table.query && get_in(value, ["query", to_string(table.name)])

        text =
          if unread?(table, opts),
            do: AshA2ui.Board.unknown_total(view.l10n),
            else: AshA2ui.Board.total_text(length(rows), state)

        {table.name, text}
      end)

    lane_totals = Map.new(lanes, &{"_lane_total_#{&1.name}", Map.fetch!(totals, &1.name)})

    swimlane_data =
      for {path, text} <- AshA2ui.Board.aggregate_totals(lanes, totals),
          into: %{},
          do: {String.trim_leading(path, "/"), text}

    tones =
      for table <- lanes,
          AshA2ui.Board.cell?(table),
          swimlane = table.section.swimlane,
          into: %{},
          do:
            {String.trim_leading(AshA2ui.Board.swimlane_tone_path(swimlane.name), "/"),
             swimlane.tone}

    value |> Map.merge(lane_totals) |> Map.merge(swimlane_data) |> Map.merge(tones)
  end

  # --- record serialization ---

  @doc false
  # One table row, as both the initial render and every handler refresh
  # (`AshA2ui.ActionHandler`) emit it — a single implementation, so a
  # refreshed row can never read differently from the row it replaces
  # (enum labels, links, badges, visibility and bulk keys alike).
  # `links` is the table's `AshA2ui.Links.context/4` (nil without linked
  # fields).
  @spec serialize_row(ResolvedView.t(), ResolvedView.table() | nil, struct, term) :: map
  def serialize_row(view, table, record, links), do: serialize_record(view, table, record, links)

  defp serialize_record(view, table, record, links) do
    field_names =
      case table do
        %{component: %{fields: fields}} when is_list(fields) ->
          fields

        %{resource: resource} ->
          resource |> ResourceInfo.public_attributes() |> Enum.map(& &1.name)

        nil ->
          view.fields |> Map.values() |> Enum.reject(& &1.hidden) |> Enum.map(& &1.name)
      end

    row =
      ResolvedView.display_values(
        view,
        record,
        [:id | field_names] ++ AshA2ui.Matrix.fields(table)
      )

    row
    |> Map.merge((table && AshA2ui.Conditions.row_visibility(view, table, record)) || %{})
    |> Map.merge(AshA2ui.Refusal.row_data(table, record, view.l10n))
    |> Map.merge(
      AshA2ui.RowLayout.badge_data(table && table.component.row_layout, record, view.l10n)
    )
    |> Map.merge(
      AshA2ui.Column.row_data((table && table.component.columns) || [], record, view.l10n)
    )
    |> Map.merge(AshA2ui.Links.row_data(links, record, row))
    |> Map.merge(AshA2ui.Bulk.row_data(table))
    |> Map.merge(step_bar_row_data(view, table, record))
    |> Map.merge(AshA2ui.Calendar.row_data(table, record))
    |> Map.merge(AshA2ui.Timeline.row_data(table, record))
    |> Map.merge(primary_action_data(view, table, record))
    |> Map.merge(row_link_data(table, record))
    |> Map.merge(review_row_data(view, field_names, record))
    |> Map.merge(ResolvedView.detail_field_action_data(view, record, field_names))
    |> Map.merge(
      AshA2ui.ActionConfirmation.data(
        view,
        record,
        AshA2ui.ActionConfirmation.record_actions(
          view.fields,
          table.row_actions,
          field_names
        )
      )
    )
    |> Map.merge(ResolvedView.pairs_data(view, record, field_names))
    |> Map.merge(ResolvedView.receipt_data(view, record, field_names, beside(table)))
    |> ResolvedView.put_marks(view, record, field_names, beside(table))
    |> AshA2ui.Matrix.put_place(view, table, record)
  end

  defp beside(%{component: component}), do: AshA2ui.Matrix.beside(component)

  # Catalog 3.39: the row's own address for the table's `row_link`.
  defp row_link_data(%{component: component}, record),
    do: AshA2ui.RowLink.row_data(Map.get(component, :row_link), record)

  # Catalog 3.3: the review of each review field a row draws, at the
  # `_review_<field>` its column binds (`nil` for a row with none).
  defp review_row_data(view, field_names, record) do
    fields =
      for name <- field_names,
          %{review: review} = field <- [view.fields[name]],
          review,
          do: field

    AshA2ui.Review.data(record, fields, view.l10n)
  end

  # A library-owned string for the reader, translated with the surface's
  # translator (see AshA2ui.L10n). Every chrome literal passes through here
  # exactly once, where it is emitted.
  defp t(%{l10n: l10n}, msgid, bindings \\ []), do: L10n.t(l10n, msgid, bindings)

  # A declared display string, translated in the metadata domain; `nil`
  # stays `nil`.
  defp translate_declared(_l10n, nil), do: nil
  defp translate_declared(l10n, text), do: Label.translate(l10n, text)

  defp counted_declared(_l10n, nil), do: nil
  defp counted_declared(l10n, text), do: L10n.counted(l10n, text)

  defp prompt_title(view, action, setting),
    do:
      translate_declared(view.l10n, setting.prompt_title) ||
        ResolvedView.action_label(view, action)
end
