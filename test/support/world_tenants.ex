defmodule AshA2ui.Test.WorldTenants do
  @moduledoc """
  A world provider whose worlds are tenants: `in:plan` is read and written in the
  tenant `plan`. The other references are ways such a provider can go wrong.
  """

  @behaviour AshA2ui.World.Provider

  alias AshA2ui.Test.WorldTenants.{Entry, Ledger}

  @doc "Forgets every record of the fixtures, in the tenants the tests use."
  def clear do
    for resource <- [Entry, Ledger],
        tenant <- ["live", "plan"],
        record <- rows(resource, tenant),
        do: Ash.destroy!(record, tenant: tenant)

    :ok
  end

  def rows(resource, tenant), do: Ash.read!(resource, tenant: tenant)

  @doc "The world is gone once the next action of this process has run."
  def end_after_next_action, do: Process.put(__MODULE__, :ends)

  def ran, do: if(Process.get(__MODULE__) == :ends, do: Process.put(__MODULE__, :gone))

  @impl true
  def parse("in:" <> tenant), do: {:ok, {:in, tenant}}
  def parse(ref), do: {:ok, ref}

  # Texts that say nothing: the last is no text at all.
  @impl true
  def label("blank label"), do: " \n\t "
  def label("unseen label"), do: "​⁠"
  def label("broken label"), do: <<"Plan", 255>>
  def label(world), do: inspect(world)

  @impl true
  def live?(_world), do: false

  @impl true
  def prepare_query(query, world) do
    if Process.get(__MODULE__) == :gone, do: raise("the secret reason")
    prepared(query, world)
  end

  defp prepared(query, "query tenant"), do: Ash.Query.set_tenant(query, "plan")
  defp prepared(query, "query instant"), do: Ash.Query.as_of(query, ~U[2026-01-01 00:00:00Z])
  defp prepared(query, "query error"), do: Ash.Query.filter_input(query, %{nothing: 1})
  defp prepared(query, _world), do: query

  @impl true
  def read_options({:in, tenant}, opts) do
    if pid = Process.whereis(:world_test), do: send(pid, {:read_options, opts[:actor]})
    [tenant: tenant]
  end

  def read_options("no tenant", _opts), do: [tenant: nil]
  def read_options("a load", _opts), do: [load: [:title]]
  def read_options("odd context", _opts), do: [context: [:a]]
  def read_options("odd instant", _opts), do: [as_of: "yesterday"]
  def read_options(_world, _opts), do: []

  @impl true
  def action_context(_world, opts), do: %{shared: %{told: opts[:tenant]}}
end

defmodule AshA2ui.Test.WorldTenants.Ledger do
  @moduledoc false

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  alias AshA2ui.Test.WorldTenants

  multitenancy do
    strategy :context
    global? true
  end

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :title, :string, public?: true
  end

  relationships do
    has_many :entries, AshA2ui.Test.WorldTenants.Entry, public?: true
  end

  changes do
    change after_action(fn _changeset, record, _context ->
             WorldTenants.ran()
             {:ok, record}
           end),
           on: [:create, :update, :destroy]
  end

  aggregates do
    count :entry_count, :entries, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    action :recount, :map do
      argument :record_id, :uuid

      run fn input, context ->
        send(self(), {:recounted, input.tenant, context.tenant, input.context[:told]})
        WorldTenants.ran()
        {:ok, %{}}
      end
    end
  end
end

defmodule AshA2ui.Test.WorldTenants.Entry do
  @moduledoc false

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  multitenancy do
    strategy :context
    global? true
  end

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :text, :string, public?: true
  end

  relationships do
    belongs_to :ledger, AshA2ui.Test.WorldTenants.Ledger, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end
end

defmodule AshA2ui.Test.WorldTenants.Delegate do
  @moduledoc "A `via` and a log that know worlds, and say which tenant they were told."

  @behaviour AshA2ui.World.Source
  @behaviour AshA2ui.LogTail.Source

  @impl AshA2ui.World.Source
  def worlds?, do: true

  @impl AshA2ui.LogTail.Source
  def tail(_context, opts),
    do: {:ok, %{lines: [%{text: "tenant #{opts[:tenant]}"}], cursor: nil}}

  @impl AshA2ui.LogTail.Source
  def topic(_context, _opts), do: nil

  def rename(context) do
    send(self(), {:delegated, context.tenant, context.action_context})
    :ok
  end
end

defmodule AshA2ui.Test.WorldTenants.UnsureSource do
  @moduledoc "A source that cannot say whether it knows worlds."

  @behaviour AshA2ui.World.Source
  @behaviour AshA2ui.LogTail.Source

  @impl AshA2ui.World.Source
  def worlds?, do: raise("no answer")

  @impl AshA2ui.LogTail.Source
  def tail(_context, _opts), do: {:ok, %{lines: [%{text: "Live line"}], cursor: nil}}

  @impl AshA2ui.LogTail.Source
  def topic(_context, _opts), do: nil
end

defmodule AshA2ui.Test.WorldLedgersUI do
  @moduledoc "Records that are in a world by their tenant."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WorldTenants.Ledger
    surface_id "world_ledgers"

    action :update do
      via {AshA2ui.Test.WorldTenants.Delegate, :rename, []}
    end

    component :table do
      fields [:title, :entry_count]
      row_actions [:destroy, :recount, :update]
    end

    component :form do
      fields [:title]
      create_action :create
      update_action :update
    end

    component :log_tail, :log do
      source AshA2ui.Test.WorldTenants.Delegate
    end

    component :log_tail, :unsure do
      source AshA2ui.Test.WorldTenants.UnsureSource
    end
  end
end

defmodule AshA2ui.Test.WorldEntriesUI do
  @moduledoc "Records found and shown by another's, in a world that is a tenant."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WorldTenants.Entry
    surface_id "world_entries"

    query :entries do
      search_fields [[:ledger, :title]]
      path_filters ledger: [:ledger, :title]
      facet_counts [:ledger]
      page_size 10
    end

    field :ledger_title do
      source [:ledger, :title]
    end

    component :table, :entries do
      fields [:text, :ledger_title]
      query :entries
    end
  end
end
