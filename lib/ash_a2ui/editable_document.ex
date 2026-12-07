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

  ## Data model

    * `/document/<name>` (the server's): `blocks`, `fields` (each field's
      `label`, `kind`, `source` and `options`), `rows` (each rows field's
      `label`, `columns`, `total`, `totalLabel`, `totalNote`, `addable`,
      `source`) and `error` (the unavailable message, or `""`).
    * `/ui/document/<name>` (the client's drafts): `values` (`%{field =>
      %{"text", "state"}}`) and `rows` (`%{rows => [%{"key", "cells" =>
      %{column => %{"text", "state"}}}]}`).
    * `/ui/document_check/<name>` (the server's answer): `errors`
      (`%{field => message}`), `rowErrors` (`%{rows => [%{column =>
      message}]}`, by row position) and `totals` (`%{rows => text}`).
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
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
    submit_while_pending: true,
    fields: [],
    kinds: [],
    rows: [],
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
          submit_label: String.t() | nil,
          success_message: String.t() | nil,
          pending_status: String.t() | nil,
          pending_status_one: String.t() | nil,
          pending_argument: atom | nil,
          submit_while_pending: boolean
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

  @doc "The document's label: the declared one, else its humanized name."
  @spec label(t(), L10n.t()) :: String.t()
  def label(%__MODULE__{label: label, name: name}, l10n), do: Label.resolve(l10n, label, name)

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
    Value.spec(type, constraints, Keyword.get(document.kinds, field))
  end

  @doc """
  The value spec of a column of a rows entity: the column's key in the
  rows input's item type (a map's `fields` constraint, or an embedded
  resource's attribute), else text.
  """
  @spec column_spec(t(), Rows.t(), module, atom) :: Value.spec()
  def column_spec(document, rows, resource, column) do
    {type, constraints} = column_input(input(resource, document.action, rows.name), column)
    Value.spec(type, constraints, Keyword.get(rows.kinds, column))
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

    case call(document.source, context) do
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
  `call_source/5` result per document (`:error` or `{:ok, normalized}`).
  """
  @spec state(t(), ResolvedView.t(), {:ok, map} | :error) :: %{
          document: map,
          draft: map,
          check: map
        }
  def state(_document, view, :error) do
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

  def state(document, view, {:ok, loaded}) do
    resource = view.resource
    l10n = view.l10n

    fields =
      Map.new(document.fields, fn field ->
        spec = field_spec(document, resource, field)

        {Atom.to_string(field),
         %{
           "label" => field_label(view, field),
           "kind" => Atom.to_string(spec.kind),
           "source" => source_text(loaded.filled, field, l10n),
           "options" => options_text(spec)
         }}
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
          {Atom.to_string(field), cell(spec, value, Map.has_key?(loaded.filled, field), l10n)}
        end),
      "rows" =>
        Map.new(document.rows, fn rows ->
          {Atom.to_string(rows.name), draft_rows(document, rows, view, loaded)}
        end)
    }

    %{
      document: %{
        "blocks" => Enum.map(loaded.blocks, &block_json/1),
        "fields" => fields,
        "rows" => rows,
        "error" => ""
      },
      draft: draft,
      check: check(document, view, draft, loaded.currency).state
    }
  end

  defp field_label(view, field) do
    case view.fields do
      %{^field => %{label: label}} when is_binary(label) -> Label.translate(view.l10n, label)
      _undeclared -> Label.resolve(view.l10n, nil, field)
    end
  end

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
            "label" => field_label(view, column),
            "kind" => Atom.to_string(spec.kind)
          }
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

  defp draft_rows(document, rows, view, loaded) do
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
             cell(specs[column], Map.get(row, column), filled?, view.l10n)}
          end)
      }
    end)
  end

  defp cell(spec, value, filled?, l10n) do
    text = Value.text(spec, value, l10n)

    state =
      cond do
        text == "" and filled? -> "missing"
        text == "" -> "empty"
        filled? -> "filled"
        true -> "typed"
      end

    %{"text" => text, "state" => state}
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
  """
  @spec check(t(), ResolvedView.t(), map, String.t() | nil) :: %{
          state: map,
          params: map,
          valid?: boolean
        }
  def check(document, view, draft, currency) do
    draft = if is_map(draft), do: draft, else: %{}
    l10n = view.l10n

    {params, errors} =
      Enum.reduce(document.fields, {%{}, %{}}, fn field, {params, errors} ->
        spec = field_spec(document, view.resource, field)
        text = draft |> get_map("values") |> get_map(Atom.to_string(field)) |> Map.get("text")

        case Value.parse(spec, text, l10n, currency) do
          {:ok, value} -> {Map.put(params, field, value), errors}
          {:error, message} -> {params, Map.put(errors, Atom.to_string(field), message)}
        end
      end)

    {params, row_errors, totals} =
      Enum.reduce(document.rows, {params, %{}, %{}}, fn rows, {params, row_errors, totals} ->
        {values, messages, total} = check_rows(document, rows, view, draft, currency)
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

  defp check_rows(document, rows, view, draft, currency) do
    specs = Map.new(rows.columns, &{&1, column_spec(document, rows, view.resource, &1)})

    parsed =
      draft
      |> get_map("rows")
      |> Map.get(Atom.to_string(rows.name))
      |> then(fn list -> if is_list(list), do: list, else: [] end)
      |> Enum.map(&check_row(&1, rows.columns, specs, view.l10n, currency))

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
  defp check_row(row, columns, specs, l10n, currency) do
    cells = row |> ensure_map() |> get_map("cells")

    Enum.reduce(columns, {%{}, %{}, true}, fn column, {values, messages, blank?} ->
      text = cells |> get_map(Atom.to_string(column)) |> Map.get("text")
      blank? = blank? and blank_text?(text)

      case Value.parse(specs[column], text, l10n, currency) do
        {:ok, value} -> {Map.put(values, column, value), messages, blank?}
        {:error, message} -> {values, Map.put(messages, Atom.to_string(column), message), blank?}
      end
    end)
  end

  defp blank_text?(text), do: not is_binary(text) or String.trim(text) == ""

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
    |> get_map("rows")
    |> Map.get(Atom.to_string(rows))
    |> then(fn list -> if is_list(list), do: list, else: [] end)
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
