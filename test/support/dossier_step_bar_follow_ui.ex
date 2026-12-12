defmodule AshA2ui.Test.DossierStepBarFollowUI do
  @moduledoc """
  Standalone UI fixture for a step bar whose emphasis follows the table's
  selection (admin catalog 3.44): "Start blank" is the primary way on while
  no dossier is selected and steps back to secondary once one is; "Open the
  file" stays out of the bar until a dossier is selected.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_step_bar_follow"
    title "Choose a dossier"

    component :table do
      fields [:name, :owner]
      read_action :read
      select_row true
    end

    step_bar do
      separator "or"

      step_action :blank do
        label "Start blank"
        href "/dossiers/new/details"
        variant :primary
        when_selected variant: :secondary, selection: :table
      end

      step_action :open do
        label "Open the file"
        variant :primary
        selection :table
        href_field :file_url
        until_selected :hidden
      end
    end
  end
end
