defmodule AshA2ui.Layout.Column do
  @moduledoc """
  One column of a work surface `layout` (see `AshA2ui.Layout`).
  """

  defstruct [
    :name,
    :label,
    :row,
    :weight,
    :min,
    :expanded,
    :collapse,
    :components,
    :contexts,
    :purpose,
    :preset,
    world: :current,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom(),
          label: String.t() | nil,
          row: pos_integer(),
          weight: pos_integer(),
          min: non_neg_integer(),
          expanded: boolean(),
          collapse: boolean(),
          components: [atom()],
          contexts: [atom()],
          purpose: AshA2ui.Layout.purpose() | nil,
          preset: AshA2ui.Layout.preset() | nil,
          world: :current | :live
        }
end
