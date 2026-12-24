defmodule AshA2ui.RequiredInput do
  @moduledoc """
  Whether an action refuses an input left empty: an argument with
  `allow_nil? false`, or an accepted attribute the action requires
  (`require_attributes`, or a non-nil attribute without a default on a
  create, unless the action lists it in `allow_nil_input`). The one rule
  behind a prompt field's `required` in `AshA2ui.Manifest` and a form's
  submit held while a required field is empty (`submit_while_empty false`,
  admin catalog 3.100).

  A form sends each of its fields, so on an update an empty field sets the
  attribute to nil, which Ash refuses for a non-nil attribute
  (`sent: true`). A prompt leaves an input out, so there only
  `require_attributes` counts on an update.
  """

  alias Ash.Resource.Info, as: ResourceInfo

  @doc """
  Whether `ash_action` (an action struct of `resource`) refuses the input
  `name` empty. A name that is neither an argument of the action nor an
  attribute of the resource is not required.
  """
  @spec required?(Ash.Resource.t(), struct, atom, keyword) :: boolean
  def required?(resource, ash_action, name, opts \\ []) do
    case Enum.find(ash_action.arguments, &(&1.name == name)) do
      %{allow_nil?: allow_nil?} ->
        not allow_nil?

      nil ->
        case ResourceInfo.attribute(resource, name) do
          nil -> false
          attribute -> attribute_required?(ash_action, attribute, opts[:sent] == true)
        end
    end
  end

  @doc """
  The inputs of `fields` the action `action` of `resource` refuses empty,
  in their order, each sent as a form sends it (`sent: true`). `[]`
  without an action.
  """
  @spec fields(Ash.Resource.t(), atom | nil, [atom]) :: [atom]
  def fields(_resource, nil, _fields), do: []

  def fields(resource, action, fields) do
    case ResourceInfo.action(resource, action) do
      nil -> []
      ash_action -> Enum.filter(fields, &required?(resource, ash_action, &1, sent: true))
    end
  end

  defp attribute_required?(ash_action, attribute, sent?) do
    allow_nil_input = Map.get(ash_action, :allow_nil_input, [])

    attribute.name in Map.get(ash_action, :require_attributes, []) or
      (not attribute.allow_nil? and attribute.name not in allow_nil_input and
         refused_empty?(ash_action.type, attribute, sent?))
  end

  # A create fills a missing value from its default; an update refuses a
  # non-nil attribute set to nil, which only a sent field does.
  defp refused_empty?(:create, attribute, _sent?), do: is_nil(attribute.default)
  defp refused_empty?(:update, _attribute, sent?), do: sent?
  defp refused_empty?(_type, _attribute, _sent?), do: false
end
