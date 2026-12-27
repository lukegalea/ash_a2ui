defmodule AshA2ui.EditableDocument do
  @moduledoc """
  Editable documents: a template's text with its values edited where they
  sit, submitted through one Ash action (the `editable_document` DSL
  entity, admin catalog 3.22).

      a2ui do
        for_resource MyApp.Agreements.Agreement

        editable_document :agreement do
          label "Service agreement"
          hint "Click any highlighted or underlined value to edit it."
          source {MyApp.AgreementDocument, :document, []}
          action :generate
          fields [:starts_on, :ends_on, :notice_days, :renewal, :client, :sites]
          submit_label "Generate"

          rows :lines do
            columns [:site, :service, :price]
            total :price
            total_label "Total value"
          end
        end
      end

  ## The source

  ash_a2ui knows nothing about the template. The host's `source` (an
  `AshA2ui.EditableDocument.Source` module, or `{module, function, args}`
  called as `apply(module, function, [context | args])`) returns the
  document for each render and again for each submit, as the actor:

      {:ok,
       %{
         blocks: [
           %{kind: :title, text: "Service agreement"},
           %{kind: :paragraph, text: "This agreement starts on {starts_on} with {client}."},
           %{kind: :heading, text: "Schedule A"},
           %{kind: :rows, field: :lines},
           %{kind: :page_break}
         ],
         values: %{starts_on: ~D[2026-11-15], client: "Acme", lines: [%{site: "North", price: 4800}]},
         filled: %{starts_on: "From the quote request", client: "From the quote request", lines: "From the quote"},
         inputs: %{quote_request: "…"},
         currency: "CAD",
         addable: false
       }}

    * `blocks` — the document, in order. `kind` is `:title`, `:heading`
      or `:paragraph` (with `text`, a string whose `{field}` placeholders
      name the declared `fields`, or `runs`, a list of strings and
      `%{field: name}`), `:rows` (with `field`, a declared `rows` entity)
      or `:page_break`. A placeholder naming no declared field stays text.
    * `values` — the values the document starts with, keyed by field (a
      rows field holds a list of maps keyed by column).
    * `filled` — the values the system was to fill in, for the person to
      review: a list of fields, or a map of field to the words saying
      where the value came from (shown beside it). A field listed here
      that holds no value is one the system could not find: it starts
      `missing`.
    * `inputs` — the action's other inputs, which the document does not
      show and the client never sees or sends (the record the document
      was started from, say). Read again on submit, as the actor.
    * `currency` — optional: the currency an amount typed without one
      takes.
    * `addable` — optional: whether rows can be added (default `true`
      where a `rows` entity declares `add_label`).

  The context the source receives carries `:name`, `:surface_id`,
  `:actor`, `:tenant`, `:contexts` (the surface's selections, as the
  diagram source gets them) and `:phase` (`:render` or `:submit`).
  `{:error, reason}` draws the document's unavailable message and refuses
  a submit.

  ## Values and their states

  Every value is plain text in the document. Each one is, on the client:

    * `filled` — filled in by the system (`filled`), waiting for a person
      to review it. Confirming it marks it `reviewed`, and focus moves to
      the next value waiting;
    * `missing` — one the system was to fill in and could not find: it
      waits too, its label shown in its place, until a person types it or
      confirms leaving it blank;
    * `reviewed` — confirmed by a person;
    * `typed` — typed by a person (a changed value: typing reviews it);
    * `empty` — no value: the field's label shows in its place.

  The texts and states are drafts in the surface's data model
  (`/ui/document/<name>`), kept across a refresh of the whole data model,
  and nothing is stored until the submit. When a value is kept, the
  client sends `document_check` with every text: the server parses each
  by its kind (`AshA2ui.EditableDocument.Value`), writes each value's
  message to `/ui/document_check/<name>` and works out the rows' totals.
  `document_submit` parses every text again (the client's word is never
  taken for a value), adds the source's `inputs`, and runs the action as
  the actor; the action's own errors land on their values.

  ## Record choices

  A `record_choice` entity (inside the document for a field, inside a
  `rows` entity for a column) makes a value one record the person picks
  (admin catalog 3.24, see `AshA2ui.EditableDocument.RecordChoice`):

      record_choice :site_id do
        resource MyApp.Site
        option_search [:name, :city]
      end

  Its options are read as the actor, so a record the actor cannot read is
  never offered; its draft keeps the picked option's `value` beside its
  label; and every check and the submit read each chosen value again as
  the actor, refusing one the actor cannot read.

  ## Values still waiting for review

  The states are the person's progress, but a host may rule on it (no
  record while a value waits, say). `pending_argument :pending` names an
  argument of the action that receives, on every submit, the values the
  submitted drafts still hold as `filled` or `missing` (see `pending/3`):

      ["starts_on", "lines.1.price"]

  The action is the authority: refuse a non-empty list there, each key at
  its own value (`field: :starts_on`; `field: :price, path: [:lines, 1]`),
  and the messages land on those values. `submit_while_pending false`
  disables the submit while any value waits; it requires
  `pending_argument`, since a disabled button is not a rule.

  A `confirm_pending` entity (admin catalog 3.30, see
  `AshA2ui.EditableDocument.ConfirmPending`) asks the person before a
  submit while any value waits, in the host's words, and the submit sent
  from it sets the entity's boolean `argument` of the action to `true`; a
  plain submit leaves it unset:

      confirm_pending do
        argument :accept_unreviewed
        title "Submit with %{count} values not reviewed?"
      end

  ## A table counted as one value

  The pending status and `confirm_pending`'s `%{count}` count one per value
  waiting, each rows cell included. `pending_as_one` (admin catalog 3.107)
  names `rows` entities that count as one value instead: one while any of
  their cells waits, none when none does. For a document whose reader
  reviews a table as one value (every line of a price, say):

      pending_as_one [:lines]

  Only the count changes. Each cell still waits, is drawn and is confirmed
  on its own; `pending_argument` still names each cell (`"lines.1.price"`),
  so the action's errors land where they belong; `submit_while_pending
  false` still waits for every cell; and `first_pending_label` still goes
  to the first cell waiting.

  ## While the submit runs, and when it fails

  `submit_working` (admin catalog 3.30) shows a blocking dialog while the
  submit runs; its body may name the document (`%{title}`, its title block
  as it stands); the document's `label` may too (admin catalog 3.33).
  `submit_failed` shows a dialog when the submit fails for a reason that
  is not a value's error, with a retry and a way back, every value kept. `validation_message` replaces the generic feedback when every
  error lands on a value, or (`false`) leaves it out.

  ## Leaving with unsaved edits

  A `leave_guard` entity (admin catalog 3.31, see
  `AshA2ui.EditableDocument.LeaveGuard`) asks, in the host's words, before
  a click on a link takes the person off the page while the drafts differ
  from what the source loaded; the browser's own prompt asks when the page
  itself unloads. A successful submit stands it down:

      leave_guard do
        title "Leave without saving?"
        keep_label "Keep editing"
        discard_label "Discard and leave"
      end

  ## Aids to the review

  Admin catalog 3.31: `secondary_action` puts a link before the submit (the
  previous step of a flow, say); `first_pending_label` adds a link beside
  the pending status that scrolls to the first value waiting and focuses
  it; `filled_help` and `missing_help` are the help on a value while it
  waits, by its state:

      secondary_action "‹ Previous: Choose a template", href: "/agreements/new", live: :navigate
      first_pending_label "Go to the first value to review"
      filled_help "Check it, edit it if needed, or mark it reviewed."
      missing_help "Type it, or mark it reviewed to leave it blank."

  Admin catalog 3.36: the secondary action's words can follow a host page
  value, for a flow whose step before depends on where it started:
  `label_page` names the value, `labels` the words for each of its values
  (each translated), and any other value keeps the label:

      secondary_action "‹ Previous",
        page: :previous_href,
        label_page: :start,
        labels: [template: "‹ Previous: Choose a template", order: "‹ Previous: Choose an order"]

  ## A step of a flow

  Admin catalog 3.40 (ADR 0016): `next_step` makes the document a step.
  The bar's primary button goes to the next page instead of submitting,
  keeping the drafts and the check in the tab's session storage; a later
  page's `carried_document` (see `AshA2ui.EditableDocument.Carried`) draws
  the document's bar and runs its action with them:

      # the review page
      next_step "Next: Attachments", href: "/agreements/new/attachments", live: :navigate

      # the later page
      carried_document :agreement do
        from MyApp.AgreementReviewUi
        secondary_action "‹ Previous: Check details", href: "/agreements/new/review"
      end

  The later page's submit is this document's: every value parsed again,
  the source called again for its `inputs` (with that page's selections),
  the values waiting and the confirmation as declared, on `from`'s
  resource.

  ## Data model

    * `/document/<name>` (the server's): `blocks`, `fields` (each field's
      `label`, `kind`, `source` and `options`, and a record choice's
      `choice` and `searchable`), `rows` (each rows field's `label`,
      `columns`, `total`, `totalLabel`, `totalNote`, `addable`, `source`),
      `error` (the unavailable message, or `""`) and, with record choices,
      `choices` (`%{key => [%{"label", "value"}]}`, the key a field or
      `<rows>.<column>`). With a `leave_guard` (3.31), `loaded`: the drafts
      as the source loaded them, which the element compares its drafts
      with.
    * `/ui/document/<name>` (the client's drafts): `values` (`%{field =>
      %{"text", "state"}}`, a record choice's with its `"value"`) and
      `rows` (`%{rows => [%{"key", "cells" => %{column => %{"text",
      "state"}}}]}`).
    * `/ui/document_check/<name>` (the server's answer): `errors`
      (`%{field => message}`), `rowErrors` (`%{rows => [%{column =>
      message}]}`, by row position) and `totals` (`%{rows => text}`).
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.EditableDocument.RecordChoice
  alias AshA2ui.EditableDocument.Rows
  alias AshA2ui.EditableDocument.Value
  alias AshA2ui.L10n
  alias AshA2ui.Label
  alias AshA2ui.ResolvedView
  alias Spark.Dsl.Extension

  defstruct [
    :name,
    :label,
    :hint,
    :source,
    :action,
    :submit_label,
    :success_message,
    :pending_status,
    :pending_status_one,
    :pending_argument,
    :confirm_pending,
    :submit_working,
    :submit_failed,
    :validation_message,
    :leave_guard,
    :secondary_action,
    :next_step,
    :carried,
    :first_pending_label,
    :filled_help,
    :missing_help,
    submit_while_pending: true,
    pending_as_one: [],
    fields: [],
    kinds: [],
    rows: [],
    record_choices: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          hint: String.t() | nil,
          source: module | {module, atom, list},
          action: atom,
          fields: [atom],
          kinds: keyword,
          rows: [Rows.t()],
          record_choices: [RecordChoice.t()],
          submit_label: String.t() | nil,
          success_message: String.t() | nil,
          pending_status: String.t() | nil,
          pending_status_one: String.t() | nil,
          pending_argument: atom | nil,
          confirm_pending: AshA2ui.EditableDocument.ConfirmPending.t() | nil,
          submit_working: AshA2ui.EditableDocument.SubmitWorking.t() | nil,
          submit_failed: AshA2ui.EditableDocument.SubmitFailed.t() | nil,
          validation_message: String.t() | false | nil,
          leave_guard: AshA2ui.EditableDocument.LeaveGuard.t() | nil,
          secondary_action: AshA2ui.EditableDocument.SecondaryAction.t() | nil,
          next_step: AshA2ui.EditableDocument.NextStep.t() | nil,
          carried:
            %{from: module, resource: module, surface_id: String.t(), fields: [atom]} | nil,
          first_pending_label: String.t() | nil,
          filled_help: String.t() | nil,
          missing_help: String.t() | nil,
          submit_while_pending: boolean,
          pending_as_one: [atom]
        }

  @block_kinds ~w(title heading paragraph rows page_break)a
  @states ~w(filled missing reviewed typed empty)
  @pending_states ~w(filled missing)

  @doc "The block kinds a source may return."
  @spec block_kinds() :: [atom]
  def block_kinds, do: @block_kinds

  @doc "The states a value can be in."
  @spec states() :: [String.t()]
  def states, do: @states

  @doc "The `editable_document` entities of a surface, in order."
  @spec documents(module | Spark.Dsl.t()) :: [t()]
  def documents(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, __MODULE__))
  end

  @doc """
  A surface's `carried_document` entities (admin catalog 3.40), each
  resolved to the `editable_document` of its `from`: that document with
  this entity's `secondary_action`, no `next_step`, and `carried` holding
  `from`, its resource and its surface id (the drafts' key). Raises when
  `from` declares no editable document of that name.
  """
  @spec carried(module | Spark.Dsl.t()) :: [t()]
  def carried(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.EditableDocument.Carried))
    |> Enum.map(&resolve_carried/1)
  end

  defp resolve_carried(%{name: name, from: from} = carried) do
    case Enum.find(documents(from), &(&1.name == name)) do
      nil ->
        raise ArgumentError,
              "carried_document #{inspect(name)}: #{inspect(from)} declares no " <>
                "editable_document #{inspect(name)}"

      document ->
        %{
          document
          | secondary_action: carried.secondary_action,
            next_step: nil,
            carried: %{
              from: from,
              resource: AshA2ui.Info.resource!(from),
              surface_id: ResolvedView.surface_id(from),
              fields: carried.fields || []
            }
        }
    end
  end

  @doc """
  The key the browser keeps a document's carried drafts under (admin
  catalog 3.40): the surface id of the module declaring it, and its name.
  """
  @spec carry_key(t(), ResolvedView.t()) :: String.t()
  def carry_key(%__MODULE__{carried: %{surface_id: surface_id}, name: name}, _view),
    do: "#{surface_id}:#{name}"

  def carry_key(%__MODULE__{name: name}, view), do: "#{view.surface_id}:#{name}"

  @doc """
  The view a document's values are read and its action run against: the
  surface's own, or, for a carried document (3.40), the same view over the
  resource of the module declaring it.
  """
  @spec action_view(t(), ResolvedView.t()) :: ResolvedView.t()
  def action_view(%__MODULE__{carried: %{resource: resource}}, view),
    do: %{view | resource: resource}

  def action_view(_document, view), do: view

  @doc "The server's state of a document: `/document/<name>`."
  @spec data_path(t() | atom) :: String.t()
  def data_path(%__MODULE__{name: name}), do: data_path(name)
  def data_path(name), do: "/document/#{name}"

  @doc "The client's drafts of a document: `/ui/document/<name>`."
  @spec draft_path(t() | atom) :: String.t()
  def draft_path(%__MODULE__{name: name}), do: draft_path(name)
  def draft_path(name), do: "/ui/document/#{name}"

  @doc "The server's answer to a check: `/ui/document_check/<name>`."
  @spec check_path(t() | atom) :: String.t()
  def check_path(%__MODULE__{name: name}), do: check_path(name)
  def check_path(name), do: "/ui/document_check/#{name}"

  @doc """
  The document's label: the declared one, else its humanized name. A
  declared label is translated as a pattern, `%{title}` kept for the
  element to fill in with the document's title (admin catalog 3.33).
  """
  @spec label(t(), L10n.t()) :: String.t()
  def label(%__MODULE__{label: label}, l10n) when is_binary(label),
    do: L10n.kept(l10n, label, [:title])

  def label(%__MODULE__{name: name}, l10n), do: Label.resolve(l10n, nil, name)

  @doc "Whether any value of the document (a field or a column) is a record choice."
  @spec record_choices?(t()) :: boolean
  def record_choices?(%__MODULE__{record_choices: choices, rows: rows}),
    do: choices != [] or Enum.any?(rows, &(&1.record_choices != []))

  @doc "The rows entity named `name`, or `nil`."
  @spec rows_entity(t(), atom | String.t()) :: Rows.t() | nil
  def rows_entity(%__MODULE__{rows: rows}, name),
    do: Enum.find(rows, &(to_string(&1.name) == to_string(name)))

  # --- specs: what each value is parsed against ----------------------------------

  @doc """
  The input of the document's action named `name`: `{type, constraints}`,
  or `nil` when the action takes no such input. A create action's accepted
  attributes and arguments; a generic action's arguments.
  """
  @spec input(module, atom, atom) :: {term, keyword} | nil
  def input(resource, action_name, name) do
    case ResourceInfo.action(resource, action_name) do
      nil ->
        nil

      action ->
        argument = Enum.find(action.arguments, &(&1.name == name))

        cond do
          argument ->
            {argument.type, argument.constraints}

          action.type == :create and name in (action.accept || []) ->
            attribute = ResourceInfo.attribute(resource, name)
            attribute && {attribute.type, attribute.constraints}

          true ->
            nil
        end
    end
  end

  @doc "The value spec of one of the document's fields."
  @spec field_spec(t(), module, atom) :: Value.spec()
  def field_spec(document, resource, field) do
    {type, constraints} = input(resource, document.action, field) || {:string, []}

    type
    |> Value.spec(constraints, Keyword.get(document.kinds, field))
    |> with_choice(choice_entity(document.record_choices, field), Atom.to_string(field))
  end

  @doc """
  The value spec of a column of a rows entity: the column's key in the
  rows input's item type (a map's `fields` constraint, or an embedded
  resource's attribute), else text.
  """
  @spec column_spec(t(), Rows.t(), module, atom) :: Value.spec()
  def column_spec(document, rows, resource, column) do
    {type, constraints} = column_input(input(resource, document.action, rows.name), column)

    type
    |> Value.spec(constraints, Keyword.get(rows.kinds, column))
    |> with_choice(choice_entity(rows.record_choices, column), "#{rows.name}.#{column}")
  end

  # A value with a `record_choice` is of kind `:record`: its spec carries the
  # choice's key (the `/document/<name>/choices/<key>` segment: the field, or
  # `<rows>.<column>`) and its option source.
  defp with_choice(spec, nil, _key), do: spec

  defp with_choice(spec, choice, key),
    do:
      Map.merge(spec, %{kind: :record, choice: %{key: key, source: RecordChoice.source(choice)}})

  defp choice_entity(choices, name), do: Enum.find(choices, &(&1.name == name))

  @doc """
  The record choice a `/document/<name>/choices/<key>` key names: `{key,
  source}` (the `AshA2ui.OptionReads` source), or `nil`.
  """
  @spec choice(t(), module, String.t()) :: {String.t(), map} | nil
  def choice(document, resource, key) when is_binary(key) do
    document
    |> record_specs(resource)
    |> Enum.find_value(fn %{choice: choice} -> choice.key == key && {key, choice.source} end)
  end

  def choice(_document, _resource, _key), do: nil

  # The specs of every value of kind `:record`: the fields', then each rows
  # table's columns'.
  defp record_specs(document, resource) do
    fields =
      for %{name: field} <- document.record_choices,
          field in document.fields,
          do: field_spec(document, resource, field)

    columns =
      for rows <- document.rows,
          %{name: column} <- rows.record_choices,
          column in rows.columns,
          do: column_spec(document, rows, resource, column)

    fields ++ columns
  end

  @doc """
  The Ash options a document's reads run with (its record choices'
  options, and every re-read of a chosen value): the actor, tenant and
  `authorize?` of `opts`, and its instant.
  """
  @spec read_opts(keyword) :: keyword
  def read_opts(opts) do
    [
      actor: opts[:actor],
      tenant: opts[:tenant],
      authorize?: Keyword.get(opts, :authorize?, true)
    ] ++ AshA2ui.AsOf.read_opt(opts) ++ AshA2ui.World.read_opt(opts)
  end

  defp column_input({{:array, item}, constraints}, column) do
    item_constraints = Keyword.get(constraints, :items, [])
    item = Ash.Type.get_type(item)

    cond do
      is_list(item_constraints[:fields]) ->
        case Keyword.get(item_constraints[:fields], column) do
          nil -> {:string, []}
          spec -> {Keyword.fetch!(spec, :type), Keyword.get(spec, :constraints, [])}
        end

      is_atom(item) and ResourceInfo.resource?(item) ->
        case ResourceInfo.attribute(item, column) do
          nil -> {:string, []}
          attribute -> {attribute.type, attribute.constraints}
        end

      true ->
        {:string, []}
    end
  end

  defp column_input(_input, _column), do: {:string, []}

  # --- loading: calling the source ------------------------------------------------

  @doc """
  Calls the source of `document` for `phase` (`:render` or `:submit`) as
  the actor in `opts` (`:actor`, `:tenant`), with the surface's
  selections `selected`. Returns `{:ok, normalized}` or `:error`.
  Raises `ArgumentError` on a malformed result: a bug in the source.
  """
  @spec call_source(t(), ResolvedView.t(), map, keyword, :render | :submit) ::
          {:ok, map} | :error
  def call_source(document, view, selected, opts, phase) do
    context = %{
      name: document.name,
      surface_id: view.surface_id,
      actor: opts[:actor],
      tenant: opts[:tenant],
      phase: phase,
      contexts: Map.new(view.context_order, &{&1, get_in(selected, [&1, :value])})
    }

    answer =
      with {:ok, world} <- AshA2ui.World.source_opt(opts, document.source),
           do: call(document.source, Enum.into(world, context))

    case answer do
      {:ok, %{blocks: blocks} = result} when is_list(blocks) ->
        {:ok, normalize(document, result)}

      {:ok, other} ->
        raise ArgumentError,
              "editable_document #{inspect(document.name)}: the source must return " <>
                "{:ok, %{blocks: list, ...}}, got: {:ok, #{inspect(other)}}"

      {:error, _reason} ->
        :error

      other ->
        raise ArgumentError,
              "editable_document #{inspect(document.name)}: the source must return " <>
                "{:ok, map} or {:error, reason}, got: #{inspect(other)}"
    end
  end

  defp call({module, function, args}, context), do: apply(module, function, [context | args])
  defp call(module, context) when is_atom(module), do: module.document(context)

  defp normalize(document, result) do
    values = result |> Map.get(:values, %{}) |> atom_keyed()

    %{
      blocks: Enum.map(result.blocks, &block(document, &1)),
      values: values,
      filled: filled(Map.get(result, :filled, [])),
      inputs: result |> Map.get(:inputs, %{}) |> atom_keyed(),
      currency: result |> Map.get(:currency) |> then(&(&1 && to_string(&1))),
      addable: Map.get(result, :addable, true)
    }
  end

  defp atom_keyed(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {to_atom_key(key), value} end)

  defp atom_keyed(_other), do: %{}

  defp to_atom_key(key) when is_atom(key), do: key
  defp to_atom_key(key) when is_binary(key), do: String.to_existing_atom(key)

  defp filled(list) when is_list(list), do: Map.new(list, &{to_atom_key(&1), nil})

  defp filled(map) when is_map(map),
    do: Map.new(map, fn {field, source} -> {to_atom_key(field), source} end)

  defp block(document, %{kind: kind} = block) when kind in @block_kinds,
    do: block_of(document, kind, block)

  defp block(document, block) do
    raise ArgumentError,
          "editable_document #{inspect(document.name)}: a block needs a kind among " <>
            "#{inspect(@block_kinds)}, got: #{inspect(block)}"
  end

  defp block_of(_document, :page_break, _block), do: %{kind: :page_break}

  defp block_of(document, :rows, %{field: field}) do
    case rows_entity(document, field) do
      nil ->
        raise ArgumentError,
              "editable_document #{inspect(document.name)}: a rows block names " <>
                "#{inspect(field)}, which is no rows entity of the document"

      rows ->
        %{kind: :rows, field: rows.name}
    end
  end

  defp block_of(document, kind, block) do
    runs =
      case block do
        %{runs: runs} when is_list(runs) -> Enum.flat_map(runs, &run(document, &1))
        %{text: text} when is_binary(text) -> placeholders(document, text)
        _other -> []
      end

    %{kind: kind, runs: merge_text(runs)}
  end

  # Adjacent text runs read as one.
  defp merge_text(runs) do
    runs
    |> Enum.reduce([], fn
      text, [previous | rest] when is_binary(text) and is_binary(previous) ->
        [previous <> text | rest]

      run, acc ->
        [run | acc]
    end)
    |> Enum.reverse()
  end

  defp run(document, text) when is_binary(text), do: placeholders(document, text)
  defp run(document, %{field: field}), do: [field_run(document, field)]
  defp run(document, {:field, field}), do: [field_run(document, field)]

  defp run(document, other) do
    raise ArgumentError,
          "editable_document #{inspect(document.name)}: a run is a string or " <>
            "%{field: name}, got: #{inspect(other)}"
  end

  defp field_run(document, field) do
    case Enum.find(document.fields, &(to_string(&1) == to_string(field))) do
      nil ->
        raise ArgumentError,
              "editable_document #{inspect(document.name)}: #{inspect(field)} is not one " <>
                "of the document's fields"

      field ->
        {:field, field}
    end
  end

  # "{starts_on}" names a declared field; any other {word} stays text.
  defp placeholders(document, text) do
    ~r/\{([a-z][a-z0-9_]*)\}/
    |> Regex.split(text, include_captures: true)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&placeholder(document, &1))
  end

  defp placeholder(document, part) do
    with [_all, name] <- Regex.run(~r/^\{([a-z][a-z0-9_]*)\}$/, part),
         field when not is_nil(field) <- Enum.find(document.fields, &(Atom.to_string(&1) == name)) do
      {:field, field}
    else
      _text -> part
    end
  end

  # --- the data model ------------------------------------------------------------

  @doc """
  The data model of each document of `view` for one render: a map of the
  three paths' values, keyed by document name. `loaded` is the
  `call_source/5` result per document (`:error` or `{:ok, normalized}`),
  or `:carried` for a carried document (3.40), which loads nothing.
  `opts` (`:actor`, `:tenant`, `:authorize?`) are what a record choice's
  options and its starting values are read with.
  """
  @spec state(t(), ResolvedView.t(), {:ok, map} | :error | :carried, keyword) :: %{
          document: map,
          draft: map,
          check: map
        }
  def state(document, view, loaded, opts \\ [])

  # 3.40: a carried document's surface loads nothing: the element fills the
  # document and the drafts from what the step carried.
  def state(_document, _view, :carried, _opts) do
    %{
      document: %{"blocks" => [], "fields" => %{}, "rows" => %{}, "error" => ""},
      draft: %{"values" => %{}, "rows" => %{}},
      check: empty_check()
    }
  end

  def state(_document, view, :error, _opts) do
    %{
      document: %{
        "blocks" => [],
        "fields" => %{},
        "rows" => %{},
        "error" => L10n.t(view.l10n, msg("This document is unavailable."))
      },
      draft: %{"values" => %{}, "rows" => %{}},
      check: empty_check()
    }
  end

  def state(document, view, {:ok, loaded}, opts) do
    resource = view.resource
    l10n = view.l10n
    ash_opts = read_opts(opts)
    found = starting_records(document, view, loaded, ash_opts)

    fields =
      Map.new(document.fields, fn field ->
        spec = field_spec(document, resource, field)

        {Atom.to_string(field),
         %{
           "label" => value_label(view, field),
           "kind" => Atom.to_string(spec.kind),
           "source" => source_text(loaded.filled, field, l10n),
           "options" => options_text(spec)
         }
         |> Map.merge(choice_meta(spec))
         |> Map.merge(declared_texts(view.arguments[field]))}
      end)

    rows =
      Map.new(document.rows, fn rows ->
        {Atom.to_string(rows.name), rows_meta(document, rows, view, loaded)}
      end)

    draft = %{
      "values" =>
        Map.new(document.fields, fn field ->
          spec = field_spec(document, resource, field)
          value = Map.get(loaded.values, field)
          filled? = Map.has_key?(loaded.filled, field)
          {Atom.to_string(field), cell(spec, value, filled?, l10n, found)}
        end),
      "rows" =>
        Map.new(document.rows, fn rows ->
          {Atom.to_string(rows.name), draft_rows(document, rows, view, loaded, found)}
        end)
    }

    %{
      document:
        %{
          "blocks" => Enum.map(loaded.blocks, &block_json/1),
          "fields" => fields,
          "rows" => rows,
          "error" => ""
        }
        |> put_choices(document, resource, ash_opts)
        |> put_loaded(document, draft),
      draft: draft,
      check: check(document, view, draft, loaded.currency, ash_opts).state
    }
  end

  # 3.31: a document with a leave guard carries the drafts as loaded, for
  # the element to tell whether the person changed anything. 3.40: so does
  # a step (`next_step`): the element restores carried drafts only over
  # the same loaded ones.
  defp put_loaded(state, %{leave_guard: nil, next_step: nil}, _draft), do: state
  defp put_loaded(state, _document, draft), do: Map.put(state, "loaded", draft)

  # A record choice's value and column meta name its options' key and say
  # whether they are searched; other kinds carry neither.
  defp choice_meta(%{kind: :record, choice: choice}),
    do: %{"choice" => choice.key, "searchable" => choice.source.search_fields != []}

  defp choice_meta(_spec), do: %{}

  # `/document/<name>/choices`: each record choice's first page of options,
  # read as the actor (a record the actor cannot read is not offered). Left
  # out of a document without record choices.
  defp put_choices(json, document, resource, ash_opts) do
    case record_specs(document, resource) do
      [] ->
        json

      specs ->
        Map.put(
          json,
          "choices",
          Map.new(specs, fn %{choice: choice} ->
            {choice.key, first_options(choice.source, ash_opts)}
          end)
        )
    end
  end

  defp first_options(source, ash_opts) do
    case AshA2ui.OptionReads.search(source, "", ash_opts) do
      {:ok, options} -> options
      {:error, %Ash.Error.Forbidden{}} -> []
      {:error, error} -> raise Ash.Error.to_error_class(error)
    end
  end

  # The records behind the record choices' starting values, read as the
  # actor in one read per choice: `%{key => %{value => record}}`. A value
  # the actor cannot read is absent, so it starts as no value.
  defp starting_records(document, view, loaded, ash_opts) do
    document
    |> record_specs(view.resource)
    |> Map.new(fn %{choice: choice} = spec ->
      values =
        case String.split(choice.key, ".", parts: 2) do
          [rows, column] ->
            loaded.values
            |> Map.get(String.to_existing_atom(rows))
            |> List.wrap()
            |> Enum.map(&Map.get(atom_keyed(&1), String.to_existing_atom(column)))

          [field] ->
            [Map.get(loaded.values, String.to_existing_atom(field))]
        end

      {choice.key, records(spec, Enum.map(values, &record_value(spec, &1)), ash_opts)}
    end)
  end

  defp records(%{choice: choice}, values, ash_opts) do
    values = values |> Enum.reject(&(&1 in [nil, ""])) |> Enum.uniq()

    case AshA2ui.OptionReads.fetch_all(choice.source, values, ash_opts) do
      {:ok, found} -> found
      {:error, _error} -> %{}
    end
  end

  # A starting value may be the record itself or its option value.
  defp record_value(%{choice: %{source: source}}, %{__struct__: _} = record),
    do: AshA2ui.Info.option_entry(record, source)["value"]

  defp record_value(_spec, nil), do: nil
  defp record_value(_spec, value), do: to_string(value)

  @doc """
  The label of a document's value `field`: its `argument` entity's, else
  its `field` entity's, else the humanized name, translated.
  """
  @spec value_label(AshA2ui.ResolvedView.t(), atom) :: String.t()
  def value_label(view, field) do
    case {view.arguments, view.fields} do
      {%{^field => %{label: label}}, _fields} when is_binary(label) ->
        label

      {_arguments, %{^field => %{label: label}}} when is_binary(label) ->
        Label.translate(view.l10n, label)

      _undeclared ->
        Label.resolve(view.l10n, nil, field)
    end
  end

  @doc """
  The header of a rows table's `column`: the `column` of the `argument`
  entity of the rows' name, else the column's value label.
  """
  @spec column_label(AshA2ui.ResolvedView.t(), Rows.t(), atom) :: String.t()
  def column_label(view, rows, column) do
    case AshA2ui.Argument.column(view.arguments[rows.name], column) do
      %{label: label} when is_binary(label) -> label
      _undeclared -> value_label(view, column)
    end
  end

  # A declared (and already translated) help and placeholder: sent only
  # when declared, so a renderer keeps its own defaults otherwise.
  defp declared_texts(nil), do: %{}

  defp declared_texts(entity) do
    %{}
    |> put_text("help", entity.help)
    |> put_text("placeholder", entity.placeholder)
  end

  defp put_text(map, _key, nil), do: map
  defp put_text(map, key, text), do: Map.put(map, key, text)

  defp source_text(filled, field, l10n) do
    case Map.fetch(filled, field) do
      {:ok, source} when is_binary(source) and source != "" -> Label.translate(l10n, source)
      _none -> ""
    end
  end

  defp options_text(%{kind: :choice, options: options}) when is_list(options),
    do: Enum.map(options, &Label.humanize/1)

  defp options_text(_spec), do: []

  defp rows_meta(document, rows, view, loaded) do
    l10n = view.l10n

    %{
      "label" => Label.resolve(l10n, rows.label, rows.name),
      "columns" =>
        Enum.map(rows.columns, fn column ->
          spec = column_spec(document, rows, view.resource, column)

          %{
            "field" => Atom.to_string(column),
            "label" => column_label(view, rows, column),
            "kind" => Atom.to_string(spec.kind)
          }
          |> Map.merge(choice_meta(spec))
          |> Map.merge(declared_texts(AshA2ui.Argument.column(view.arguments[rows.name], column)))
        end),
      "total" => rows.total && Atom.to_string(rows.total),
      "totalLabel" => total_label(rows, l10n),
      "totalNote" => declared_text(rows.total_note, l10n),
      "addable" => rows.add_label != nil and loaded.addable != false,
      "addLabel" => declared_text(rows.add_label, l10n),
      "source" => source_text(loaded.filled, rows.name, l10n)
    }
  end

  defp total_label(%{total: nil}, _l10n), do: ""
  defp total_label(rows, l10n), do: Label.translate(l10n, rows.total_label || "Total")

  defp declared_text(nil, _l10n), do: ""
  defp declared_text(text, l10n), do: Label.translate(l10n, text)

  defp draft_rows(document, rows, view, loaded, found) do
    filled? = Map.has_key?(loaded.filled, rows.name)
    specs = Map.new(rows.columns, &{&1, column_spec(document, rows, view.resource, &1)})

    loaded.values
    |> Map.get(rows.name)
    |> List.wrap()
    |> Enum.with_index()
    |> Enum.map(fn {row, index} ->
      row = atom_keyed(row)

      %{
        "key" => "r#{index}",
        "cells" =>
          Map.new(rows.columns, fn column ->
            {Atom.to_string(column),
             cell(specs[column], Map.get(row, column), filled?, view.l10n, found)}
          end)
      }
    end)
  end

  # A record choice's value reads as its record's label and keeps the
  # record's value beside it; a value the actor cannot read reads as none.
  defp cell(%{kind: :record, choice: choice} = spec, value, filled?, _l10n, found) do
    case Map.get(found[choice.key] || %{}, record_value(spec, value)) do
      nil ->
        %{"text" => "", "state" => cell_state(filled?, "")}

      record ->
        entry = AshA2ui.Info.option_entry(record, choice.source)

        %{
          "text" => entry["label"],
          "state" => cell_state(filled?, entry["label"]),
          "value" => entry["value"]
        }
    end
  end

  defp cell(spec, value, filled?, l10n, _found) do
    text = Value.text(spec, value, l10n)
    %{"text" => text, "state" => cell_state(filled?, text)}
  end

  defp cell_state(filled?, text) do
    cond do
      text == "" and filled? -> "missing"
      text == "" -> "empty"
      filled? -> "filled"
      true -> "typed"
    end
  end

  defp block_json(%{kind: :page_break}), do: %{"kind" => "page_break"}

  defp block_json(%{kind: :rows, field: field}),
    do: %{"kind" => "rows", "field" => Atom.to_string(field)}

  defp block_json(%{kind: kind, runs: runs}) do
    %{
      "kind" => Atom.to_string(kind),
      "runs" =>
        Enum.map(runs, fn
          {:field, field} -> %{"field" => Atom.to_string(field)}
          text -> %{"text" => text}
        end)
    }
  end

  defp empty_check, do: %{"errors" => %{}, "rowErrors" => %{}, "totals" => %{}}

  # --- checking and submitting -------------------------------------------------------

  @doc """
  Parses every text of a client's `draft` (`/ui/document/<name>`): returns
  `%{state: check, params: params, valid?: boolean}`, where `check` is the
  `/ui/document_check/<name>` value (each value's message, the rows'
  totals) and `params` the parsed values keyed by input name (a rows
  field's rows dropping the ones with every cell empty). Only the
  document's declared fields and columns are read; anything else the
  client sends is dropped.

  A record choice's value is the draft's `value`, never its text: the
  record is read again as the actor in `ash_opts`, and a value the actor
  cannot read (or no record holds) is refused at the value.
  """
  @spec check(t(), ResolvedView.t(), map, String.t() | nil, keyword) :: %{
          state: map,
          params: map,
          valid?: boolean
        }
  def check(document, view, draft, currency, ash_opts \\ []) do
    draft = if is_map(draft), do: draft, else: %{}
    l10n = view.l10n
    found = chosen_records(document, view.resource, draft, ash_opts)
    read = %{l10n: l10n, currency: currency, found: found}

    {params, errors} =
      Enum.reduce(document.fields, {%{}, %{}}, fn field, {params, errors} ->
        spec = field_spec(document, view.resource, field)
        cell = draft |> get_map("values") |> get_map(Atom.to_string(field))

        case parse_cell(spec, cell, read) do
          {:ok, value} -> {Map.put(params, field, value), errors}
          {:error, message} -> {params, Map.put(errors, Atom.to_string(field), message)}
        end
      end)

    {params, row_errors, totals} =
      Enum.reduce(document.rows, {params, %{}, %{}}, fn rows, {params, row_errors, totals} ->
        {values, messages, total} = check_rows(document, rows, view, draft, read)
        key = Atom.to_string(rows.name)

        row_errors =
          if Enum.all?(messages, &(&1 == %{})),
            do: row_errors,
            else: Map.put(row_errors, key, messages)

        totals = if rows.total, do: Map.put(totals, key, total), else: totals
        {Map.put(params, rows.name, values), row_errors, totals}
      end)

    %{
      state: %{"errors" => errors, "rowErrors" => row_errors, "totals" => totals},
      params: params,
      valid?: errors == %{} and row_errors == %{}
    }
  end

  defp check_rows(document, rows, view, draft, read) do
    specs = Map.new(rows.columns, &{&1, column_spec(document, rows, view.resource, &1)})

    parsed =
      draft
      |> draft_list(rows.name)
      |> Enum.map(&check_row(&1, rows.columns, specs, read))

    values = for {values, _messages, false} <- parsed, do: values
    messages = Enum.map(parsed, fn {_values, messages, _blank?} -> messages end)

    total =
      case rows.total && Value.sum(Enum.map(values, &Map.get(&1, rows.total))) do
        {:ok, nil} -> ""
        {:ok, sum} -> Value.text(specs[rows.total], sum, view.l10n)
        _none -> ""
      end

    {values, messages, total}
  end

  # One row's values, messages, and whether every cell is blank.
  defp check_row(row, columns, specs, read) do
    cells = row |> ensure_map() |> get_map("cells")

    Enum.reduce(columns, {%{}, %{}, true}, fn column, {values, messages, blank?} ->
      cell = get_map(cells, Atom.to_string(column))
      blank? = blank? and blank_text?(cell["text"])

      case parse_cell(specs[column], cell, read) do
        {:ok, value} -> {Map.put(values, column, value), messages, blank?}
        {:error, message} -> {values, Map.put(messages, Atom.to_string(column), message), blank?}
      end
    end)
  end

  defp blank_text?(text), do: not is_binary(text) or String.trim(text) == ""

  defp draft_list(draft, rows) do
    case draft |> get_map("rows") |> Map.get(Atom.to_string(rows)) do
      list when is_list(list) -> list
      _other -> []
    end
  end

  # A value of any kind but a record choice is its text, parsed. A record
  # choice's is the chosen value, found among the records read as the
  # actor, then cast by the input's own type.
  defp parse_cell(%{kind: :record, choice: choice} = spec, cell, read) do
    value = cell["value"]

    cond do
      present?(value) ->
        if Map.has_key?(read.found[choice.key] || %{}, value),
          do: Value.parse(%{spec | kind: :text}, value, read.l10n),
          else: {:error, L10n.t(read.l10n, msg("is not one you can choose"))}

      blank_text?(cell["text"]) ->
        {:ok, nil}

      true ->
        {:error, L10n.t(read.l10n, msg("must be picked from the list"))}
    end
  end

  defp parse_cell(spec, cell, read),
    do: Value.parse(spec, cell["text"], read.l10n, read.currency)

  defp present?(value), do: is_binary(value) and value != ""

  # The records behind every chosen value of the draft, one read per record
  # choice as the actor: `%{key => %{value => record}}`.
  defp chosen_records(document, resource, draft, ash_opts) do
    document
    |> record_specs(resource)
    |> Map.new(fn %{choice: choice} = spec ->
      cells =
        case String.split(choice.key, ".", parts: 2) do
          [rows, column] ->
            draft
            |> draft_list(String.to_existing_atom(rows))
            |> Enum.map(&(&1 |> ensure_map() |> get_map("cells") |> get_map(column)))

          [field] ->
            [draft |> get_map("values") |> get_map(field)]
        end

      values = for %{"value" => value} <- cells, present?(value), do: value
      {choice.key, records(spec, values, ash_opts)}
    end)
  end

  defp get_map(map, key) when is_map(map), do: map |> Map.get(key) |> ensure_map()
  defp get_map(_map, _key), do: %{}

  defp ensure_map(map) when is_map(map), do: map
  defp ensure_map(_other), do: %{}

  @doc """
  The drafts of the rows field `rows` with the cells of the rows the
  client sent kept (`/ui/document/<name>`'s rows map), used to tell a rows
  field's position errors back to their rows. Exposed for the action
  handler.
  """
  @spec row_positions(map, atom) :: [integer]
  def row_positions(draft, rows) do
    draft
    |> draft_list(rows)
    |> Enum.with_index()
    |> Enum.reject(fn {row, _index} ->
      row
      |> ensure_map()
      |> get_map("cells")
      |> Map.values()
      |> Enum.all?(&blank_text?(ensure_map(&1)["text"]))
    end)
    |> Enum.map(fn {_row, index} -> index end)
  end

  @doc """
  The values of a client's `draft` still waiting for review, for the
  document's `pending_argument`: a field by its name (`"starts_on"`), a
  rows cell as `"<rows>.<position>.<column>"`, the row by its position
  among the rows submitted (a row with every cell blank is dropped, and
  sends nothing). Fields come first, in declared order, then each rows
  field's cells row by row.

  Read like every other input of the draft: only the declared fields and
  columns, with any other key dropped. A value is pending when its state is
  `filled` or `missing`. One the draft leaves out, or whose state is no
  known state, is pending when the source (`filled`, from
  `call_source/5`) says it filled it: a malformed draft never clears a
  value the system filled. The list is the client's word on the person's
  progress; the action decides what it means.
  """
  @spec pending(t(), map, map) :: [String.t()]
  def pending(document, draft, filled) do
    draft = ensure_map(draft)
    values = get_map(draft, "values")

    fields =
      for field <- document.fields,
          pending_cell?(get_map(values, Atom.to_string(field)), Map.has_key?(filled, field)),
          do: Atom.to_string(field)

    fields ++ Enum.flat_map(document.rows, &pending_cells(&1, draft, filled))
  end

  @doc """
  Where an action's error for one key of its `pending_argument` belongs, so
  a refusal lands on that value: `[field: :starts_on]` for a field, or
  `[field: :price, path: [:lines, 1]]` for a rows cell. The inverse of
  `pending/3`'s keys.

  Names are matched against `action`'s own inputs (its arguments and
  accepted attributes) and a rows argument's item fields; nothing sent is
  turned into an atom. A name that is none of them stays the string it was
  sent as, and a key that is not a rows cell (no numeric position) is read
  as a field.

      def validate(changeset, _opts, _context) do
        case Ash.Changeset.get_argument(changeset, :pending) do
          [_ | _] = pending ->
            {:error,
             Enum.map(pending, fn key ->
               [message: "review this value first"] ++
                 AshA2ui.EditableDocument.pending_error_at(key, changeset.action)
             end)}

          _none ->
            :ok
        end
      end
  """
  @spec pending_error_at(String.t(), map) :: keyword
  def pending_error_at(key, action) when is_binary(key) do
    inputs = action_inputs(action)

    with [rows, position, column] <- String.split(key, "."),
         {index, ""} <- Integer.parse(position) do
      rows_name = Map.get(inputs, rows, rows)
      [field: rows_column(action, rows_name, column), path: [rows_name, index]]
    else
      _a_field -> [field: Map.get(inputs, key, key)]
    end
  end

  defp action_inputs(action) do
    names =
      Enum.map(Map.get(action, :arguments) || [], & &1.name) ++ (Map.get(action, :accept) || [])

    Map.new(names, &{Atom.to_string(&1), &1})
  end

  # A column is the rows argument's item field of that name, when the
  # argument declares its fields; otherwise the name as sent.
  defp rows_column(action, rows_name, column) when is_atom(rows_name) do
    fields =
      with %{constraints: constraints} <-
             Enum.find(Map.get(action, :arguments) || [], &(&1.name == rows_name)),
           items when is_list(items) <- constraints[:items],
           fields when is_list(fields) <- items[:fields] do
        Keyword.keys(fields)
      else
        _undeclared -> []
      end

    Enum.find(fields, column, &(Atom.to_string(&1) == column))
  end

  defp rows_column(_action, _rows_name, column), do: column

  defp pending_cells(rows, draft, filled) do
    filled? = Map.has_key?(filled, rows.name)
    name = Atom.to_string(rows.name)
    list = draft |> get_map("rows") |> Map.get(name)

    draft
    |> row_positions(rows.name)
    |> Enum.with_index()
    |> Enum.flat_map(fn {position, index} ->
      cells = list |> Enum.at(position) |> ensure_map() |> get_map("cells")

      for column <- rows.columns,
          pending_cell?(get_map(cells, Atom.to_string(column)), filled?),
          do: "#{name}.#{index}.#{column}"
    end)
  end

  defp pending_cell?(cell, filled?) do
    case Map.get(cell, "state") do
      state when state in @pending_states -> true
      state when state in @states -> false
      _unknown -> filled?
    end
  end
end
