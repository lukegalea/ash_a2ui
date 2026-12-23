defmodule AshA2ui.Test.MeteredBudget do
  @moduledoc """
  Fixture: what was spent of a budget. A reader who is no admin does not see a
  `margin`, nor the `spent` and the `budget` of a `sealed` one, and `ceiling`
  and `margin_tone` are computed from the margin.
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
    attribute :spent, :decimal, public?: true
    attribute :budget, :decimal, public?: true
    attribute :uncapped, :boolean, public?: true
    attribute :budget_tone, :string, public?: true
    attribute :hours, :integer, public?: true
    attribute :share, :float, public?: true
    attribute :margin, :integer, public?: true
    attribute :anything, :term, public?: true
    attribute :sealed, :boolean, public?: true, default: false
    attribute :secret, :integer
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  calculations do
    calculate :ceiling, :integer, expr(margin * 2), public?: true
    calculate :open, :boolean, expr(margin > 50), public?: true

    calculate :margin_tone, :string, expr(if(margin > 50, do: "success", else: "warning")),
      public?: true
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :margin do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy [:spent, :budget] do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(sealed == false)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.MeteredBudgetUI do
  @moduledoc "Fixture surface: values against their limits, in a table, on a card and in a panel."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MeteredBudget
    surface_id "metered_budget"

    field :spent do
      meter maximum: {:calc, :budget},
            unlimited: {:calc, :uncapped},
            tone: {:calc, :budget_tone}
    end

    field :hours do
      meter maximum: {:calc, :ceiling}, tone: {:calc, :margin_tone}
    end

    field :share do
      meter maximum: {:calc, :anything}, unlimited: {:calc, :open}, tone: :info
    end

    context :budget do
      resource AshA2ui.Test.MeteredBudget
      picker false
    end

    component :table do
      fields [:name, :spent, :hours, :share]
    end

    component :detail, :facts do
      context :budget
      fields [:name, :spent]
      hide_empty [:spent]

      editable do
        fields [:spent]
        update_action :update
      end
    end

    component :form do
      fields [:name, :spent]
    end

    save_bar do
      context :budget
    end
  end
end
