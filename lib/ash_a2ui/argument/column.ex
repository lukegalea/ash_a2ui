defmodule AshA2ui.Argument.Column do
  @moduledoc """
  Target struct for the `column` entity inside `argument`: how the surface
  names one key of a list-of-maps argument's items, such as a column of an
  editable document's rows table. See `AshA2ui.Argument`.
  """

  defstruct [:name, :label, :help, :placeholder, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          help: String.t() | nil,
          placeholder: String.t() | nil
        }
end
