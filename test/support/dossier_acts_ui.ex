defmodule AshA2ui.Test.DossierActsUI do
  @moduledoc """
  Standalone UI fixture for a page header's button that shows by its action's
  `visible_when`: "Reopen" while a dossier is closed, beside "Close" while it is open.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_acts"
    title "Dossier"

    context :dossier do
      resource AshA2ui.Test.Dossier
      option_label :name
      picker false
    end

    page_header do
      context :dossier
      title :name

      header_action :close do
        run :close
      end

      header_action :reopen do
        run :reopen
      end
    end

    component :detail, :facts do
      context :dossier
      fields [:name, :state]
    end

    action :close do
      visible_when state: :open
    end

    action :reopen do
      visible_when state: :closed
    end
  end
end
