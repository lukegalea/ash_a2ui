defmodule AshA2ui.Test.PartsTree do
  @moduledoc false

  # A tree whose answers the test chooses: through the actor (functions of the
  # arguments), or through an agent of this name that holds what is below each id
  # (`nil` for the top), which the LiveView tests start. Without either, two parts.
  @behaviour AshA2ui.Tree.Source
  @behaviour AshA2ui.World.Source

  use Agent

  def start_link(below), do: Agent.start_link(fn -> below end, name: __MODULE__)
  def put(id, entries), do: Agent.update(__MODULE__, &Map.put(&1, id, entries))

  @impl AshA2ui.World.Source
  def worlds?, do: true

  @impl AshA2ui.Tree.Source
  def roots(opts) do
    case opts[:actor] do
      %{roots: roots} -> roots.(opts)
      _none -> below(nil, [entry("engine"), entry("hull", %{selectable: false})])
    end
  end

  @impl AshA2ui.Tree.Source
  def children(node, opts) do
    case opts[:actor] do
      %{children: children} -> children.(node, opts)
      _none -> below(node.id, [])
    end
  end

  defp below(id, default) do
    if Process.whereis(__MODULE__),
      do: Agent.get(__MODULE__, &Map.get(&1, id, [])),
      else: default
  end

  def entry(id, more \\ %{}),
    do: Map.merge(%{id: id, label: String.capitalize(id), selectable: true}, more)
end

defmodule AshA2ui.Test.UntoldTree do
  @moduledoc false

  alias AshA2ui.Test.PartsTree

  # A source that was written before there were worlds.
  @behaviour AshA2ui.Tree.Source

  @impl true
  def roots(_opts), do: [PartsTree.entry("live")]
  @impl true
  def children(_node, _opts), do: []
end

defmodule AshA2ui.Test.Part do
  @moduledoc false
  # Not private to a process: a LiveView reads it too.
  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  attributes do
    attribute :id, :string, primary_key?: true, allow_nil?: false, public?: true
    attribute :name, :string, public?: true
  end

  actions do
    defaults [:read, create: [:id, :name]]
  end
end

defmodule AshA2ui.Test.PartsTreeUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "parts_tree"

    context :part do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    component :tree, :parts do
      label "Parts"
      source AshA2ui.Test.PartsTree
      context :part
    end

    component :detail, :part_card do
      context :part
      fields [:name]
    end
  end
end

defmodule AshA2ui.Test.PartsTreeLayoutUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "parts_tree_layout"

    context :part do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    component :tree, :parts do
      source AshA2ui.Test.PartsTree
      context :part
    end

    component :tree, :untold do
      source AshA2ui.Test.UntoldTree
      context :part
    end

    component :detail, :part_card do
      context :part
      fields [:name]
    end

    layout :work do
      column :tree do
        components [:parts]
      end

      column :card do
        components [:part_card]
        expanded true
      end
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.PartsTreeLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.PartsTreeUI,
      deep_link: true,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["parts"]],
      refresh_debounce_ms: 5
  end

  defmodule AshA2ui.Test.PartsTreeBesideLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.MinimalUI,
      surfaces: [tree: [ui: AshA2ui.Test.PartsTreeUI]],
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["parts"]],
      refresh_debounce_ms: 5
  end
end
