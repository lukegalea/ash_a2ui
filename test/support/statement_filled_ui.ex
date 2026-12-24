defmodule AshA2ui.Test.StatementFilledUI do
  @moduledoc """
  Standalone UI fixture for a save bar whose `then` choice is chosen per
  record (admin catalog 3.105): a statement is marked reviewed (`:review`)
  while its review is open, and a statement a template filled is finished
  instead (`:finish_filled`) while it is open.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Statement
    surface_id "statement_filled"

    context :statement do
      resource AshA2ui.Test.Statement
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :statement
      fields [:title, :amount_text]

      editable do
        fields [:title]
        update_action :correct
      end
    end

    field :title do
      review :title_review
    end

    field :amount_text do
      label "Amount"
      review :amount_review
    end

    save_bar do
      context :statement
      message "You have unsaved changes"
      status "%{count} to check"

      confirm do
        title "Save with %{count} values unchecked?"
        save_label "Save progress"
        then_label "Save and finish"
        then_action :review
        then_visible :review_open
        then_action_when filled_open: :finish_filled
        then_saved_message "Saved and finished."
      end
    end
  end
end
