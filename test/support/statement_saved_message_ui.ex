defmodule AshA2ui.Test.StatementSavedMessageUI do
  @moduledoc """
  Standalone UI fixture for a save bar whose message after a save is chosen
  by its record as saved (admin catalog 3.98): a statement's title and
  amount on one card and its kind on another, a second statement (`:other`)
  on a card of its own, and a bar on the first statement that says the
  statement needs approval, or has no amount, when the save left it so.
  Its `confirm` declares no `then_saved_message`, so a `then` choice is
  worded by the same pairs.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Statement
    surface_id "statement_saved_message"

    context :statement do
      resource AshA2ui.Test.Statement
      option_label :title
      picker false
    end

    context :other do
      resource AshA2ui.Test.Statement
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :statement
      fields [:title, :amount_text]

      editable do
        fields [:title, :amount_text]
        update_action :correct
      end
    end

    component :detail, :kind_card do
      context :statement
      fields [:kind]

      editable do
        fields [:kind]
        update_action :correct
      end
    end

    component :detail, :other_facts do
      context :other
      fields [:title, :amount_text]

      editable do
        fields [:title, :amount_text]
        update_action :correct
      end
    end

    field :amount_text do
      label "Amount"
      edit :amount
    end

    save_bar do
      context :statement
      message "You have unsaved changes"
      saved_message "Statement saved."

      saved_message_when needs_approval: "Statement saved. It now needs approval.",
                         unpriced: "Statement saved. It has no amount yet."

      confirm do
        title "Save and finish?"
        then_label "Save and finish"
        then_action :review
      end
    end
  end
end
