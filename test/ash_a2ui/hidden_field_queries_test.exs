defmodule AshA2ui.HiddenFieldQueriesTest.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.HiddenFieldQueriesTest.Account
    resource AshA2ui.HiddenFieldQueriesTest.Deal
  end
end

defmodule AshA2ui.HiddenFieldQueriesTest.Account do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.HiddenFieldQueriesTest.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true, allow_nil?: false
    attribute :tier, :string, public?: true
    attribute :secret?, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]
  end

  policies do
    policy action_type(:read) do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(secret? == false)
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :tier do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.HiddenFieldQueriesTest.Deal do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.HiddenFieldQueriesTest.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  alias AshA2ui.HiddenFieldQueriesTest.Account

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true, allow_nil?: false
    attribute :grade, :string, public?: true
    attribute :rate, :integer, public?: true
    attribute :signed_on, :date, public?: true
    attribute :owner, :string, public?: true
  end

  relationships do
    belongs_to :account, Account, public?: true
  end

  actions do
    defaults [:read, create: :*]
  end

  policies do
    policy action_type(:read) do
      authorize_if always()
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end

  field_policies do
    # Nobody but an admin, or the owner on their own rows.
    field_policy [:grade, :rate, :signed_on] do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(owner == ^actor(:name))
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.HiddenFieldQueriesTest.DealsUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.HiddenFieldQueriesTest.Deal
    surface_id "hidden_field_deals"
    title "Deals"

    query :default do
      search_fields [:grade, [:account, :name]]
      filters [:rate]
      range_filters [:rate]
      path_filters tier: [:account, :tier], account: [:account, :name], mark: :grade
      facet_counts [:mark, :tier, :account]
      sortable [:name, :rate]
      default_sort name: :asc

      preset :tens do
        filter rate: 10
      end
    end

    component :table do
      fields [:name, :grade, :rate]
      read_action :read
      query :default
    end
  end
end

defmodule AshA2ui.HiddenFieldQueriesTest.OneWorld do
  @moduledoc false
  # A world that has every account, so that only the policies hide one.
  @behaviour AshA2ui.World.Provider

  require Ash.Query

  @impl true
  def parse(_ref), do: {:ok, :one}
  @impl true
  def label(_world), do: "One"
  @impl true
  def live?(_world), do: false
  @impl true
  def prepare_query(query, _world), do: Ash.Query.filter(query, not is_nil(id))
  @impl true
  def read_options(_world, _opts), do: []
  @impl true
  def action_context(_world, _opts), do: %{shared: %{one: true}}
end

