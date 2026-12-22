defmodule AshA2ui.Test.FilledAgreementUI do
  @moduledoc """
  Standalone UI fixture for the `placed` review state (admin catalog 3.93):
  an agreement's values, written into the generated document, shown beside
  it. Its fee is placed on page 2 and its name read from page 1 for
  review; a save bar counts what waits.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.FilledAgreement
    surface_id "filled_agreement"
    component_order :declared

    context :agreement do
      resource AshA2ui.Test.FilledAgreement
      option_label :name
      picker false
    end

    component :detail, :terms do
      section "Terms"
      context :agreement
      fields [:name, :fee]

      editable do
        fields [:name, :fee]
        update_action :update
      end
    end

    document_pane :agreement do
      context :agreement
      source :document
      regions :document_regions
      url_param "document"
    end

    field :name, do: review(:name_review)
    field :fee, do: review(:fee_review)

    save_bar do
      context :agreement
      message "You have unsaved changes"
      status "%{count} to check"
      status_reviewed "%{count} checked"
      show_while_waiting true
    end
  end
end
