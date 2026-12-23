defmodule AshA2ui.Test.Dossier.SignsWhatWasShown do
  @moduledoc """
  Refuses to sign a dossier that has changed since it was shown: the `shown_as`
  argument must be what the record's `shown_as` is when the action runs.
  """

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      %{name: name, owner: owner} = changeset.data

      if Ash.Changeset.get_argument(changeset, :shown_as) == "#{name} / #{owner}" do
        changeset
      else
        Ash.Changeset.add_error(changeset,
          field: :shown_as,
          message: "the dossier changed since it was shown"
        )
      end
    end)
  end
end
