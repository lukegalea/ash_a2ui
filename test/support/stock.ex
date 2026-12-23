defmodule AshA2ui.Test.Stock do
  @moduledoc """
  Fixture: reads that fail when a test says so (`AshA2ui.ReadErrors`). `fail(:late, {:error, error})` lets the
  read action `:late` return that error, `{:raise, error}` raise it, `{:exit, reason}` exit, until `recover/0`.
  """

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.Stock.Item
  end

  def fail(action, how), do: Agent.update(agent(), &Map.put(&1, action, how))
  def recover, do: Agent.update(agent(), fn _failures -> %{} end)
  def failure(action), do: Agent.get(agent(), &Map.get(&1, action))

  defp agent do
    case Agent.start(fn -> %{} end, name: __MODULE__) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end
end

defmodule AshA2ui.Test.Stock.Failing do
  @moduledoc false

  use Ash.Resource.Preparation

  alias AshA2ui.Test.Stock

  @impl true
  def prepare(query, _opts, _context) do
    Ash.Query.before_action(query, fn query ->
      case Stock.failure(query.action.name) do
        nil -> query
        {:error, error} -> Ash.Query.add_error(query, error)
        {:raise, error} -> raise error
        {:exit, reason} -> exit(reason)
      end
    end)
  end
end

defmodule AshA2ui.Test.Stock.Item do
  @moduledoc false

  use Ash.Resource,
    domain: AshA2ui.Test.Stock,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :shelf, :string, public?: true
    attribute :week, :string, public?: true
    attribute :checked, :boolean, public?: true, default: false

    attribute :state, :atom,
      public?: true,
      default: :open,
      constraints: [one_of: [:open, :sold]]
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    read :late
    read :listed

    update :sell do
      accept []
      change set_attribute(:state, :sold)
    end
  end

  preparations do
    prepare AshA2ui.Test.Stock.Failing
  end

  policies do
    policy action(:late) do
      forbid_if actor_attribute_equals(:role, :visitor)
      authorize_if always()
    end

    policy always() do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.Stock.OneUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Stock.Item
    surface_id "stock_one"

    query :items do
      search_fields [:name]
      default_sort name: :asc
      page_size 2
      empty_state title: "Nothing in stock", message: "Items arrive on Monday.", icon: :inbox
      no_results_state title: "No matches", clear_action: "Clear"
    end

    component :table do
      fields [:name, :state]
      read_action :late
      query :items
      row_actions [:sell]

      export do
        filename "stock.csv"
      end
    end
  end
end

defmodule AshA2ui.Test.Stock.ManyUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Stock.Item
    surface_id "stock_many"

    query :items do
      default_sort name: :asc
    end

    component :table, :listed do
      fields [:name, :state]
      read_action :listed
      query :items
      row_actions [:sell]
    end

    component :table, :late do
      fields [:name]
      read_action :late
      hide_when_empty true
    end

    component :table, :checks do
      fields [:name]
      read_action :late
      query :items
      bulk_actions [:sell]
    end

    component :table, :matrix do
      display :matrix
      fields [:shelf, :week, :checked]
      read_action :late
      row_field :shelf
      column_field :week
      cell_field :checked
    end
  end
end

defmodule AshA2ui.Test.Stock.BoardUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Stock.Item
    surface_id "stock_board"

    component :table, :board do
      fields [:name, :state]
      display :board
      read_action :late

      row_layout do
        title :name
      end

      sections do
        scope_by :state
        values [:open, :sold]
      end
    end
  end
end
