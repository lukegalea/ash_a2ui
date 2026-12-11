defmodule AshA2ui.Test.DossierFlowTopBarUI do
  @moduledoc """
  Standalone UI fixture for a flow framed by the page (admin catalog 3.27):
  the flow progress in the top bar after a back link whose address the host
  page may give (`back`), and "Step N of M" over the title. The "Choose a
  source" step is skipped while the host page value `from_source` is set.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_flow_top_bar"
    title "New dossier"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    flow_progress do
      current :details
      placement :top_bar
      step_eyebrow true
      back_link "Back to dossiers", href: "/dossiers", page: :back, live: :navigate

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
