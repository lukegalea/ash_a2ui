defmodule AshA2ui.Test.LeaseClaim do
  @moduledoc """
  Fixture: what a source says the rent of a lease is. A reader who is no admin
  reads none that is `restricted`, and not who says one that is `anonymous`.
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
    attribute :lease_id, :uuid, public?: true
    attribute :position, :integer, public?: true, default: 0
    attribute :amount, :decimal, public?: true
    attribute :source, :string, public?: true
    attribute :said_at, :utc_datetime, public?: true
    attribute :restricted, :boolean, public?: true, default: false
    attribute :anonymous, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]
  end

  policies do
    policy action_type(:read) do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(restricted == false)
    end
  end

  field_policies do
    field_policy :source do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(anonymous == false)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.RentClaims do
  @moduledoc """
  Fixture calculation: the claims about a rent, read as the reader, with
  `:withheld` in the place of each that the reader may not read.
  """

  use Ash.Resource.Calculation

  alias AshA2ui.Test.LeaseClaim

  require Ash.Query

  @impl true
  def calculate(leases, _opts, context) do
    ids = Enum.map(leases, & &1.id)
    query = LeaseClaim |> Ash.Query.filter(lease_id in ^ids) |> Ash.Query.sort(:position)
    all = query |> Ash.Query.select([:id, :lease_id]) |> Ash.read!(authorize?: false)
    readable = Map.new(Ash.read!(query, actor: context.actor, authorize?: true), &{&1.id, &1})

    for lease <- leases do
      for %{id: id, lease_id: lease_id} <- all, lease_id == lease.id, do: claim(readable[id])
    end
  end

  defp claim(nil), do: :withheld
  defp claim(claim), do: %{value: claim.amount, source: claim.source, at: claim.said_at}
end

defmodule AshA2ui.Test.TermClaims do
  @moduledoc "Fixture calculation: a claim that is computed from a field that a policy can hide."

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:deposit]

  @impl true
  def calculate(leases, _opts, _context) do
    for lease <- leases, do: [%{value: 12, source: "Deposit of #{inspect(lease.deposit)}"}]
  end
end

defmodule AshA2ui.Test.ContestedLease do
  @moduledoc """
  Fixture: a lease whose sources may disagree about the rent. A reader who is
  no admin does not see a `deposit` nor, since they are computed from it, what
  is said of it.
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
    attribute :rent, :decimal, public?: true
    attribute :rent_evidence, :string, public?: true
    attribute :rent_disagreement, :float, public?: true
    attribute :tenant, :string, public?: true
    attribute :tenant_mark, :string, public?: true
    attribute :tenant_claims, :term, public?: true
    attribute :deposit, :integer, public?: true
    attribute :term, :integer, public?: true
    attribute :term_mark, :string, public?: true
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  calculations do
    calculate :rent_claims, {:array, :term}, AshA2ui.Test.RentClaims, public?: true

    calculate :term_claims, {:array, :term}, AshA2ui.Test.TermClaims, public?: true
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :deposit do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.ContestedLeasesUI do
  @moduledoc "Fixture surface: values with what each source says, in a table, on a card and in a panel."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ContestedLease
    surface_id "contested_leases"

    field :rent do
      evidence {:calc, :rent_evidence}
      disagreement {:calc, :rent_disagreement}
      claims {:calc, :rent_claims}
    end

    field :tenant do
      mark {:calc, :tenant_mark}
      claims {:calc, :tenant_claims}
    end

    field :term do
      mark {:calc, :term_mark}
      claims {:calc, :term_claims}
    end

    context :lease do
      resource AshA2ui.Test.ContestedLease
      picker false
    end

    component :table do
      fields [:name, :rent, :tenant, :term]
    end

    component :detail, :facts do
      context :lease
      fields [:name, :rent, :tenant]
      hide_empty [:rent, :tenant]
    end

    component :form do
      fields [:name, :rent]
      update_action :update
    end
  end
end
