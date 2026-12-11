defmodule AshA2ui.StepBar.Action do
  @moduledoc """
  Target struct for a `step_bar`'s `step_action` entity: a way on from the
  step, a navigation (`href`, `page`, `href_field`) or an action (`run`),
  that may need a selected row (`selection`). See `AshA2ui.StepBar`.
  """

  defstruct [
    :name,
    :label,
    :href,
    :page,
    :live,
    :href_field,
    :run,
    :selection,
    variant: :secondary,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil,
          href_field: atom | nil,
          run: atom | nil,
          selection: atom | nil,
          variant: :primary | :secondary
        }
end
