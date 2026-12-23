defmodule AshA2ui.Test.SignedValue do
  @moduledoc """
  Fixture: requests that were decided, one way or the other, or not yet.
  Which way is for admins where the request is `sealed_way`.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :dated, :boolean, public?: true
    attribute :decided_by, :string, public?: true
    attribute :decided_by_mark, :string, public?: true
    attribute :decided_by_evidence, :string, public?: true
    attribute :confirmed, :boolean, public?: true
    attribute :sealed_way, :boolean, public?: true
  end

  calculations do
    calculate :sealed_for, :boolean, expr(sealed_way), public?: true
  end

  aggregates do
    exists :repeated, AshA2ui.Test.SignedValue do
      public? true
      filter expr(name == parent(name))
    end
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :sealed_way do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.SignedValuesUI do
  @moduledoc "Fixture surface: yeses and noes, and the words that a host has for a mark."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.SignedValue
    surface_id "signed_values"

    context :request do
      resource AshA2ui.Test.SignedValue
      option_label :name
      picker false
    end

    field :dated do
      sign :yes_no
    end

    field :decided_by do
      sign {:calc, :confirmed}
      mark {:calc, :decided_by_mark}

      mark_words admitted: [yes: "Confirmed", no: "Rejected"],
                 proposed: "Rule",
                 unknown: "No decision yet"
    end

    field :name do
      sign {:calc, :sealed_for}
      evidence {:calc, :decided_by_evidence}
      mark_words accepted: "On file", unverified: "Read by nobody"
    end

    component :table do
      fields [:name, :dated, :decided_by]

      row_layout do
        title :decided_by
        meta [:name, :dated]
      end
    end

    component :detail, :facts do
      context :request
      fields [:name, :dated, :decided_by]
    end
  end
end