defmodule AshA2ui.HiddenFieldQueriesTest do
  @moduledoc """
  A field a reader sees as "Hidden" says nothing through a query either: the
  rows a filter finds, the order of a sort and the options of a picker are
  what they would be if the field were empty.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Calendar
  alias AshA2ui.ContextRunner
  alias AshA2ui.HiddenFieldQueriesTest.Account
  alias AshA2ui.HiddenFieldQueriesTest.Deal
  alias AshA2ui.HiddenFieldQueriesTest.DealsUI
  alias AshA2ui.HiddenFieldQueriesTest.OneWorld
  alias AshA2ui.OptionReads
  alias AshA2ui.QueryRunner
  alias AshA2ui.ResolvedView
  alias AshA2ui.World

  @reader %{role: :reader, name: "nobody"}
  @owner %{role: :reader, name: "ann"}
  @admin %{role: :admin, name: "root"}

  setup do
    gold = create!(Account, %{name: "Acme", tier: "gold"})
    shut = create!(Account, %{name: "Shadow", tier: "iron", secret?: true})
    twin = create!(Account, %{name: "Acme", tier: "tin", secret?: true})

    for {name, grade, rate, day, owner, account} <- [
          {"a", "high", 30, ~D[2026-03-01], "ann", gold},
          {"b", "low", 10, ~D[2026-03-02], "bob", gold},
          {"c", "mid", 20, ~D[2026-04-01], "bob", shut},
          {"d", "none", 40, ~D[2026-05-01], "bob", twin}
        ] do
      create!(Deal, %{
        name: name,
        grade: grade,
        rate: rate,
        signed_on: day,
        owner: owner,
        account_id: account.id
      })
    end

    :ok
  end

  defp create!(resource, attrs), do: Ash.create!(resource, attrs, authorize?: false)

  defp run!(query, actor, opts \\ []) do
    view = ResolvedView.resolve(DealsUI)
    {:ok, params} = QueryRunner.parse(view, %{"query" => query})
    {:ok, rows, state} = QueryRunner.run(view, params, [actor: actor] ++ opts)
    {Enum.map(rows, & &1.name), state}
  end

  defp names(query, actor, opts \\ []), do: query |> run!(actor, opts) |> elem(0)

  test "a filter on a hidden field finds nothing, and counts nothing" do
    query = %{"filters" => %{"rate" => "10"}}

    assert {["b"], %{"totalCount" => 1}} = run!(query, @admin)
    assert {[], %{"totalCount" => 0}} = run!(query, @reader)
  end

  test "a range on a hidden field finds nothing" do
    for range <- [%{"from" => "15", "to" => ""}, %{"from" => "", "to" => "15"}] do
      query = %{"ranges" => %{"rate" => range}}
      assert names(query, @admin) != []
      assert names(query, @reader) == []
    end
  end

  test "a search does not read a hidden field" do
    assert names(%{"search" => "hig"}, @admin) == ["a"]
    assert names(%{"search" => "hig"}, @reader) == []
  end

  test "a sort on a hidden field does not give its order" do
    up = %{"sort" => %{"field" => "rate", "dir" => "asc"}}
    down = %{"sort" => %{"field" => "rate", "dir" => "desc"}}

    assert names(up, @admin) == ["b", "c", "a", "d"]
    assert names(down, @admin) == ["d", "a", "c", "b"]

    # Every value is the same to this reader, so both fall to the primary key.
    assert names(up, @reader) == names(down, @reader)
  end

  test "a preset on a hidden field finds nothing" do
    assert names(%{"preset" => "tens"}, @admin) == ["b"]
    assert names(%{"preset" => "tens"}, @reader) == []
  end

  test "a policy that shows some rows' values lets those rows be found" do
    assert names(%{"ranges" => %{"rate" => %{"from" => "1", "to" => ""}}}, @owner) == ["a"]
    assert names(%{"filters" => %{"rate" => "10"}}, @owner) == []
    assert names(%{"search" => "hig"}, @owner) == ["a"]
  end

  test "a path filter follows the related resource's policies" do
    tier = %{"filters" => %{"tier" => "gold"}}
    assert names(tier, @admin) == ["a", "b"]
    assert names(tier, @reader) == []

    # An account the reader may not read is not there to be found by.
    shadow = %{"filters" => %{"account" => "Shadow"}}
    assert names(shadow, @admin) == ["c"]
    assert names(shadow, @reader) == []
    assert names(%{"search" => "shad"}, @reader) == []
    assert names(%{"search" => "acm"}, @reader) == ["a", "b"]
  end

  test "nor does one in a world" do
    opts = [world: %World{ref: "one", provider: OneWorld, value: :one, label: "One"}]
    tier = %{"filters" => %{"tier" => "gold"}}
    shadow = %{"filters" => %{"account" => "Shadow"}}

    assert names(tier, @admin, opts) == ["a", "b"]
    assert names(tier, @reader, opts) == []
    assert names(shadow, @admin, opts) == ["c"]
    assert names(shadow, @reader, opts) == []
    assert names(%{"search" => "acm"}, @reader, opts) == ["a", "b"]

    {_rows, state} = run!(%{}, @reader, opts)
    assert state["options"]["tier"] == []
    assert Enum.map(state["options"]["account"], & &1["label"]) == ["Acme"]
  end

  test "a path filter offers no hidden value as an option" do
    {_rows, admin} = run!(%{}, @admin)
    {_rows, reader} = run!(%{}, @reader)

    assert inspect(admin["options"]) =~ "gold"
    refute inspect(reader["options"]) =~ "gold"
    refute inspect(reader["options"]) =~ "Shadow"
    assert inspect(reader["options"]) =~ "Acme"
  end

  test "the counts beside the options do not say it either" do
    assert %{"mark" => %{"high" => 1, "low" => 1, "mid" => 1}, "tier" => %{"gold" => 2}} =
             facets(@admin)

    assert %{"mark" => %{"high" => 1} = own} = facets(@owner)
    assert map_size(own) == 1

    # Two of the three deals with an "Acme": the third is another account of
    # that name, which the reader may not read.
    assert facets(@admin)["account"] == %{"Acme" => 3, "Shadow" => 1}
    assert facets(@reader) == %{"mark" => %{}, "tier" => %{}, "account" => %{"Acme" => 2}}
  end

  defp facets(actor), do: %{} |> run!(actor) |> elem(1) |> Map.fetch!("facets")

  test "a calendar window does not place a row by a hidden date" do
    config = %{
      date_field: :signed_on,
      end_date_field: nil,
      start_kind: :date,
      end_kind: nil
    }

    in_march = fn actor ->
      Deal
      |> Ash.Query.for_read(:read, %{}, actor: actor)
      |> Calendar.filter(config, {~D[2026-03-01], ~D[2026-03-31]})
      |> Ash.read!()
      |> Enum.map(& &1.name)
      |> Enum.sort()
    end

    assert in_march.(@admin) == ["a", "b"]
    assert in_march.(@owner) == ["a"]
    assert in_march.(@reader) == []
  end

  test "a scope on a hidden field has no rows" do
    scoped = fn actor ->
      Deal
      |> Ash.Query.for_read(:read, %{}, actor: actor)
      |> ContextRunner.apply_scope(grade: "low")
      |> Ash.read!()
      |> Enum.map(& &1.name)
    end

    assert scoped.(@admin) == ["b"]
    assert scoped.(@reader) == []
  end

  test "an option search does not read a hidden field" do
    source = %{
      destination: Deal,
      read_action: :read,
      search_fields: [:grade],
      option_label: :name,
      option_value: :id,
      option_sort: :name,
      option_limit: 10
    }

    assert {:ok, [%{"label" => "a"}]} = OptionReads.search(source, "hig", actor: @admin)
    assert {:ok, []} = OptionReads.search(source, "hig", actor: @reader)
  end
end
