defmodule AshA2ui.World.Refused do
  @moduledoc """
  Raised when something would be read or run in a world (see `AshA2ui.World`)
  that cannot be opened, or whose provider could not say how.

  `AshA2ui.Info.build_surface/2`, `AshA2ui.Info.build_data_model/2` and
  `AshA2ui.ActionHandler.handle/3` answer it with a message for the person, so a
  host sees it only from the functions below them.
  """

  defexception [:world]

  @type t :: %__MODULE__{world: AshA2ui.World.t()}

  @impl true
  def message(%__MODULE__{world: world}),
    do: "the world #{inspect(world.ref)} was refused (#{inspect(world.refused)})"
end
