defmodule AshA2ui.Test.DossierDescribedByPageUI do
  @moduledoc """
  Standalone UI fixture for a description picked by a host page value
  (admin catalog 3.45): the host's `start` value picks the line, and one of
  the lines reads the host's `group` value.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_described_by_page"
    title "Check details"

    description "Check the details, then continue.",
      bind: [group: {:page, :group}],
      text_page: :start,
      texts: [
        blank: "Fill in the details yourself, then continue.",
        copy: "Check the details copied from %{group}."
      ]

    component :table do
      fields [:name]
    end
  end
end
