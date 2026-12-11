defmodule AshA2ui.Test.DossierAiAlertUI do
  @moduledoc """
  Standalone UI fixture for the `:ai` alert variant (admin catalog 3.32): a
  dossier's notes, filled in for the person, flagged by an alert to check them.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_ai_alert"
    title "Dossier"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    component :detail, :filled do
      context :dossier

      alert do
        variant :ai
        title "These values were filled in for you"
        message :notes
      end
    end
  end
end
