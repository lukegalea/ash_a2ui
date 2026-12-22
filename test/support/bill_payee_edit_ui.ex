defmodule AshA2ui.Test.BillPayeeEditUI do
  @moduledoc """
  Standalone UI fixture for a record choice on an editable detail card
  (admin catalog 3.92): a bill's card shows its title, its payee and its
  approver by name. The payee is picked from the active payees, searched by
  name and city, and saved as `:payee_id`; the approver is picked from the
  same list without a search, and saved as `:correct`'s `:approver`
  argument.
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

    save_bar do
      context :bill
    end
  end
end
