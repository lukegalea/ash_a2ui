defmodule AshA2ui.Test.DossierMessageLinkUI do
  @moduledoc """
  Standalone UI fixture for a link inside an alert's message (admin catalog
  3.42): a declared text whose `%{link}` is the dossier's name, linking to
  its file in a new tab, beside the alert's own button link; and a declared
  text with no link.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Dossier
    surface_id "dossier_message_link"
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
        message "Filled in from the %{link} dossier."
        link_href :file_url
        link_label :owner

        message_link do
          label :name
          href :file_url
          new_tab true
        end
      end
    end

    component :detail, :plain do
      context :dossier

      alert do
        message "Check the values before you go on."
      end
    end
  end
end
