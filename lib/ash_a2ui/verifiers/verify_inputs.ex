defmodule AshA2ui.Verifiers.VerifyInputs do
  @moduledoc """
  Verifies at compile time how a `field` or an `argument` says a form or a
  card draws it (admin catalog 3.101, `AshA2ui.LongText` and
  `AshA2ui.Switch`):

    * `widget :switch` draws a boolean: the field is a boolean of each
      resource that draws it (the surface's, and the record of each
      `:detail` card showing it), and the argument a boolean argument of
      the actions that take it;
    * a switch with a `field_action` runs it with the value, so the action
      accepts the field or takes an argument of its name, and it is not
      drawn in a table (a row's action is a button);
    * `widget :text_area` and `max_length` are for text: a string field or
      argument, and `max_length` only with a `:text_field` or `:text_area`
      (or no widget);
    * a declared `max_length` is not above the `max_length` constraint of
      the attribute or argument it limits: the counter would let a person
      type what the action refuses.

  Skipped when no resource can be resolved.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.LongText
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @text_widgets [nil, :text_field, :text_area]
  @string_types [Ash.Type.String, Ash.Type.CiString]

  @impl true
  def verify(dsl_state) do
    case target_resource(dsl_state) do
      nil ->
        :ok

      target ->
        module = Verifier.get_persisted(dsl_state, :module)
        entities = Verifier.get_entities(dsl_state, [:a2ui])

        Enum.find_value(entities, :ok, fn
          %AshA2ui.Field{} = field -> field_error(field, entities, target, module)
          %AshA2ui.Argument{} = argument -> argument_error(argument, target, module)
          _other -> nil
        end)
    end
  end

  defp field_error(%AshA2ui.Field{name: name} = field, entities, target, module) do
    message =
      switch_error(field, entities, target) ||
        text_error(field.widget, field.max_length, field_inputs(target, name), "field")

    message && error(module, [:a2ui, :field, name], message)
  end

  defp switch_error(%AshA2ui.Field{widget: :switch, name: name} = field, entities, target) do
    contexts = for %AshA2ui.Context{} = c <- entities, into: %{}, do: {c.name, c.resource}

    drawing =
      Enum.filter(entities, &(match?(%AshA2ui.Component{}, &1) and name in (&1.fields || [])))

    in_table? =
      Enum.any?(drawing, &(&1.name == :table)) and not is_nil(field.field_action)

    resources =
      drawing
      |> Enum.flat_map(fn
        %{name: :detail, context: context} -> [contexts[context]]
        %{name: :form} -> [target]
        _other -> []
      end)
      |> Enum.filter(&(&1 && resource?(&1)))
      |> Enum.uniq()

    if in_table? do
      "field #{inspect(name)} is a :switch with a field_action, which only a :detail card " <>
        "draws; a table draws its field action as a button. Leave the field out of the table"
    else
      Enum.find_value(resources, &AshA2ui.Switch.error(field, &1))
    end
  end

  defp switch_error(_field, _entities, _target), do: nil

  defp argument_error(%AshA2ui.Argument{name: name} = argument, target, module) do
    inputs = arguments(target, name)

    message =
      cond do
        inputs == [] ->
          nil

        argument.widget == :switch and not Enum.all?(inputs, &boolean?/1) ->
          "argument #{inspect(name)} is drawn as a :switch but is not a boolean"

        true ->
          text_error(argument.widget, argument.max_length, inputs, "argument")
      end

    message && error(module, [:a2ui, :argument, name], message)
  end

  # `inputs`: the attribute or arguments the limit applies to (`nil` for a
  # name with no attribute here, which is checked elsewhere).
  defp text_error(widget, max_length, inputs, kind) do
    inputs = Enum.reject(inputs, &is_nil/1)

    cond do
      widget == :text_area and not Enum.all?(inputs, &string?/1) ->
        "a #{kind} drawn as a :text_area must be a string"

      is_nil(max_length) ->
        nil

      widget not in @text_widgets ->
        "max_length is for a text input (widget :text_field or :text_area), not #{inspect(widget)}"

      not Enum.all?(inputs, &string?/1) ->
        "max_length is for a string #{kind}"

      over = Enum.find(inputs, &over?(&1, max_length)) ->
        "max_length #{max_length} is above the #{kind}'s own max_length constraint " <>
          "(#{limit(over)}): the input would take what the action refuses"

      true ->
        nil
    end
  end

  defp over?(input, max) do
    case LongText.input_max_length(input) do
      limit when is_integer(limit) -> max > limit
      nil -> false
    end
  end

  defp limit(input), do: LongText.input_max_length(input)

  defp string?(%{type: type}), do: LongText.base_type(type) in @string_types
  defp boolean?(%{type: type}), do: LongText.base_type(type) == Ash.Type.Boolean

  # A form field's value goes to its action as the argument of that name
  # when the action takes one, else as the attribute: the limit must hold
  # for each.
  defp field_inputs(target, name), do: [Info.attribute(target, name) | arguments(target, name)]

  defp arguments(target, name) do
    for action <- Info.actions(target),
        %{name: ^name} = input <- Map.get(action, :arguments, []),
        do: input
  end

  defp resource?(resource) when is_atom(resource),
    do: Code.ensure_loaded?(resource) and Info.resource?(resource)

  defp resource?(_dsl_state), do: true

  defp error(module, path, message),
    do: {:error, DslError.exception(module: module, path: path, message: message)}

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and Info.resource?(resource), do: resource
    end
  end
end
