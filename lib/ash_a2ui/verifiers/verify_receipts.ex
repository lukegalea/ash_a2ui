defmodule AshA2ui.Verifiers.VerifyReceipts do
  @moduledoc """
  Verifies at compile time that `:receipt` components and the `receipt` of
  fields and row layouts (see `AshA2ui.Receipt`) are sound:

    * a receipt names a declared `context`, whose selection is the address,
      and a `source` that exports `explain/2` (the `AshA2ui.Receipt.Source`
      callback),
    * its name is a lowercase identifier (it appears in `/receipt/<name>` and
      in component ids), and it takes no option that only other components
      read,
    * a surface whose fields or row layout declare `receipt`, or whose matrix
      declares `cell_receipt`, has a `:receipt` component to open, and one
      context for all of them,
    * the field an address is read from is a public attribute, calculation or
      aggregate of every resource whose records draw the value,
    * a field that declares `receipt` is drawn by a table or a `:detail`
      card. A `:matrix` table has a button in its cells where it declares
      `cell_receipt`, and draws no other value to put one beside,
    * a row layout's `receipt` does not repeat its title's.

  The source is not checked when it cannot be loaded yet (cross-module
  compile ordering), as in the other verifiers.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.{Component, Matrix}
  alias AshA2ui.Verifiers.DrawnFields
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/

  @allowed ~w(source context name as label section __struct__ __spark_metadata__ world)a

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    contexts = for %AshA2ui.Context{} = context <- entities, do: {context.name, context}
    components = Enum.filter(entities, &is_struct(&1, Component))
    receipts = Enum.filter(components, &(&1.name == :receipt))
    fields = for %AshA2ui.Field{} = field <- entities, into: %{}, do: {field.name, field}

    problem =
      Enum.find_value(receipts, &receipt_problem(&1, contexts)) ||
        opener_problem(fields, components, receipts) ||
        Enum.find_value(components, &layout_problem(&1, fields)) ||
        address_problem(
          fields,
          components,
          DrawnFields.target(dsl_state, module),
          Map.new(contexts)
        ) ||
        undrawn_problem(fields, components)

    case problem do
      nil ->
        :ok

      {path, message} ->
        {:error, DslError.exception(module: module, path: [:a2ui | path], message: message)}
    end
  end

  defp receipt_problem(receipt, contexts) do
    key = Component.key(receipt)
    option = Component.set_option(receipt, Map.keys(%Component{}) -- @allowed)

    message =
      cond do
        not Regex.match?(@name, to_string(key)) ->
          "the name of a :receipt must be a lowercase identifier ([a-z][a-z0-9_]*)"

        option ->
          "`#{option}` is not an option of a :receipt component"

        is_nil(receipt.context) ->
          "a :receipt component must declare the `context` whose selection is the address " <>
            "of the value (see AshA2ui.Receipt)"

        not List.keymember?(contexts, receipt.context, 0) ->
          "context #{inspect(receipt.context)} is not a declared context"

        true ->
          source_message(receipt.source)
      end

    message && {[:component, key], message}
  end

  defp source_message(nil),
    do: "a :receipt component must declare a `source` (see AshA2ui.Receipt.Source)"

  defp source_message(source) do
    if Code.ensure_loaded?(source) and not function_exported?(source, :explain, 2),
      do:
        "the source #{inspect(source)} does not export explain/2 " <>
          "(implement AshA2ui.Receipt.Source)"
  end

  # What a button opens.
  defp opener_problem(fields, components, receipts) do
    if opener = first_opener(fields, components) do
      case receipts |> Enum.map(& &1.context) |> Enum.uniq() do
        [_context] ->
          nil

        [] ->
          {opener, "`receipt` needs a :receipt component on the surface to open"}

        several ->
          {opener,
           "`receipt` opens the surface's :receipt component, which must be over one context, " <>
             "got: #{Enum.map_join(several, ", ", &inspect/1)}"}
      end
    end
  end

  defp first_opener(fields, components) do
    Enum.find_value(fields, fn {name, field} -> field.receipt && [:field, name, :receipt] end) ||
      Enum.find_value(components, fn component ->
        match?(%{receipt: receipt} when not is_nil(receipt), Matrix.beside(component)) &&
          [:component, Component.key(component) | receipt_option(component)]
      end)
  end

  defp receipt_option(component),
    do: if(matrix?(component), do: [:cell_receipt], else: [:row_layout, :receipt])

  defp layout_problem(%{row_layout: %{receipt: receipt, title: title}} = component, fields)
       when not is_nil(receipt) do
    path = [:component, Component.key(component), :row_layout, :receipt]

    cond do
      matrix?(component) -> {path, matrix_message()}
      fields[title] && fields[title].receipt -> {path, repeated_message(title)}
      true -> nil
    end
  end

  # A cell has one button, and it opens what both of them say.
  defp layout_problem(
         %{display: :matrix, cell_field: name, cell_receipt: receipt} = component,
         fields
       )
       when not is_nil(receipt) do
    own = fields[name] && fields[name].receipt

    if own && address_name(own, name) != address_name(receipt, name) do
      {[:component, Component.key(component), :cell_receipt],
       "#{inspect(name)} declares another `receipt`, and a cell has one. Declare the same of both"}
    end
  end

  defp layout_problem(_component, _fields), do: nil

  defp repeated_message(title),
    do: "its title #{inspect(title)} declares a `receipt` already, declare one of them"

  defp matrix_message,
    do:
      "a :matrix table puts a receipt beside its cells, where it declares `cell_receipt`, and " <>
        "draws no other value to put one beside"

  # Every record that draws a value with a receipt has to carry its address.
  defp address_problem(fields, components, target, contexts) do
    Enum.find_value(components, fn component ->
      resource = DrawnFields.resource(component, target, contexts)

      with true <- drawn?(component) and not is_nil(resource),
           {source, name} <- unknown_address(component, fields, resource) do
        {[:component, Component.key(component)],
         "the receipt of #{inspect(name)} reads its address from #{inspect(source)}, which is " <>
           "not a public attribute, calculation or aggregate of #{inspect(resource)}"}
      else
        _readable -> nil
      end
    end)
  end

  defp unknown_address(component, fields, resource) do
    layout = Matrix.beside(component)

    entries =
      for name <- component.fields || [],
          field = fields[name],
          field && field.receipt,
          do: {name, field.receipt}

    entries =
      case layout do
        %{receipt: receipt} when not is_nil(receipt) -> [{layout.title, receipt} | entries]
        _no_receipt -> entries
      end

    Enum.find_value(entries, fn {name, receipt} ->
      source = address_name(receipt, name)
      if not DrawnFields.readable?(resource, source), do: {source, name}
    end)
  end

  defp address_name({:calc, source}, _name), do: to_string(source)
  defp address_name(true, name), do: "#{name}_receipt"

  defp undrawn_problem(fields, components) do
    Enum.find_value(fields, fn {name, field} ->
      drawing = Enum.filter(components, &(drawn?(&1) and name in (&1.fields || [])))

      cond do
        is_nil(field.receipt) ->
          nil

        drawing == [] ->
          {[:field, name, :receipt],
           "no table or :detail component of the surface draws this field"}

        Enum.all?(drawing, &without_button?(&1, name)) ->
          {[:field, name, :receipt], matrix_message()}

        true ->
          nil
      end
    end)
  end

  defp drawn?(%{name: name, alert: nil}), do: name in [:table, :detail]
  defp drawn?(_component), do: false

  defp without_button?(component, name) do
    matrix?(component) and (component.cell_field != name or is_nil(component.cell_receipt))
  end

  defp matrix?(component), do: component.display == :matrix
end
