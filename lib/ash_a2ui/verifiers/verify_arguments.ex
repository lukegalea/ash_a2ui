defmodule AshA2ui.Verifiers.VerifyArguments do
  @moduledoc """
  Verifies at compile time that `argument` entities (see `AshA2ui.Argument`)
  are sound:

    * each names an argument of one of the resource's actions, once,
    * no name is declared both as an `argument` and as a `field` (one
      label per name, surface-wide), and
    * each `column` names, once, a key of the items of a list argument of
      that name: a field of a map's `fields` constraint, or an attribute of
      an embedded resource (any key when the map declares no `fields`), and
    * `accept`, `max_file_size` and `max_files` (see `AshA2ui.Upload`) are
      declared only on an argument that is an `Ash.Type.File` (or a list of
      them) wherever it is declared, `max_files` only on a list of them,
      and each `accept` entry is a file extension (`".pdf"`) or a MIME type
      (`"application/pdf"`).

  Skipped when no resource can be resolved (a standalone UI module without
  `for_resource`, or a resource not loadable at verification time).
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    arguments = Enum.filter(entities, &is_struct(&1, AshA2ui.Argument))
    fields = MapSet.new(for %AshA2ui.Field{name: name} <- entities, do: name)

    with :ok <- verify_unique(arguments, module) do
      case target_resource(dsl_state) do
        nil ->
          :ok

        resource ->
          {inputs, unseen} = carried_inputs(entities, action_arguments(resource))
          arguments = Enum.reject(arguments, &(&1.name in unseen))
          Enum.find_value(arguments, :ok, &argument_error(&1, inputs, fields, module))
      end
    end
  end

  defp verify_unique(arguments, module) do
    duplicate =
      Enum.find_value(arguments, fn argument ->
        cond do
          Enum.count(arguments, &(&1.name == argument.name)) > 1 ->
            {argument.name, "duplicate argument #{inspect(argument.name)}"}

          column = duplicate_column(argument) ->
            {argument.name,
             "argument #{inspect(argument.name)}: duplicate column #{inspect(column)}"}

          true ->
            nil
        end
      end)

    case duplicate do
      nil -> :ok
      {name, message} -> {:error, error(module, name, message)}
    end
  end

  defp duplicate_column(argument) do
    argument.columns
    |> Enum.frequencies_by(& &1.name)
    |> Enum.find_value(fn {name, count} -> count > 1 && name end)
  end

  defp argument_error(argument, inputs, fields, module) do
    message =
      cond do
        not Map.has_key?(inputs, argument.name) ->
          """
          argument #{inspect(argument.name)} is no argument of the resource's actions.

          Available arguments: #{inspect(inputs |> Map.keys() |> Enum.sort())}
          """

        argument.name in fields ->
          "#{inspect(argument.name)} is declared both as a field and as an argument; " <>
            "declare it once"

        true ->
          column_error(argument, Map.fetch!(inputs, argument.name)) ||
            upload_error(argument, Map.fetch!(inputs, argument.name))
      end

    message && {:error, error(module, argument.name, message)}
  end

  defp upload_error(%{accept: nil, max_file_size: nil, max_files: nil}, _types), do: nil

  defp upload_error(argument, types) do
    kinds =
      types |> Enum.map(fn {type, _constraints} -> AshA2ui.Upload.kind(type) end) |> Enum.uniq()

    cond do
      kinds not in [[:one], [:many]] ->
        "argument #{inspect(argument.name)} declares file limits (accept, max_file_size, " <>
          "max_files), but it is no file argument: declare it as :file or {:array, :file} " <>
          "on every action that takes it"

      argument.max_files && kinds == [:one] ->
        "argument #{inspect(argument.name)} takes one file: max_files applies to a list " <>
          "of files ({:array, :file})"

      bad = Enum.find(argument.accept || [], &(not accept_entry?(&1))) ->
        "argument #{inspect(argument.name)}: accept entry #{inspect(bad)} is neither a file " <>
          ~s{extension (".pdf") nor a MIME type ("application/pdf")}

      true ->
        nil
    end
  end

  defp accept_entry?("." <> ext), do: ext != "" and not String.contains?(ext, ["/", "."])
  defp accept_entry?(entry), do: String.match?(entry, ~r{\A[\w.+-]+/[\w.+*-]+\z})

  defp column_error(%{columns: []}, _types), do: nil

  defp column_error(argument, types) do
    keys = Enum.map(types, &item_keys/1)

    if Enum.all?(keys, &is_nil/1) do
      "argument #{inspect(argument.name)} declares columns, but it is no list of maps " <>
        "(an {:array, :map} or a list of an embedded resource)"
    else
      case Enum.find(argument.columns, &(not item_key?(keys, &1.name))) do
        nil ->
          nil

        %{name: column} ->
          known = keys |> Enum.filter(&is_list/1) |> Enum.concat() |> Enum.uniq()

          "argument #{inspect(argument.name)}: column #{inspect(column)} is no key of its " <>
            "items. Available keys: #{inspect(known)}"
      end
    end
  end

  defp item_key?(keys, column),
    do: Enum.any?(keys, &(&1 == :any or (is_list(&1) and column in &1)))

  # The keys of a list argument's items: a map's `fields`, an embedded
  # resource's public attributes, `:any` for a map with no `fields`, and
  # `nil` when the argument is not a list of maps.
  defp item_keys({{:array, item}, constraints}) do
    item_constraints = Keyword.get(constraints || [], :items, [])
    item = Ash.Type.get_type(item)

    cond do
      is_list(item_constraints[:fields]) ->
        Keyword.keys(item_constraints[:fields])

      is_atom(item) and Code.ensure_loaded?(item) and ResourceInfo.resource?(item) ->
        item |> ResourceInfo.public_attributes() |> Enum.map(& &1.name)

      item in [Ash.Type.Map, :map] ->
        :any

      true ->
        nil
    end
  end

  defp item_keys(_type), do: nil

  # 3.43: a carried document's file fields are arguments of its `from`'s
  # resource, which this surface may not share. Its inputs join the
  # surface's when `from` is loaded; otherwise those fields are left
  # unchecked (`unseen`), as cross-module compile order requires.
  defp carried_inputs(entities, inputs) do
    for %AshA2ui.EditableDocument.Carried{from: from, fields: [_ | _] = names} <- entities,
        reduce: {inputs, []} do
      {inputs, unseen} ->
        if Code.ensure_loaded?(from) and function_exported?(from, :spark_dsl_config, 0) do
          from_inputs = from |> AshA2ui.Info.resource!() |> action_arguments()
          {Map.merge(inputs, Map.take(from_inputs, names), fn _name, a, b -> a ++ b end), unseen}
        else
          {inputs, unseen ++ names}
        end
    end
  end

  # Every argument name of the resource's actions, with each type it is
  # declared with: `%{name => [{type, constraints}]}`.
  defp action_arguments(resource) do
    for action <- ResourceInfo.actions(resource),
        argument <- action.arguments,
        reduce: %{} do
      acc ->
        Map.update(
          acc,
          argument.name,
          [{argument.type, argument.constraints}],
          &[{argument.type, argument.constraints} | &1]
        )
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
    DslError.exception(module: module, path: [:a2ui, :argument, name], message: message)
  end
end
