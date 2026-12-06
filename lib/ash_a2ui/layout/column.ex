defmodule AshA2ui.Layout.Column do
  @moduledoc """
  One column of a work surface `layout` (see `AshA2ui.Layout`).
  """

  defstruct [:name, :label, :weight, :min, :expanded, :collapse, :components, :contexts]

  @type t :: %__MODULE__{
          name: atom(),
          label: String.t() | nil,
          weight: pos_integer(),
          min: non_neg_integer(),
          expanded: boolean(),
          collapse: boolean(),
          components: [atom()],
          contexts: [atom()]
        }
end
