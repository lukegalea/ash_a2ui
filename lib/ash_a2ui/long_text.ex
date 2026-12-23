defmodule AshA2ui.LongText do
  @moduledoc """
  A form's text input with a character limit (admin catalog 3.101).

  A field (or an `argument`) drawn as a `:text_area` is a multiline input,
  the basic `TextField`'s `longText` variant. With a limit, the admin
  `TextField` carries it as `maxLength`: the input shows how many
  characters are used of it ("120 / 500") and takes no more. The limit is
  the declared `max_length`, else, for a `:text_area`, the `max_length`
  constraint of the attribute or of the argument of the form's action.

  The browser only stops the typing: the action stays the rule, and an
  over-long value it refuses lands on the field like any other error.
  """

  alias Ash.Resource.Info, as: ResourceInfo
  alias Ash.Type.NewType

  @doc """
  The most characters the form input of `field` takes on `resource`, whose
  form runs `actions` (its create and update actions, `nil`s allowed):
  the field's declared `max_length`, else for a `:text_area` the
  constraint's, else `nil` (no limit drawn).
  """
  @spec max_length(AshA2ui.Field.t() | nil, module, [atom | nil]) :: pos_integer | nil
  def max_length(%AshA2ui.Field{max_length: max}, _resource, _actions) when is_integer(max),
    do: max

  def max_length(%AshA2ui.Field{widget: :text_area, name: name}, resource, actions),
    do: constraint_max_length(resource, actions, name)

  def max_length(_field, _resource, _actions), do: nil

  @doc """
  The `max_length` constraint of the input `name` of `resource`: the
  argument of that name of the first of `actions` that takes one, else the
  attribute's. `nil` when neither has one.
  """
  @spec constraint_max_length(module | map, [atom | nil], atom) :: pos_integer | nil
  def constraint_max_length(resource, actions, name),
    do: input_max_length(input(resource, actions, name))

  @doc """
  The `max_length` constraint of an attribute or argument, its type's own
  (an `Ash.Type.NewType`'s) included, or `nil`.
  """
  @spec input_max_length(map | nil) :: pos_integer | nil
  def input_max_length(%{type: type} = input) do
    constraints = Map.get(input, :constraints) || []
    constraints = if Keyword.keyword?(constraints), do: constraints, else: []

    constraints =
      if NewType.new_type?(type),
        do: NewType.constraints(type, constraints),
        else: constraints

    case Keyword.get(constraints, :max_length) do
      max when is_integer(max) -> max
      _none -> nil
    end
  end

  def input_max_length(_input), do: nil

  @doc """
  The Ash type an attribute's or argument's `type` is at bottom: a
  `Ash.Type.NewType` resolved to the type it is built on.
  """
  @spec base_type(term) :: term
  def base_type(type) do
    type = Ash.Type.get_type(type)

    if NewType.new_type?(type),
      do: base_type(NewType.subtype_of(type)),
      else: type
  end

  @doc """
  The argument `name` of the first of `actions` that takes one, else the
  attribute `name` of `resource`, else `nil`: the input a form field names.
  """
  @spec input(module | map, [atom | nil], atom) :: map | nil
  def input(resource, actions, name) do
    argument =
      Enum.find_value(actions, fn action ->
        case action && ResourceInfo.action(resource, action) do
          %{arguments: arguments} -> Enum.find(arguments, &(&1.name == name))
          _none -> nil
        end
      end)

    argument || ResourceInfo.attribute(resource, name)
  end

  @doc """
  The admin `TextField` props of a limit: `maxLength`, and `counterLabel`,
  the counter's words for a screen reader with `%{count}` and `%{max}` left
  for the renderer to fill. `%{}` without a limit.
  """
  @spec props(pos_integer | nil, String.t()) :: map
  def props(nil, _counter_label), do: %{}

  def props(max, counter_label) when is_integer(max),
    do: %{"maxLength" => max, "counterLabel" => counter_label}
end
