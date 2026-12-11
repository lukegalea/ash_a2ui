defmodule AshA2ui.Test.DossierDescribedUI do
  @moduledoc """
  Standalone UI fixture for a surface's description (admin catalog 3.34): a
  line under the title and the "Step N of M" eyebrow, filled from the
  selected dossier's owner and the host page's `group` value.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_described"
    title "New dossier"

    description "Dossiers of %{owner} in %{group}.",
      bind: [owner: {:context, :dossier, :owner}, group: {:page, :group}]

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    flow_progress do
      current :details
      placement :top_bar
      step_eyebrow true

      flow_step :template, label: "Choose a template"
      flow_step :details, label: "Check details"
    end

    component :detail, :facts do
      context :dossier
      fields [:name]
    end
  end
end
