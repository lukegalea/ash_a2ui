defmodule AshA2ui.Test.ServiceVisit.NamesAVisit do
  @moduledoc """
  A manager may run a generic action of a visit only when it is given the id of
  the visit it is about: what an act is offered on is decided with that id.
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "a manager, given the id of a visit"

  @impl true
  def match?(%{role: :manager}, %{subject: %Ash.ActionInput{arguments: arguments}}, _opts),
    do: is_binary(arguments[:record_id])

  def match?(_actor, _context, _opts), do: false
end
