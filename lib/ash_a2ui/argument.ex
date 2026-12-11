defmodule AshA2ui.Argument do
  @moduledoc """
  Target struct for the `argument` DSL entity: how the surface names one
  action argument wherever it draws it as an input (a form field, a prompt
  field, a report or chart param, an editable document's value or rows
  table), and, for a list-of-maps argument, each key of its items
  (`column`, see `AshA2ui.Argument.Column`).

  The argument counterpart of a `field` override, which names a field of
  the resource. `label`, `help` and `placeholder` are translated in the
  metadata domain like a field's label.
  """

  defstruct [:name, :label, :help, :placeholder, columns: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          help: String.t() | nil,
          placeholder: String.t() | nil,
          columns: [AshA2ui.Argument.Column.t()]
        }

  @doc "The `column` of `argument` named `name`, or `nil`."
  @spec column(t() | nil, atom) :: AshA2ui.Argument.Column.t() | nil
  def column(nil, _name), do: nil
  def column(%__MODULE__{columns: columns}, name), do: Enum.find(columns, &(&1.name == name))
end
