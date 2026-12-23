defmodule AshA2ui.FlowProgress.BackLink do
  @moduledoc "Target struct for a `flow_progress`'s `back_link` entity: the link out of the flow."

  defstruct [:label, :href, :page, :live, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t(),
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil
        }
end
