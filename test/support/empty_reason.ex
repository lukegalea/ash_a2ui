defmodule AshA2ui.Test.Inspection do
  @moduledoc """
  Fixture: inspections that were visited, were not, or need no visit. Why there is no
  visit is for admins where it was `sealed`.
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
    attribute :visited_at, :utc_datetime, public?: true
    attribute :places, {:array, :string}, public?: true
    attribute :remote, :boolean, public?: true
    attribute :sealed, :string, public?: true
    attribute :hidden_at, :utc_datetime, public?: true
  end

  calculations do
    calculate :why_no_visit, :string, expr(if(remote, do: "Does not apply", else: nil)),
      public?: true

    calculate :why_sealed, :string, expr(sealed), public?: true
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
    field_policy [:sealed, :hidden_at] do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.InspectionsUI do
  @moduledoc "Fixture surface: values that are missing, and values that do not apply."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Inspection
    surface_id "inspections"

    context :inspection do
      resource AshA2ui.Test.Inspection
      option_label :name
      picker false
    end

    field :visited_at, do: empty_text({:calc, :why_no_visit})
    field :places, do: empty_text({:calc, :why_sealed})
    field :hidden_at, do: empty_text({:calc, :why_no_visit})
    field :name, do: empty_text("No name")

    component :table do
      fields [:name, :visited_at, :places, :hidden_at]
    end

    component :detail, :facts do
      context :inspection
      fields [:name, :visited_at, :places]
    end
  end
end
