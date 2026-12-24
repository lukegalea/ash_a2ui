defmodule AshA2ui.Test.DossierCloseUI do
  @moduledoc """
  Standalone UI fixture for admin catalog 3.106: a table of dossiers whose
  "Close" row action asks first, naming the dossier, says which it closed,
  and is drawn as a link; `:reopen` keeps the library's words.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_close"

    component :table do
      fields [:name, :state]
      row_actions [:close, :reopen]
    end

    action :close do
      label "Close"
      style :link
      success_message "%{name} is closed."

      confirmation do
        title "Close %{name}?"
        body "Its owner, %{owner}, can open it again."
      end
    end

    action :reopen do
      label "Reopen"
    end
  end
end
