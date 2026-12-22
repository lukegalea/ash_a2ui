defmodule AshA2ui.Test.StatementDraftUI do
  @moduledoc """
  Standalone UI fixture for a record a person is still drafting (admin
  catalog 3.93): a statement's title, edited on its detail card and saved by
  a save bar that stays on the statement while it is `drafting` (saved, with
  Save disabled, until something changes) and asks before the page is left
  with changes it holds.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Statement
    surface_id "statement_draft"

    context :statement do
      resource AshA2ui.Test.Statement
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :statement
      fields [:title, :kind]

      editable do
        fields [:title, :kind]
        update_action :correct
      end
    end

    save_bar do
      context :statement
      message "You have unsaved changes"
      message_saved "All changes saved"
      show_always :drafting

      leave_guard do
        title "Leave without saving?"
        body "Your changes to this statement will be lost."
      end
    end
  end
end
