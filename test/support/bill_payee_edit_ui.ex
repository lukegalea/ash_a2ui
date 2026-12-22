defmodule AshA2ui.Test.BillPayeeEditUI do
  @moduledoc """
  Standalone UI fixture for a record choice on an editable detail card
  (admin catalog 3.96): a bill's card shows its title, its payee and its
  approver by name. The payee is picked from the active payees, searched by
  name and city, and saved as `:payee_id`; the approver is picked from the
  same list without a search, and saved as `:correct`'s `:approver`
  argument. The save bar stays on the record and guards leaving it.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Bill
    surface_id "bill_payee_edit"

    context :bill do
      resource AshA2ui.Test.Bill
      option_label :title
      picker false
    end

    component :detail, :facts do
      context :bill
      fields [:title, :payee_name, :approver_name]

      editable do
        fields [:title, :payee_name, :approver_name]
        update_action :correct

        record_choice :payee_name do
          resource AshA2ui.Test.Payee
          read_action :active
          option_label :name
          option_search [:name, :city]
        end

        record_choice :approver_name do
          resource AshA2ui.Test.Payee
          read_action :active
          option_label :name
        end
      end
    end

    field :payee_name do
      label "Payee"
      edit :payee_id
    end

    field :approver_name do
      label "Approver"
      edit :approver
    end

    # The bar stays on the record and guards leaving it (catalog 3.93), so the
    # record choice saves through the bar a draft is edited under.
    save_bar do
      context :bill
      message "You have unsaved changes"
      message_saved "All changes saved"
      show_always true

      leave_guard do
        title "Leave without saving?"
      end
    end
  end
end
