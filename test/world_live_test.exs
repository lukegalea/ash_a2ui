# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.WorldLiveTest do
    # Not async: the provider is application environment, the fixtures are shared
    # ETS tables.
    use ExUnit.Case, async: false

    import ExUnit.CaptureLog
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{Messages, Surface, Worlds}
    alias AshA2ui.Test.Worlds.{Note, Order}

    @endpoint AshA2ui.Test.Endpoint
    @path "/live-renderer/worlds"

    setup do
      Process.register(self(), :world_test)
      Application.put_env(:ash_a2ui, :world_provider, Worlds)
      Worlds.clear()

      on_exit(fn ->
        Application.delete_env(:ash_a2ui, :world_provider)
        Worlds.clear()
      end)

      Ash.create!(Note, %{body: "Live note"})

      %{
        live: Ash.create!(Order, %{title: "Live order"}),
        planned: Ash.create!(Order, %{title: "Planned order", world: "a"})
      }
    end

    # The page, with the messages that build its two surfaces.
    defp open(path) do
      {:ok, view, _html} = live(Plug.Test.init_test_session(build_conn(), %{}), path)
      {view, built()}
    end

    defp built(surfaces \\ %{}) do
      if map_size(surfaces) == 2 do
        surfaces
      else
        assert_receive {_ref, {:push_event, "a2ui:messages", %{messages: messages}}}, 1_000

        for(%{"createSurface" => %{"surfaceId" => id}} = message <- messages, do: {id, message})
        |> Map.new()
        |> Map.merge(surfaces)
        |> built()
      end
    end

    # What the next refresh of the named surface writes.
    defp refreshed(surface_id) do
      assert_receive {_ref, {:push_event, "a2ui:messages", %{messages: messages}}}, 1_000
      mine = Enum.filter(messages, &(&1["updateDataModel"]["surfaceId"] == surface_id))

      if Enum.any?(mine, &(&1["updateDataModel"]["path"] == "/world")),
        do: Surface.written(mine),
        else: refreshed(surface_id)
    end

    defp send_call(view, name, context, surface \\ "world_baseline"),
      do: render_hook(view, "a2ui:message", Messages.call(name, surface, context))

    defp assert_nothing_live(sent) do
      sent = Jason.encode!(sent)
      for text <- ["Live order", "Live note", "secret"], do: refute(sent =~ text)
    end

    test "the address names the world of every surface of the page", %{planned: planned} do
      {view, %{"world_baseline" => orders, "world_sources" => sources}} =
        open(@path <> "?world=sim:a&ctx[order]=#{planned.id}")

      data = Surface.data_model(orders)
      assert data["world"]["label"] == "Simulation a"
      assert [%{"title" => "Planned order"}] = data["records"]["orders"]
      assert data["detail"]["order"]["title"] == "Planned order"
      assert [%{"title" => "Live order"}] = data["records"]["live_orders"]

      data = Surface.data_model(sources)
      assert data["world"]["ref"] == "sim:a"
      assert hd(data["log_tail"]["log"]["lines"])["text"] == inspect({:sim, "a"})
      assert %AshA2ui.World{ref: "sim:a"} = assigns(view).ash_a2ui_world
    end

    test "a reference no world is opened for shows no records", %{live: live} do
      for query <- ["world=nope", "world=raise", "world=", "world[]=live", "world[a]=live"] do
        capture_log(fn ->
          {view, surfaces} = open(@path <> "?#{query}&ctx[order]=#{live.id}")
          assert_nothing_live(Map.values(surfaces))

          for surface <- Map.values(surfaces),
              do: assert(Surface.data_model(surface)["world"]["refused"])

          send_call(view, "invoke", %{"action" => "close", "recordId" => live.id})

          assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
          assert Messages.response(messages)["error"]["code"] == "WORLD_REFUSED"

          Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "worlds:changed", :changed)
          assert_nothing_live(refreshed("world_baseline"))
        end)
      end

      refute_received {:ran, _action, _context}
      refute_received {:live_read, _resource}
    end

    test "a refresh, a query and an action stay in the world", %{planned: planned} do
      {view, _surfaces} = open(@path <> "?world=sim:a")
      Ash.create!(Order, %{title: "Another planned order", world: "a"})
      Ash.create!(Order, %{title: "Another order"})
      Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "worlds:changed", :changed)
      data = refreshed("world_baseline")
      titles = Enum.sort(for row <- data["records"]["orders"], do: row["title"])
      assert titles == ["Another planned order", "Planned order"]
      assert data["world"]["ref"] == "sim:a"

      send_call(view, "invoke", %{"action" => "close", "recordId" => planned.id})
      assert_receive {:ran, :close, :scenario}, 1_000
    end

    test "a world that can no longer be read says so on a refresh" do
      {_view, _surfaces} = open(@path <> "?world=sim:a")

      capture_log(fn ->
        :persistent_term.put({Worlds, :gone}, true)
        Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "worlds:changed", :changed)
        data = refreshed("world_baseline")
        assert data["world"]["refused"]
        assert data["world"]["text"] =~ "could not be read"
        assert_nothing_live(data)
      end)
    after
      :persistent_term.erase({Worlds, :gone})
    end

    test "the button goes to the live records, and the rest of the address stays" do
      {view, _surfaces} = open(@path <> "?as_of=2026-01-01T00:00:00Z&world=sim:a")
      send_call(view, "world", %{"live" => true})
      assert_redirect(view, @path <> "?as_of=2026-01-01T00%3A00%3A00Z")
    end

    test "so it does from a world that was refused, and from a second surface" do
      for {query, surface} <- [{"world=nope", "world_baseline"}, {"world[]=a", "world_sources"}] do
        {view, _surfaces} = open(@path <> "?" <> query)
        send_call(view, "world", %{"live" => true}, surface)
        assert_redirect(view, @path)
      end
    end

    test "a world that is made is opened, from the live page and from another world" do
      path = "/live-renderer/world-fork"

      for {from, to} <- [{path, "?world=sim%3Aa"}, {path <> "?world=sim:a", "?world=sim%3Ab"}] do
        {:ok, view, _html} = live(build_conn(), from)
        assert_push_event(view, "a2ui:messages", %{messages: [_surface]}, 1_000)
        send_call(view, "fork_world", %{}, "world_fork")
        assert_redirect(view, path <> to)
      end
    end

    test "a page that does not read `?world=` stays where it is when one is made" do
      path = "/live-renderer/world-fork-unread"
      {:ok, view, _html} = live(build_conn(), path)
      assert_push_event(view, "a2ui:messages", %{messages: [_surface]}, 1_000)
      send_call(view, "fork_world", %{}, "world_fork")
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      assert Jason.encode!(messages) =~ "The new world was made."
      refute_redirected(view, path <> "?world=sim%3Aa")
    end

    test "another world in the address rebuilds the page" do
      {view, _surfaces} = open(@path <> "?world=sim:a")
      render_patch(view, @path <> "?world=sim:b")
      assert_redirect(view, @path <> "?world=sim:b")
    end

    test "without a provider a page that shows worlds shows none, not the live one" do
      Application.delete_env(:ash_a2ui, :world_provider)

      capture_log(fn ->
        {_view, %{"world_baseline" => surface}} = open(@path <> "?world=sim:a")
        assert Surface.data_model(surface)["world"]["refused"]
        assert_nothing_live(surface)
      end)

      {_view, %{"world_baseline" => surface}} = open(@path)
      refute Map.has_key?(Surface.data_model(surface), "world")
    end

    test "the live world's reference is the live page" do
      {_view, %{"world_baseline" => surface}} = open(@path <> "?world=live")
      refute Map.has_key?(Surface.data_model(surface), "world")
    end

    # Live rows under the address of a world would be taken for the world's.
    test "a page without `worlds: true` shows nothing under the address of a world" do
      for {path, ui} <- [
            {"/live-renderer/worlds-unread", :deep_link},
            {"/live-renderer/world-fork-unread", :no_handle_params}
          ],
          ref <- ["sim:a", "nope"] do
        {:ok, view, _html} = live(build_conn(), path <> "?q[page]=1&world=#{ref}")
        assert_push_event(view, "a2ui:messages", %{messages: [surface]}, 1_000)
        assert_nothing_live(surface)
        world = Surface.data_model(surface)["world"]
        assert world["refused"], inspect(ui)

        if ref == "sim:a" do
          assert world["text"] ==
                   "This page only shows the live records, not those of another world. " <>
                     "No records are shown."
        end

        send_call(view, "world", %{"live" => true}, "any")
        assert_redirect(view, path <> "?q%5Bpage%5D=1")
      end

      refute_received {:live_read, _resource}
    end

    test "and shows the live records at its own address, and at theirs" do
      for query <- ["", "?world=live"] do
        {:ok, view, _html} = live(build_conn(), "/live-renderer/worlds-unread" <> query)
        assert_push_event(view, "a2ui:messages", %{messages: [surface]}, 1_000)
        refute Map.has_key?(Surface.data_model(surface), "world")
        assert Jason.encode!(surface) =~ "Live note"
        assert assigns(view).ash_a2ui_world == nil

        render_patch(view, "/live-renderer/worlds-unread?world=sim:a")
        assert_redirect(view, "/live-renderer/worlds-unread?world=sim:a")
      end
    end

    test "and ignores the parameter where there are no worlds" do
      Application.delete_env(:ash_a2ui, :world_provider)
      {:ok, view, _html} = live(build_conn(), "/live-renderer/worlds-unread?world=sim:a")
      assert_push_event(view, "a2ui:messages", %{messages: [surface]}, 1_000)
      assert Jason.encode!(surface) =~ "Live note"
      assert assigns(view).ash_a2ui_world == nil
    end

    test "the values of the host page are asked for once the world is known" do
      {:ok, view, _html} = live(build_conn(), "/live-renderer/worlds-page?world=sim:a")
      assert_push_event(view, "a2ui:messages", %{messages: [_surface]}, 1_000)
      assert assigns(view).ash_a2ui_page["world"] == "sim:a"
      assert_received {:page, "sim:a"}
      refute_received {:page, nil}
    end

    defp assigns(view), do: :sys.get_state(view.pid).socket.assigns
  end
end
