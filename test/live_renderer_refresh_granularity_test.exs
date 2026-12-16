# Pins the refresh path's write granularity as it ships today: a refresh
# that finds exactly one row changed still writes the whole `/records`
# array. Step 1.2 narrows this; this file becomes the regression test for
# the narrowed contract.
#
# Measured 2026-12 on origin/main (a9d7ec3): 1 write, 2 rows — the whole
# array arrives as a single `updateDataModel` at `/records`.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRendererRefreshGranularityTest do
    use ExUnit.Case, async: false

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias Ash.DataLayer.Ets
    alias AshA2ui.Test.{Minimal, SchemaHelper}

    @endpoint AshA2ui.Test.Endpoint

    setup do
      Application.put_env(:ash_a2ui, :live_renderer_test_listener, self())

      on_exit(fn ->
        Application.delete_env(:ash_a2ui, :live_renderer_test_listener)
        Application.delete_env(:ash_a2ui, :live_renderer_test_records)
        Ets.stop(Minimal)
      end)

      first = Ash.create!(Minimal, %{name: "Acme"})
      second = Ash.create!(Minimal, %{name: "Beta"})

      [conn: Plug.Test.init_test_session(build_conn(), %{}), first: first, second: second]
    end

    test "a refresh that finds one row changed writes the whole records array", %{
      conn: conn,
      first: first
    } do
      {:ok, view, _html} = live(conn, "/live-renderer/pubsub")
      assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

      _updated = Ash.update!(first, %{name: "Acme II"})

      Application.put_env(
        :ash_a2ui,
        :live_renderer_test_records,
        Enum.map(Ash.read!(Minimal), &%{"id" => &1.id, "name" => &1.name})
      )

      Phoenix.PubSub.broadcast(
        AshA2ui.Test.PubSub,
        "ash_a2ui_test:providers",
        %Ash.Notifier.Notification{resource: Minimal}
      )

      assert_receive {:data_model_fn, _, _}, 1_000

      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

      # Today: one write, the whole array — including the untouched row.
      assert [
               %{"updateDataModel" => %{"path" => "/records", "value" => rows}}
             ] = messages

      assert %{"id" => first.id, "name" => "Acme II"} in rows
      assert length(rows) == 2
    end
  end
end
