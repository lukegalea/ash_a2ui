defmodule AshA2ui.Test.ServiceVisit.NotSealed do
  @moduledoc """
  A visit may be signed off unless what the person was shown of it says it is
  sealed: the check reads the `shown_notes` argument, so whether the act is
  offered depends on what the button sends.
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the notes shown do not say the visit is sealed"

  @impl true
  def match?(_actor, %{changeset: %Ash.Changeset{} = changeset}, _opts),
    do: Ash.Changeset.get_argument(changeset, :shown_notes) != "Sealed"

  def match?(_actor, _context, _opts), do: true
end
