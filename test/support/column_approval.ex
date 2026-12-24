defmodule AshA2ui.Test.ColumnApproval do
  @moduledoc """
  Fixture resource for a column's detail line that takes a value (admin
  catalog 3.102): a document going round for approval, whose title cell
  says how far it has got ("1 of 2 approved") under the title.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false

    attribute :stage, :atom,
      public?: true,
      constraints: [one_of: [:draft, :circulating, :approved]],
      default: :draft

    attribute :approvals, :string, public?: true
    attribute :approved_on, :date, public?: true
  end

  actions do
    defaults [:read, create: :*]
  end

  a2ui do
    surface_id "column_approvals"

    component :table do
      fields [:title, :stage, :approvals, :approved_on]
      read_action :read

      column :title do
        detail :stage
        detail_value :approvals
        detail_date :approved_on
        detail_text circulating: "{value} approved", approved: "Approved {date}"
      end
    end
  end
end
