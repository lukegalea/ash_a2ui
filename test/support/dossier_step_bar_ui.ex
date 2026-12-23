defmodule AshA2ui.Test.DossierStepBarUI do
  @moduledoc """
  Standalone UI fixture for a step bar (admin catalog 3.37): a list of
  dossiers where one row at a time is selected, and a bar with a previous
  link, a secondary way on whose address the host page may give, "or", and
  two primary ways on that wait for the selected row: one opens its file,
  one closes it.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_step_bar"
    title "Choose a dossier"

    component :table do
      fields [:name, :owner]
      read_action :read
      row_actions [:close]
      select_row true
    end

    step_bar do
      separator "or"
      previous "Previous: Choose a template", href: "/dossiers/new", live: :navigate
      step_action :blank, label: "Start blank", href: "/dossiers/new/details", page: :blank

      step_action :open do
        label "Open the file"
        variant :primary
        selection :table
        href_field :file_url
      end

      step_action :close do
        label "Close selected"
        variant :primary
        selection :table
        run :close
      end
    end
  end
end
