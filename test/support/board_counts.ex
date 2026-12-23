defmodule AshA2ui.Test.CountedTask do
  @moduledoc """
  Fixture of a board whose totals come from a `counts_source`: a task in an
  organisation (the tenant), read by its owner (by anyone without one), with a stage, a role and a
  topic per (stage, role). In shared ETS, so a test's LiveView reads it too.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Ash.Notifier.PubSub]

  ets do
    private? false
  end

  multitenancy do
    strategy :attribute
    attribute :org
    global? true
  end

  pub_sub do
    module AshA2ui.Test.CountedTask.Broadcast
    prefix "counted"
    publish_all :update, [:stage, :role], previous_values?: true
  end

  attributes do
    uuid_primary_key :id
    attribute :org, :string, public?: true
    attribute :owner_id, :string, public?: true
    attribute :name, :string, public?: true, allow_nil?: false

    attribute :stage, :atom,
      public?: true,
      constraints: [one_of: [:todo, :doing, :done]],
      default: :todo

    attribute :role, :atom,
      public?: true,
      constraints: [one_of: [:planner, :builder]],
      default: :planner
  end

  actions do
    defaults create: :*

    read :read do
      primary? true
    end

    read :unfinished do
      filter expr(stage != :done)
    end

    update :start do
      accept []
      require_atomic? false
      change set_attribute(:stage, :doing)
    end

    update :finish do
      accept []
      require_atomic? false
      change set_attribute(:stage, :done)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(is_nil(owner_id))
      authorize_if expr(owner_id == ^actor(:id))
    end

    policy action_type([:create, :update]) do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.CountedTask.Broadcast do
  @moduledoc "Sends on the test endpoint; nothing under NO_PHOENIX, which has none."

  if Code.ensure_loaded?(Phoenix.LiveView) do
    defdelegate broadcast(topic, event, payload), to: AshA2ui.Test.Endpoint
  else
    def broadcast(_topic, _event, _payload), do: :ok
  end
end

defmodule AshA2ui.Test.TaskCounts do
  @moduledoc """
  The counts of `AshA2ui.Board.Counts`'s documentation: one aggregate, one
  filtered count per cell, as the reader. A test's `answer/1` replaces what
  it returns (in the calling process only), and each call is sent to it.
  """

  @behaviour AshA2ui.Board.Counts

  @names [:c1, :c2, :c3, :c4, :c5, :c6]

  @doc "Answers the next calls in this process with `fun.(honest_counts)`."
  def answer(fun), do: Process.put(__MODULE__, fun)

  @impl true
  def counts(resource, cells, opts) do
    send(self(), {:counts, resource, cells, opts})

    case Process.get(__MODULE__) do
      nil -> count(resource, cells, opts)
      fun -> fun.(count(resource, cells, opts))
    end
  end

  defp count(resource, cells, opts) do
    read_opts = Keyword.take(opts, [:actor, :tenant, :as_of])
    named = Enum.zip(@names, cells)

    counted =
      resource
      |> Ash.Query.for_read(opts[:read_action], %{}, read_opts)
      |> Ash.aggregate!(
        for {name, cell} <- named, do: {name, :count, query: [filter: cell.filter]}
      )

    Map.new(named, fn {name, cell} -> {cell.key, Map.fetch!(counted, name)} end)
  end
end

defmodule AshA2ui.Test.CountedBoardUI do
  @moduledoc """
  A swimlaned board counted by `AshA2ui.Test.TaskCounts`, whose `:start`
  refreshes the two stages it touches and whose `:finish` refreshes all.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.CountedTask
    surface_id "counted_tasks"

    query :cell_q do
      search_fields [:name]
      filters [:owner_id]
      sortable [:name]
      default_sort name: :asc
      page_size 2
    end

    component :table, :board do
      fields [:name, :stage, :role]
      display :board
      row_actions [:start, :finish]
      query :cell_q

      row_layout do
        title :name
      end

      sections do
        scope_by :stage
        swimlanes_by :role
        counts_source AshA2ui.Test.TaskCounts
      end
    end

    action :start do
      visible_when stage: :todo
      refreshes board: [:todo, :doing]
    end

    action :finish do
      visible_when stage: :doing
    end
  end
end

defmodule AshA2ui.Test.UncountedBoardUI do
  @moduledoc "The `AshA2ui.Test.CountedBoardUI` board, each cell counted on its own."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.CountedTask
    surface_id "counted_tasks"

    query :cell_q do
      search_fields [:name]
      filters [:owner_id]
      sortable [:name]
      default_sort name: :asc
      page_size 2
    end

    component :table, :board do
      fields [:name, :stage, :role]
      display :board
      row_actions [:start, :finish]
      query :cell_q

      row_layout do
        title :name
      end

      sections do
        scope_by :stage
        swimlanes_by :role
      end
    end

    action :start do
      visible_when stage: :todo
      refreshes board: [:todo, :doing]
    end

    action :finish do
      visible_when stage: :doing
    end
  end
end

defmodule AshA2ui.Test.CountedLanesUI do
  @moduledoc """
  A board without swimlanes, counted by `AshA2ui.Test.TaskCounts` over a
  read action of its own.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.CountedTask
    surface_id "counted_lanes"

    query :lane_q do
      sortable [:name]
      default_sort name: :asc
      page_size 2
    end

    component :table, :board do
      fields [:name, :stage]
      display :board
      read_action :unfinished
      query :lane_q

      row_layout do
        title :name
      end

      sections do
        scope_by :stage
        labels todo: "To do"
        counts_source AshA2ui.Test.TaskCounts
      end
    end
  end
end
