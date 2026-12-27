defmodule AshA2ui.Verifiers.VerifyEditableDocuments do
  @moduledoc """
  Verifies at compile time that `editable_document` entities (see
  `AshA2ui.EditableDocument`) are sound:

    * document names are unique lowercase identifiers (`[a-z][a-z0-9_]*`:
      they appear in data-model paths and component ids),
    * a module `source` exports `document/1` (the
      `AshA2ui.EditableDocument.Source` callback), and an
      `{module, function, args}` source exports `function` with arity
      `length(args) + 1`,
    * `action` is a create or generic action of the surface's resource,
    * every field, and every `rows` entity, is an input of that action (an
      argument, or a create action's accepted attribute), a rows input is a
      list (`{:array, _}`), and no input is both,
    * `kinds` name declared fields (or columns) and known kinds, a rows
      entity has columns, and its `total` is one of them,
    * a `record_choice` names a declared field (or, inside `rows`, a
      column), once, without a `kinds` entry; a field's is not a list
      input; its `resource` is an Ash resource whose `read_action` is a read
      action, its `option_label`, `option_value` and `option_sort` are
      public attributes, its `option_search` entries public string
      attributes, and a composite primary key names `option_value`.
    * a `pending_argument` is a list argument of the action that is neither
      a field nor a rows entity, and `submit_while_pending false` comes with
      one (a disabled button alone is not a rule).
    * every `pending_as_one` entry (3.107) names a `rows` entity of the
      document, not a field and not an unknown name.
    * a `confirm_pending` names a boolean argument of the action that is
      not a field, a rows entity or the `pending_argument`, and does not
      come with `submit_while_pending false` (the submit must be pressable
      for the confirmation to open).
    * a `secondary_action` has an address: `href` or `page`; and `labels`
      and `label_page` come together. A `next_step` has an address too.
    * a `carried_document` (3.40) names no `editable_document` of the
      same surface, its `secondary_action` has an address, and its
      `from`, when it can be loaded, declares an `editable_document` of
      that name with a `next_step`, and each of its `fields` (3.43) is a
      file argument (`Ash.Type.File`, or a list of them) of that
      document's action.

  Resource and source checks are skipped when the module cannot be loaded
  at verification time (cross-module compile ordering), matching the other
  verifiers.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.EditableDocument
  alias AshA2ui.EditableDocument.Value
  alias AshA2ui.Verifiers.VerifyRelationships
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)

    documents =
      dsl_state
      |> Verifier.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, EditableDocument))

    resource = target_resource(dsl_state)

    carried =
      dsl_state
      |> Verifier.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, AshA2ui.EditableDocument.Carried))

    with :ok <- verify_unique(documents, module),
         :ok <- Enum.find_value(documents, :ok, &document_error(&1, resource, module)) do
      Enum.find_value(carried, :ok, &carried_error(&1, documents, module))
    end
  end

  defp carried_error(carried, documents, module) do
    checks = [
      fn ->
        if Enum.any?(documents, &(&1.name == carried.name)),
          do: "the surface also declares an editable_document #{inspect(carried.name)}"
      end,
      fn -> secondary_error(carried.secondary_action) end,
      fn -> from_error(carried) end
    ]

    case Enum.find_value(checks, & &1.()) do
      nil ->
        nil

      message ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :carried_document, carried.name],
           message: "carried_document #{inspect(carried.name)}: #{message}"
         )}
    end
  end

  # `from` is checked only when it is loaded (cross-module compile order).
  defp from_error(%{from: from, name: name} = carried) do
    if Code.ensure_loaded?(from) and function_exported?(from, :spark_dsl_config, 0) do
      case Enum.find(EditableDocument.documents(from), &(&1.name == name)) do
        nil ->
          "#{inspect(from)} declares no editable_document #{inspect(name)}"

        %{next_step: nil} ->
          "#{inspect(from)}'s editable_document #{inspect(name)} declares no next_step " <>
            "to carry its drafts"

        document ->
          file_fields_error(carried.fields || [], document, from)
      end
    end
  end

  # 3.43: a carried page's fields are file arguments of the document's
  # action, on the resource of `from`.
  defp file_fields_error([], _document, _from), do: nil

  defp file_fields_error(fields, document, from) do
    action = ResourceInfo.action(AshA2ui.Info.resource!(from), document.action)
    arguments = Map.new((action && action.arguments) || [], &{&1.name, &1.type})

    case Enum.find(fields, &is_nil(AshA2ui.Upload.kind(Map.get(arguments, &1)))) do
      nil ->
        nil

      field ->
        "field #{inspect(field)} is no file argument (:file or {:array, :file}) of " <>
          "#{inspect(document.action)}"
    end
  end

  defp verify_unique(documents, module) do
    documents
    |> Enum.frequencies_by(& &1.name)
    |> Enum.find(fn {_name, count} -> count > 1 end)
    |> case do
      nil -> :ok
      {name, _count} -> error(module, name, "duplicate editable_document #{inspect(name)}")
    end
  end

  defp document_error(document, resource, module) do
    checks = [
      fn -> name_error(document) end,
      fn -> source_error(document) end,
      fn -> kinds_error(document.kinds, document.fields, "field") end,
      fn -> overlap_error(document) end,
      fn -> pending_error(document) end,
      fn -> pending_as_one_error(document) end,
      fn -> confirm_error(document) end,
      fn -> secondary_error(document.secondary_action) end,
      fn -> next_error(document.next_step) end,
      fn -> Enum.find_value(document.rows, &rows_error/1) end,
      fn -> choices_error(document.record_choices, document.fields, document.kinds, "field") end,
      fn -> Enum.find_value(document.rows, &rows_choices_error/1) end,
      fn -> resource && action_error(document, resource) end
    ]

    case Enum.find_value(checks, & &1.()) do
      nil ->
        nil

      message ->
        error(module, document.name, "editable_document #{inspect(document.name)}: #{message}")
    end
  end

  defp name_error(document) do
    unless Regex.match?(@name, Atom.to_string(document.name)),
      do: "the name must be a lowercase identifier ([a-z][a-z0-9_]*)"
  end

  defp source_error(%{source: {source, function, args}}) do
    arity = length(args) + 1

    if Code.ensure_loaded?(source) and not function_exported?(source, function, arity),
      do: "the source #{inspect(source)}.#{function}/#{arity} is not exported"
  end

  defp source_error(%{source: source}) when is_atom(source) do
    if Code.ensure_loaded?(source) and not function_exported?(source, :document, 1),
      do:
        "the source #{inspect(source)} does not export document/1 " <>
          "(implement AshA2ui.EditableDocument.Source)"
  end

  defp kinds_error(kinds, names, what) do
    Enum.find_value(kinds, fn {name, kind} ->
      cond do
        name not in names ->
          "kinds names #{inspect(name)}, which is no #{what} of it"

        kind not in Value.kinds() ->
          "kind #{inspect(kind)} is not one of #{inspect(Value.kinds())}"

        true ->
          nil
      end
    end)
  end

  defp overlap_error(document) do
    case Enum.find(document.rows, &(&1.name in document.fields)) do
      nil -> nil
      rows -> "#{inspect(rows.name)} is both a field and a rows entity"
    end
  end

  defp pending_error(%{pending_argument: nil, submit_while_pending: false}),
    do: "submit_while_pending false needs a pending_argument for the action to refuse with"

  defp pending_error(%{pending_argument: nil}), do: nil

  defp pending_error(%{pending_argument: argument} = document) do
    if argument in document.fields or Enum.any?(document.rows, &(&1.name == argument)),
      do: "pending_argument #{inspect(argument)} is also a field or a rows entity"
  end

  defp pending_as_one_error(document) do
    Enum.find_value(document.pending_as_one, fn name ->
      cond do
        Enum.any?(document.rows, &(&1.name == name)) ->
          nil

        name in document.fields ->
          "pending_as_one #{inspect(name)} is a field, not a rows entity: " <>
            "only a rows entity's cells count as one"

        true ->
          "pending_as_one #{inspect(name)} names no rows entity of the document"
      end
    end)
  end

  defp secondary_error(%{href: nil, page: nil, label: label}),
    do: "secondary_action #{inspect(label)} needs an address: href or page"

  defp secondary_error(%{label_page: nil, labels: [_ | _], label: label}),
    do: "secondary_action #{inspect(label)}: labels need a label_page whose value picks them"

  defp secondary_error(%{label_page: page, labels: [], label: label}) when not is_nil(page),
    do:
      "secondary_action #{inspect(label)}: label_page #{inspect(page)} needs labels to pick from"

  defp secondary_error(_action), do: nil

  defp next_error(%{href: nil, page: nil, label: label}),
    do: "next_step #{inspect(label)} needs an address: href or page"

  defp next_error(_step), do: nil

  defp confirm_error(%{confirm_pending: nil}), do: nil

  defp confirm_error(%{confirm_pending: _confirm, submit_while_pending: false}),
    do:
      "confirm_pending asks before a submit while values wait; it cannot be declared " <>
        "with submit_while_pending false"

  defp confirm_error(%{confirm_pending: %{argument: argument}} = document) do
    if argument in document.fields or argument == document.pending_argument or
         Enum.any?(document.rows, &(&1.name == argument)),
       do:
         "confirm_pending argument #{inspect(argument)} is also a field, a rows entity " <>
           "or the pending_argument"
  end

  defp rows_error(rows) do
    cond do
      rows.columns == [] ->
        "rows #{inspect(rows.name)} has no columns"

      rows.total && rows.total not in rows.columns ->
        "rows #{inspect(rows.name)}: total #{inspect(rows.total)} is not one of its columns"

      true ->
        kinds_error(rows.kinds, rows.columns, "column")
    end
  end

  defp rows_choices_error(rows) do
    case choices_error(rows.record_choices, rows.columns, rows.kinds, "column") do
      nil -> nil
      message -> "rows #{inspect(rows.name)}: #{message}"
    end
  end

  defp choices_error(choices, names, kinds, what) do
    duplicate =
      choices |> Enum.frequencies_by(& &1.name) |> Enum.find(fn {_name, n} -> n > 1 end)

    case duplicate do
      {name, _count} -> "#{inspect(name)} has two record_choice entities"
      nil -> Enum.find_value(choices, &choice_error(&1, names, kinds, what))
    end
  end

  defp choice_error(choice, names, kinds, what) do
    cond do
      choice.name not in names ->
        "record_choice #{inspect(choice.name)} is no #{what} of it"

      Keyword.has_key?(kinds, choice.name) ->
        "#{inspect(choice.name)} has both a kinds entry and a record_choice"

      true ->
        choice_resource_error(choice)
    end
  end

  @doc false
  # What is wrong with a record choice's resource and its options, or nil.
  # Shared with the record choices of editable detail cards (catalog 3.96,
  # `AshA2ui.Verifiers.VerifyEditable`).
  @spec record_choice_error(AshA2ui.EditableDocument.RecordChoice.t()) :: String.t() | nil
  def record_choice_error(choice), do: choice_resource_error(choice)

  defp choice_resource_error(%{resource: resource} = choice) do
    cond do
      not Code.ensure_loaded?(resource) ->
        nil

      not ResourceInfo.resource?(resource) ->
        "record_choice #{inspect(choice.name)}: #{inspect(resource)} is not an Ash resource"

      message = choice_read_error(choice) ->
        "record_choice #{inspect(choice.name)}: #{message}"

      true ->
        choice_options_error(choice)
    end
  end

  defp choice_read_error(%{read_action: nil}), do: nil

  defp choice_read_error(%{resource: resource, read_action: name}) do
    case ResourceInfo.action(resource, name) do
      %{type: :read} -> nil
      _other -> "#{inspect(name)} is not a read action of #{inspect(resource)}"
    end
  end

  defp choice_options_error(%{resource: resource} = choice) do
    attribute =
      Enum.find([:option_label, :option_value, :option_sort], fn option ->
        name = Map.get(choice, option)
        name && not match?(%{public?: true}, ResourceInfo.attribute(resource, name))
      end)

    cond do
      attribute ->
        "record_choice #{inspect(choice.name)}: #{attribute} " <>
          "#{inspect(Map.get(choice, attribute))} must be a public attribute of " <>
          inspect(resource)

      is_nil(choice.option_value) and match?([_, _ | _], ResourceInfo.primary_key(resource)) ->
        "record_choice #{inspect(choice.name)}: #{inspect(resource)} has a composite " <>
          "primary key; set option_value"

      true ->
        case VerifyRelationships.verify_option_search(
               choice.option_search,
               resource,
               nil,
               [],
               "record_choice #{inspect(choice.name)}"
             ) do
          :ok -> nil
          {:error, error} -> error.message
        end
    end
  end

  defp action_error(document, resource) do
    case ResourceInfo.action(resource, document.action) do
      %{type: type} when type in [:create, :action] ->
        Enum.find_value(document.fields, &field_error(document, resource, &1)) ||
          Enum.find_value(document.rows, &rows_input_error(document, resource, &1)) ||
          Enum.find_value(document.record_choices, &choice_input_error(document, resource, &1)) ||
          pending_argument_error(document, resource) ||
          confirm_argument_error(document, resource)

      %{type: type} ->
        "action #{inspect(document.action)} is a #{type} action; it must be a create or " <>
          "generic action"

      nil ->
        "action #{inspect(document.action)} is not an action of the resource"
    end
  end

  defp field_error(document, resource, field) do
    if is_nil(EditableDocument.input(resource, document.action, field)),
      do: "#{inspect(field)} is not an input of action #{inspect(document.action)}"
  end

  # A record choice fills one value: a list input would be a choice of
  # several records, which a record choice is not.
  defp choice_input_error(document, resource, choice) do
    case EditableDocument.input(resource, document.action, choice.name) do
      {{:array, _item}, _constraints} ->
        "record_choice #{inspect(choice.name)} fills a list input; it chooses one record"

      _one_or_none ->
        nil
    end
  end

  defp rows_input_error(document, resource, rows) do
    case EditableDocument.input(resource, document.action, rows.name) do
      nil -> "rows #{inspect(rows.name)} is not an input of action #{inspect(document.action)}"
      {{:array, _item}, _constraints} -> nil
      {_type, _constraints} -> "rows #{inspect(rows.name)} must fill a list input ({:array, _})"
    end
  end

  defp pending_argument_error(%{pending_argument: nil}, _resource), do: nil

  defp pending_argument_error(document, resource) do
    action = ResourceInfo.action(resource, document.action)

    case Enum.find(action.arguments, &(&1.name == document.pending_argument)) do
      nil ->
        "pending_argument #{inspect(document.pending_argument)} is not an argument of " <>
          "action #{inspect(document.action)}"

      %{type: {:array, _item}} ->
        nil

      _argument ->
        "pending_argument #{inspect(document.pending_argument)} must be a list argument " <>
          "({:array, :string})"
    end
  end

  defp confirm_argument_error(%{confirm_pending: nil}, _resource), do: nil

  defp confirm_argument_error(%{confirm_pending: %{argument: name}} = document, resource) do
    action = ResourceInfo.action(resource, document.action)

    case Enum.find(action.arguments, &(&1.name == name)) do
      nil ->
        "confirm_pending argument #{inspect(name)} is not an argument of action " <>
          inspect(document.action)

      %{type: type} ->
        unless Ash.Type.get_type(type) == Ash.Type.Boolean,
          do: "confirm_pending argument #{inspect(name)} must be a :boolean argument"
    end
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource), do: resource
    end
  end

  defp error(module, name, message) do
    {:error,
     DslError.exception(module: module, path: [:a2ui, :editable_document, name], message: message)}
  end
end
