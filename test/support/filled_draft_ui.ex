defmodule AshA2ui.Test.FilledDraftUI do
  @moduledoc """
  Standalone UI fixture for a document pane that opens by default on some
  records (`shown_when`, admin catalog 3.94): a draft's detail card beside
  its document, open on a draft whose values were filled into it.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.FilledDraft
    surface_id "filled_draft"

    context :draft do
      resource AshA2ui.Test.FilledDraft
      option_label :title
      picker false
    end

    component :detail, :draft do
      section "Draft"
      context :draft
      fields [:title, :filled]
    end

    document_pane :document do
      context :draft
      source :document
      shown_when :filled
    end
  end
end
