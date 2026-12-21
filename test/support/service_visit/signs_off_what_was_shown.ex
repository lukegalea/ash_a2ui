defmodule AshA2ui.Test.ServiceVisit.SignsOffWhatWasShown do
  @moduledoc """
  Refuses to sign off a visit whose notes changed since they were shown: the
  `shown_notes` argument must be the record's `notes` when the action runs.
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      if Ash.Changeset.get_argument(changeset, :shown_notes) == changeset.data.notes do
        changeset
      else
        Ash.Changeset.add_error(changeset,
          field: :shown_notes,
          message: "the notes changed since they were shown"
        )
      end
    end)
  end
end
