defmodule AshA2ui.Test.Bill do
  @moduledoc """
  Fixture resource for a record choice on an editable detail card (admin
  catalog 3.96): a bill whose payee (a `belongs_to`, edited as its source
  attribute `:payee_id`) and approver (an argument of `:correct` that the
  action passes to the `:approver` relationship) a person picks in place.
  `:correct` requires a payee.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false
  end

  relationships do
    belongs_to :payee, AshA2ui.Test.Payee do
      public? true
      attribute_writable? true
    end

    belongs_to :approver, AshA2ui.Test.Payee do
      public? true
      attribute_writable? true
    end
  end

  actions do
    defaults [:read, create: :*]

    update :correct do
      accept [:title, :payee_id]
      require_atomic? false

      argument :approver, :uuid

      change manage_relationship(:approver, type: :append_and_remove)

      validate present(:payee_id)
    end
  end

  calculations do
    calculate :payee_name, :string, expr(payee.name), public?: true
    calculate :approver_name, :string, expr(approver.name), public?: true
  end
end
