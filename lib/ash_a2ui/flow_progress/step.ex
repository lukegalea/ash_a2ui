defmodule AshA2ui.FlowProgress.Step do
  @moduledoc "Target struct for a `flow_progress`'s `flow_step` entity."

  defstruct [:name, :label, :skip_when_page, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          skip_when_page: atom | nil
        }
end
