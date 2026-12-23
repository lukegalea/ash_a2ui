defmodule AshA2ui.Test.DossierFlowUI do
  @moduledoc """
  Standalone UI fixture for a surface's place in a flow of pages (admin
  catalog 3.23): the third page of four, "Check details". The "Choose a
  source" step is skipped while the host page value `from_source` is set
  (a visit that already brought its source).
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_flow"
    title "New dossier"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    flow_progress do
      current :details
      label "Dossier steps"

      flow_step :template, label: "Choose a template"
      flow_step :source, label: "Choose a source", skip_when_page: :from_source
      flow_step :details, label: "Check details"
      flow_step :send
    end

    component :detail, :facts do
      context :dossier
      fields [:name, :owner]
    end
  end
end
