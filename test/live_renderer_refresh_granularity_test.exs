# The refresh path's write granularity, narrowed: a refresh that finds the
# same rows in the same order writes only the rows that changed; rows that
# appeared, moved or vanished keep the whole-array write.
#
# Measured 2026-12 on origin/main (a9d7ec3), before the narrowing:
# 1 write, 2 rows — the whole array arrived as a single `updateDataModel`
# at `/records`.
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
      seed_rows()

      [conn: Plug.Test.init_test_session(build_conn(), %{}), first: first, second: second]
    end

    test "a refresh that finds one row changed writes only that row", %{
      conn: conn,
      first: first
    } do
      {:ok, view, _html} = live(conn, "/live-renderer/pubsub")
      assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

      _updated = Ash.update!(first, %{name: "Acme II"})

      refresh_rows()

      # One row changed: exactly one write, at that row's index.
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

      assert [%{"updateDataModel" => %{"path" => "/records/" <> index, "value" => row}}] =
               messages

      assert index in ["0", "1"]
      assert row == %{"id" => first.id, "name" => "Acme II"}
    end

    test "a refresh that finds a row added writes the whole array", %{conn: conn, second: second} do
      {:ok, view, _html} = live(conn, "/live-renderer/pubsub")
      assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

      _added = Ash.create!(Minimal, %{name: "Gamma"})

      refresh_rows()

      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

      assert [%{"updateDataModel" => %{"path" => "/records", "value" => rows}}] = messages
      assert %{"id" => second.id, "name" => "Beta"} in rows
      assert length(rows) == 3
    end

    defp seed_rows do
      Application.put_env(
        :ash_a2ui,
        :live_renderer_test_records,
        Enum.map(Ash.read!(Minimal), &%{"id" => &1.id, "name" => &1.name})
      )
    end

    defp refresh_rows do
      seed_rows()

      Phoenix.PubSub.broadcast(
        AshA2ui.Test.PubSub,
        "ash_a2ui_test:providers",
        %Ash.Notifier.Notification{resource: Minimal}
      )

      assert_receive {:data_model_fn, _, _}, 1_000
      :ok
    end
  end
end
