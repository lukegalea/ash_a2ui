# Phoenix-only, as the plug is.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.World.PlugTest do
    @moduledoc """
    An address that names a world, on the pages of a host that show none: no request, live
    navigation or patch shows a live record under it.
    """

    # Not async: the provider is application environment, the fixtures are shared ETS tables.
    use ExUnit.Case, async: false

    import ExUnit.CaptureLog
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.{LiveRenderer, World}

    alias AshA2ui.Test.{
      IsolatedNoteLive,
      PlainNotesController,
      PlainNotesLive,
      WorldForkLive,
      Worlds,
      WorldsLive,
      WorldsUnreadLive
    }

    @endpoint AshA2ui.Test.Endpoint
    @pages ["/world-address/controller", "/world-address/plain", "/world-address/unread"]

    # Queries that are no address of the live records: a world, what the provider does not know
    # or cannot read, a malformed one, and two of them, whichever comes last.
    @refused ~w(world=sim:a world=sim%3Aa world=nope world=raise world= world world[]=live world[a]=live
                %77orld=sim:a world%5B%5D=live world=live&world=sim:a world=sim:a&world=live
                world=live&world=live world=sim:a&world[]=live world[]=sim:a&world=live)

    setup do
      Process.register(self(), :world_test)
      Application.put_env(:ash_a2ui, :world_provider, Worlds)
      Worlds.clear()

      on_exit(fn ->
        Application.delete_env(:ash_a2ui, :world_provider)
        Worlds.clear()
      end)

      Ash.create!(Worlds.Note, %{body: "Live note"})
      :ok
    end

    defp refused(conn) do
      html = html_response(conn, 404)
      assert conn.halted
      refute html =~ "Live note"
      refute html =~ "data-phx-main"

      [address] =
        html |> LazyHTML.from_fragment() |> LazyHTML.query("#live") |> LazyHTML.attribute("href")

      address
    end

    test "a request for a world is refused, with the way to the live records" do
      capture_log(fn ->
        for page <- @pages, query <- @refused do
          assert refused(get(build_conn(), "#{page}?tab=1&#{query}&q[]=a")) ==
                   page <> "?tab=1&q%5B%5D=a"
        end
      end)

      assert refused(post(build_conn(), "/world-address/controller?world=sim:a")) ==
               "/world-address/controller"
    end

    test "the live records are shown at their own address" do
      for query <- ["", "?tab=1", "?world=live", "?worlds=sim:a&other[world]=sim:a"] do
        assert html_response(get(build_conn(), "/world-address/controller" <> query), 200) =~
                 "Live note"

        {:ok, _view, html} = live(build_conn(), "/world-address/plain" <> query)
        assert html =~ "Live note"
      end
    end

    test "a path parameter of that name is none of it" do
      {:ok, _view, html} = live(build_conn(), "/world-address/plain/europe")
      assert html =~ "Live note"
    end

    test "a page that shows worlds is let through, and says itself what it cannot open" do
      capture_log(fn ->
        for query <- ["world=sim:a", "world=nope", "world[]=live"] do
          {:ok, view, _html} = live(build_conn(), "/world-address/worlds?" <> query)
          assert :sys.get_state(view.pid).socket.assigns.ash_a2ui_world
        end
      end)

      # Two worlds are the address of neither.
      for query <- ["world=sim:a&world=live", "world=sim:a&world=sim:b"] do
        assert refused(get(build_conn(), "/world-address/worlds?" <> query)) ==
                 "/world-address/worlds"
      end
    end

    test "without a provider every world is refused" do
      Application.delete_env(:ash_a2ui, :world_provider)

      assert capture_log(fn ->
               refused(get(build_conn(), "/world-address/plain?world=live"))
             end) =~ "no :world_provider is configured"
    end

    test "a live navigation is sent back as a request, which is refused" do
      capture_log(fn ->
        for page <- ["/world-address/plain", "/world-address/unread"], query <- @refused do
          {:ok, view, _html} = live(build_conn(), "/world-address/plain")
          to = "#{page}?#{query}"
          assert {:error, {:redirect, %{to: ^to}}} = live_redirect(view, to: to)
          refused(get(build_conn(), to))
        end
      end)
    end

    test "so is a patch" do
      for act <- [
            &render_patch/2,
            &render_hook(&1, "patch", %{"to" => &2})
          ] do
        {:ok, view, _html} = live(build_conn(), "/world-address/plain")
        act.(view, "/world-address/plain?tab=2")
        assert has_element?(view, "#tab", "2")

        to = "/world-address/plain?world=sim:a"
        act.(view, to)
        assert_redirect(view, to)
      end
    end

    test "a navigation to a page that shows worlds is followed" do
      {:ok, view, _html} = live(build_conn(), "/world-address/plain")
      assert {:ok, view, _html} = live_redirect(view, to: "/world-address/worlds?world=sim:a")
      assert %{ref: "sim:a"} = :sys.get_state(view.pid).socket.assigns.ash_a2ui_world
    end

    test "a route with the hook and not the plug raises, and shows nothing" do
      assert_raise RuntimeError, ~r/add `plug AshA2ui.World.Plug`/, fn ->
        get(build_conn(), "/without-world-plug?world=sim:a")
      end

      assert {:ok, _view, _html} = live(build_conn(), "/without-world-plug")
    end

    test "a LiveView with no address has nothing to be asked" do
      assert {:ok, _view, html} = live_isolated(build_conn(), IsolatedNoteLive)
      assert html =~ "nested"
    end

    test "worlds?/1 is of a LiveRenderer that declares it" do
      assert LiveRenderer.worlds?(WorldsLive)
      assert LiveRenderer.worlds?(WorldForkLive)

      for module <- [
            WorldsUnreadLive,
            PlainNotesLive,
            PlainNotesController,
            nil,
            NoSuchLive
          ],
          do: refute(LiveRenderer.worlds?(module))
    end

    test "the plug asks for the page" do
      assert_raise KeyError, fn -> World.Plug.init([]) end
    end
  end
end
