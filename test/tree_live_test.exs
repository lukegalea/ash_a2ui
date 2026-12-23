# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.TreeLiveTest do
    # Not async: the tree is an agent with a name.
    use ExUnit.Case, async: false

    import AshA2ui.Test.PartsTree, only: [entry: 1]
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{Messages, PartsTree}

    @endpoint AshA2ui.Test.Endpoint

    setup do
      below = %{nil => [entry("a"), entry("b")], "a" => [entry("x")], "x" => [entry("y")]}
      start_supervised!({PartsTree, below})
      :ok
    end

    defp open(path) do
      {:ok, view, _html} = live(Plug.Test.init_test_session(build_conn(), %{}), path)
      # The surfaces of a page arrive in any order, and nothing can be asked of one
      # that has not.
      next(view)
      view
    end

    # The state of the tree in the next messages that carry one: each surface of
    # a page is built and refreshed on its own.
    defp next(view) do
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

      Enum.find_value(messages, &state/1) || next(view)
    end

    defp state(%{"createSurface" => %{"dataModel" => %{"tree" => %{"parts" => state}}}}),
      do: state

    defp state(%{"updateDataModel" => %{"path" => "/tree/parts", "value" => state}}), do: state
    defp state(%{"updateDataModel" => %{"path" => "/tree", "value" => %{"parts" => s}}}), do: s
    defp state(_message), do: nil

    defp turn(view, path, to, open) do
      context = %{"tree" => "parts", "open" => open, "path" => path, "to" => to}
      render_hook(view, "a2ui:message", Messages.call("tree", "parts_tree", context))
      next(view)
    end

    defp refreshed(view) do
      Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "parts", :changed)
      next(view)
    end

    for path <- ["/live-renderer/parts-tree", "/live-renderer/parts-tree-beside"] do
      test "a refresh of #{path} keeps what is open, and reads it again" do
        view = open(unquote(path))
        state = turn(view, ["a"], "open", [])
        assert state["open"] == [["a"]]
        state = turn(view, ["a", "x"], "open", state["open"])
        assert state["open"] == [["a"], ["a", "x"]]

        PartsTree.put("a", [entry("x"), entry("new")])
        state = refreshed(view)
        assert state["open"] == [["a"], ["a", "x"]]
        assert [%{"nodes" => [%{"label" => "X"}, %{"label" => "New"}]} | _b] = state["nodes"]

        # What was closed stays closed.
        assert turn(view, ["a"], "closed", state["open"])["open"] == []
        assert refreshed(view)["open"] == []
      end
    end
  end
end
