defmodule AshA2ui.StepBar.Previous do
  @moduledoc "Target struct for a `step_bar`'s `previous` entity: the link back to the step before."

  defstruct [:label, :href, :page, :live, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t(),
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil
        }
end
