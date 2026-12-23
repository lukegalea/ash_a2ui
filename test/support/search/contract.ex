defmodule AshA2ui.Test.Search.Contract do
  @moduledoc """
  Fixture: a contract of an organization (the tenant), named by its title or by whom it is
  with. The same tender number is on several. Its table is shared, so that a task reads it.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Search.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  multitenancy do
    strategy :attribute
    attribute :organization
  end

  attributes do
    uuid_primary_key :id

    attribute :organization, :string, public?: true, allow_nil?: false
    attribute :tender, :string, public?: true, allow_nil?: false
    attribute :title, :string, public?: true
    attribute :supplier, :string, public?: true
  end

  actions do
    defaults [:read, create: :*]
  end

  calculations do
    calculate :with_supplier, :string, expr(title <> ", " <> supplier), public?: true
  end

  policies do
    policy always() do
      authorize_if expr(organization == ^actor(:organization))
    end
  end

  field_policies do
    field_policy [:supplier, :with_supplier] do
      authorize_if actor_attribute_equals(:admin?, true)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end
