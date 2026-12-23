# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.DiffLiveTest do
    # Not async: the comparison is an agent with a name.
    use ExUnit.Case, async: false

    import AshA2ui.Test.PartDiff, only: [diff: 2, hunk: 1, lines: 0]
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{Messages, Part, PartDiff, Surface}

    @endpoint AshA2ui.Test.Endpoint
    @changed "This changed since you opened it. What you see is how it is now."

    defp next(view) do
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

      Enum.find_value(messages, fn
        %{"updateDataModel" => %{"path" => "/diff/comparison", "value" => state}} -> state
        %{"updateDataModel" => %{"path" => "/diff", "value" => %{"comparison" => state}}} -> state
        _other -> nil
      end) || next(view)
    end

    defp refreshed(view) do
      Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "part_diff", :changed)
      next(view)
    end

    defp words(state), do: Enum.map(state["notices"], & &1["text"])

    test "a refresh says that what the reader opened has changed, and selecting it ends that" do
      Part |> Ash.Changeset.for_create(:create, %{id: "live", name: "Engine"}) |> Ash.create!()
      start_supervised!({PartDiff, {:ok, diff([hunk(lines())], %{})}})

      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, "/live-renderer/part-diff?ctx[part]=live")
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      state = Surface.data_model(messages)["diff"]["comparison"]
      assert %{"status" => "ok", "id" => "live", "notices" => []} = state
      assert words(refreshed(view)) == []

      PartDiff.put({:ok, diff([hunk(tl(lines()))], %{fingerprint: "2"})})
      assert words(refreshed(view)) == [@changed]
      assert words(refreshed(view)) == [@changed]

      context = %{"context" => "part", "value" => "live"}
      message = Messages.call("context_select", "part_diff", context)
      render_hook(view, "a2ui:message", message)
      assert words(next(view)) == []
      assert words(refreshed(view)) == []
    end
  end
end
