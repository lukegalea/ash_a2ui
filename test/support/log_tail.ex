defmodule AshA2ui.Test.RunLog do
  @moduledoc false

  # A log whose answers the test chooses: through the actor (functions of the
  # two arguments), or from lines appended in an agent of this name, which the
  # LiveView tests start. Without either, two lines.
  @behaviour AshA2ui.LogTail.Source

  use Agent

  def start_link(test), do: Agent.start_link(fn -> %{test: test, logs: %{}} end, name: __MODULE__)

  def append(run, lines),
    do: Agent.update(__MODULE__, &update_in(&1.logs[run], fn log -> (log || []) ++ lines end))

  # What tail/2 answers for a run, in place of its lines.
  def answer(run, answer), do: Agent.update(__MODULE__, &put_in(&1.logs[run], answer))

  @impl true
  def tail(context, opts) do
    cond do
      tail = is_map(opts[:actor]) && opts[:actor][:tail] -> tail.(context, opts)
      Process.whereis(__MODULE__) -> appended(run(context), opts)
      true -> {:ok, %{lines: [line("Started"), line("Done")], cursor: "2"}}
    end
  end

  @impl true
  def topic(context, opts) do
    case is_map(opts[:actor]) && opts[:actor][:topic] do
      topic when is_function(topic, 2) -> topic.(context, opts)
      _no_topic -> "run_log:#{run(context)}"
    end
  end

  defp run(%{name: :system}), do: "system"
  defp run(context), do: context.contexts[:run]

  # The cursor is how many lines were read.
  defp appended(run, opts) do
    %{test: test, logs: logs} = Agent.get(__MODULE__, & &1)
    send(test, {:tail, run, opts[:cursor], opts[:limit]})

    case logs[run] || [] do
      lines when is_list(lines) ->
        seen = String.to_integer(opts[:cursor] || "0")
        {:ok, %{lines: Enum.drop(lines, seen), cursor: to_string(length(lines))}}

      answer ->
        answer
    end
  end

  def line(text, more \\ %{}),
    do: Map.merge(%{text: text, at: ~U[2026-10-17 14:03:05Z], level: :info, source: "web"}, more)
end

# The log of the run that is selected, and one of no run at all.
defmodule AshA2ui.Test.RunLogUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ValueReceiptCase
    surface_id "run_log"

    context :run do
      resource AshA2ui.Receipt.Address
      picker false
    end

    component :table do
      fields [:name, :status]
    end

    component :log_tail, :output do
      label "Output"
      source AshA2ui.Test.RunLog
      context :run
      limit 3
    end

    component :log_tail, :system do
      source AshA2ui.Test.RunLog
      follow false
    end
  end
end

# In a column of the layout.
defmodule AshA2ui.Test.RunLogLayoutUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ValueReceiptCase
    surface_id "run_log_layout"

    component :table, :cases do
      fields [:name, :status]
    end

    component :log_tail do
      source AshA2ui.Test.RunLog
    end

    layout :work do
      column :cases do
        components [:cases]
        expanded true
      end

      column :log do
        components [:log_tail]
      end
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.RunLogLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.RunLogUI,
      deep_link: true,
      time_travel: true,
      refresh_debounce_ms: 20,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["run_log:whole"]]
  end

  defmodule AshA2ui.Test.RunLogBesideLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.ValueReceiptDrawerUI,
      surfaces: [log: [ui: AshA2ui.Test.RunLogLayoutUI]],
      refresh_debounce_ms: 20,
      pubsub: [module: AshA2ui.Test.PubSub]
  end
end
