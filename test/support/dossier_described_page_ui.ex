defmodule AshA2ui.Test.DossierDescribedPageUI do
  @moduledoc """
  Standalone UI fixture for a description under a declared page header's
  title (admin catalog 3.33), with no placeholder.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_described_page"

    description "Only the dossiers your team can open."

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    page_header do
      context :dossier
      title :name
    end

    component :detail, :facts do
      context :dossier
      fields [:owner]
    end
  end
end
