defmodule AshA2ui.Test.JobGraph do
  @moduledoc false

  # A graph whose answer the test chooses: through the actor (a function of the
  # arguments), or through an agent of this name, which the LiveView tests start. Without
  # either, a few jobs of a system.
  @behaviour AshA2ui.Graph.Source
  @behaviour AshA2ui.World.Source

  use Agent

  def start_link(answer), do: Agent.start_link(fn -> answer end, name: __MODULE__)
  def put(answer), do: Agent.update(__MODULE__, fn _answer -> answer end)

  @impl AshA2ui.World.Source
  def worlds?, do: true

  @impl AshA2ui.Graph.Source
  def graph(context, opts) do
    cond do
      is_map(opts[:actor]) && opts[:actor][:graph] -> opts[:actor][:graph].(context, opts)
      Process.whereis(__MODULE__) -> Agent.get(__MODULE__, & &1)
      true -> {:ok, jobs()}
    end
  end

  def node(id, more \\ %{}), do: Map.merge(%{id: id, label: String.capitalize(id)}, more)

  def edge(from, to, more \\ %{}),
    do: Map.merge(%{from: from, to: to, kind: :feeds, observed: true}, more)

  def jobs do
    %{
      nodes: [
        node("billing", %{kind: :system}),
        node("load", %{kind: :job, tone: :success, assurance: 4, href: "/jobs/load"}),
        node("report", %{kind: :job, tone: :danger}),
        node("ledger", %{kind: :table, unresolved: true})
      ],
      edges: [
        edge("billing", "load", %{kind: :contains, observed: false}),
        edge("billing", "report", %{kind: :contains, observed: false}),
        edge("load", "report"),
        edge("load", "ledger", %{observed: false, label: "Writes to"}),
        edge("archive", "report", %{observed: false})
      ]
    }
  end
end

defmodule AshA2ui.Test.UntoldGraph do
  @moduledoc false

  alias AshA2ui.Test.JobGraph

  # A source that was written before there were worlds.
  @behaviour AshA2ui.Graph.Source

  @impl true
  def graph(_context, _opts), do: {:ok, JobGraph.jobs()}
end

defmodule AshA2ui.Test.JobGraphUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "job_graph"

    context :job do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    component :graph, :lineage do
      label "What feeds what"
      source AshA2ui.Test.JobGraph
      context :job
    end
  end
end

# In a layout's column, beside one that knows no worlds.
defmodule AshA2ui.Test.JobGraphLayoutUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "job_graph_layout"

    context :job do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    component :graph, :lineage do
      source AshA2ui.Test.JobGraph
      context :job
    end

    component :graph, :untold do
      source AshA2ui.Test.UntoldGraph
      context :job
    end

    component :detail, :job_card do
      context :job
      fields [:name]
    end

    layout :work do
      column :graph do
        components [:lineage]
      end

      column :card do
        components [:job_card]
        expanded true
      end
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.JobGraphLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.JobGraphUI,
      deep_link: true,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["job_graph"]],
      refresh_debounce_ms: 5
  end
end
