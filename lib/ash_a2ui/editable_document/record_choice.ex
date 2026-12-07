defmodule AshA2ui.EditableDocument.RecordChoice do
  @moduledoc """
  A value of an editable document that is one record the person can read
  (the `record_choice` entity, inside `editable_document` for a field or
  inside `rows` for a column).

  The options are a read of `resource` through `read_action` (its primary
  read by default) run as the actor, with the surface's tenant: a record the
  actor cannot read is never offered. Each option is labelled by
  `option_label` and submitted as its `option_value` (the primary key by
  default). With `option_search`, the person searches the options by text
  (the `option_search` action, a case-insensitive contains over those
  attributes). The value is drafted as the chosen option's value and label;
  the server reads the chosen record again as the actor on every check and
  on the submit, so a value the actor cannot read is refused. See
  `AshA2ui.EditableDocument`.
  """

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.ResolvedView

  defstruct [
    :name,
    :resource,
    :read_action,
    :option_label,
    :option_value,
    :option_sort,
    option_limit: 100,
    option_search: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          resource: module,
          read_action: atom | nil,
          option_label: atom | nil,
          option_value: atom | nil,
          option_sort: atom | nil,
          option_limit: pos_integer,
          option_search: [atom]
        }

  @doc """
  The option source of a record choice, in the shape
  `AshA2ui.OptionReads` reads (and `AshA2ui.Info.option_entry/2` labels):
  the defaults resolved as a relationship select resolves them.
  """
  @spec source(t()) :: map
  def source(%__MODULE__{} = choice) do
    option_value = choice.option_value || single_primary_key(choice.resource)

    option_label =
      choice.option_label || ResolvedView.default_option_label(choice.resource, option_value)

    %{
      destination: choice.resource,
      read_action: choice.read_action,
      option_label: option_label,
      option_value: option_value,
      option_sort: choice.option_sort || option_label,
      option_limit: choice.option_limit,
      search_fields: choice.option_search
    }
  end

  defp single_primary_key(resource) do
    case ResourceInfo.primary_key(resource) do
      [key] ->
        key

      composite ->
        raise ArgumentError,
              "#{inspect(resource)} has a composite primary key #{inspect(composite)}: " <>
                "set option_value"
    end
  end
end
