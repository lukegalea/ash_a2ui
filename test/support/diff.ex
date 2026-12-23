defmodule AshA2ui.Test.PartDiff do
  @moduledoc false

  # Comparisons whose answers the test chooses: through the actor (a function of the
  # arguments), or through an agent of this name, which the LiveView tests start.
  # Without either, one part with a line of each kind.
  @behaviour AshA2ui.Diff.Source
  @behaviour AshA2ui.World.Source

  use Agent

  def start_link(answer), do: Agent.start_link(fn -> answer end, name: __MODULE__)
  def put(answer), do: Agent.update(__MODULE__, fn _answer -> answer end)

  @impl AshA2ui.World.Source
  def worlds?, do: true

  @impl AshA2ui.Diff.Source
  def load(id, opts) do
    cond do
      is_map(opts[:actor]) && opts[:actor][:load] -> opts[:actor][:load].(id, opts)
      Process.whereis(__MODULE__) -> Agent.get(__MODULE__, & &1)
      true -> {:ok, diff([hunk(lines())])}
    end
  end

  def lines do
    [
      %{kind: :context, left: "pressure: 4 bar", right: "pressure: 4 bar"},
      %{kind: :removed, left: "owner: Ana"},
      %{kind: :added, right: "owner: Ben", receipt: "owner-of-engine"},
      %{kind: :unknown, left: "serial: 22", right: nil}
    ]
  end

  def hunk(lines, header \\ "Engine"), do: %{header: header, lines: lines}

  def diff(hunks, more \\ %{}) do
    Map.merge(
      %{
        title: "Engine",
        left: %{label: "Before", href: "/parts/engine?version=1"},
        right: %{label: "After", href: nil},
        hunks: hunks,
        fingerprint: "1"
      },
      more
    )
  end
end

defmodule AshA2ui.Test.UntoldDiff do
  @moduledoc false
  # A source that was written before there were worlds.

  alias AshA2ui.Test.PartDiff

  @behaviour AshA2ui.Diff.Source

  @impl true
  def load(_id, _opts), do: {:ok, PartDiff.diff([])}
end

defmodule AshA2ui.Test.PartDiffUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "part_diff"

    context :part do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    context :receipt do
      resource AshA2ui.Receipt.Address
      picker false
    end

    component :diff, :comparison do
      label "What changes"
      source AshA2ui.Test.PartDiff
      context :part
    end

    component :receipt, :why do
      source AshA2ui.Test.ValueReceiptSource
      context :receipt
    end
  end
end

# In a layout's column, without a receipt, beside one that knows no worlds.
defmodule AshA2ui.Test.PartDiffLayoutUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Part
    surface_id "part_diff_layout"

    context :part do
      resource AshA2ui.Test.Part
      option_label :name
      picker false
    end

    component :diff, :comparison do
      source AshA2ui.Test.PartDiff
      context :part
    end

    component :diff, :untold do
      source AshA2ui.Test.UntoldDiff
      context :part
    end

    component :detail, :part_card do
      context :part
      fields [:name]
    end

    layout :work do
      column :card do
        components [:part_card]
      end

      column :diff do
        components [:comparison]
        expanded true
      end
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.PartDiffLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.PartDiffUI,
      deep_link: true,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["part_diff"]],
      refresh_debounce_ms: 5
  end
end
