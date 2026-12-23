# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.GraphLiveTest do
    # Not async: the graph is an agent with a name.
    use ExUnit.Case, async: false

    import AshA2ui.Test.JobGraph, only: [jobs: 0]
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{JobGraph, Messages, Part, Surface}

    @endpoint AshA2ui.Test.Endpoint

    setup do
      Application.put_env(:ash_a2ui, :catalog, :admin_v1)
      on_exit(fn -> Application.delete_env(:ash_a2ui, :catalog) end)
    end

    defp pushed(view) do
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      messages
    end

    defp written(messages, path) do
      Enum.find_value(messages, fn
        %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
        _other -> nil
      end)
    end

    defp labels(state), do: Enum.map(state["nodes"], & &1["label"])

    test "the graph is drawn, choosing a node selects it, and a refresh draws what is new" do
      Part |> Ash.Changeset.for_create(:create, %{id: "load", name: "Load"}) |> Ash.create!()
      start_supervised!({JobGraph, {:ok, jobs()}})

      {:ok, view, _html} =
        live(Plug.Test.init_test_session(build_conn(), %{}), "/live-renderer/job-graph")

      messages = pushed(view)
      graph = Surface.components_by_id(messages)["graph_lineage"]
      state = Surface.data_model(messages)["graph"]["lineage"]
      assert "Load" in labels(state)

      # What the element sends for a node: its action, with the id the node has.
      [%{"id" => id}] = Enum.find(state["nodes"], &(&1["label"] == "Load"))["select"]
      %{"action" => action, "context" => context} = graph["selectAction"]
      context = %{"context" => context["context"], "value" => id}
      render_hook(view, "a2ui:message", Messages.call(action, "job_graph", context))

      messages = pushed(view)
      assert %{"job" => %{"value" => "load", "label" => "Load"}} = written(messages, "/context")
      # The answer is the same, so the element leaves the drawing where it is.
      assert written(messages, "/graph/lineage") == state

      JobGraph.put({:ok, update_in(jobs().nodes, &[JobGraph.node("new") | &1])})
      Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "job_graph", :changed)
      messages = pushed(view)
      assert "New" in labels(written(messages, "/graph")["lineage"])
      # The selection stands, so it is not written again.
      refute Surface.written(messages)["context"]
    end
  end
end
