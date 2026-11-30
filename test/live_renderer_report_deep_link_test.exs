# Phoenix-only, like test/live_renderer_test.exs: under NO_PHOENIX the
# LiveRenderer and the fixture LiveViews don't exist.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRendererReportDeepLinkTest do
    @moduledoc """
    `?report[<report>][<param>]=<value>`: once the surface is built, a report
    the URL names has its params filled in and is run, as a Run click with
    those values would run it. What must not happen comes first: a report or a
    param the surface does not declare, a blank value and a value that does
    not cast never run anything new.
    """

    # async: false — the tests share the app-wide test endpoint.
    use ExUnit.Case, async: false

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    @endpoint AshA2ui.Test.Endpoint
    @path "/live-renderer/report-deep-link"

    setup do
      [conn: Plug.Test.init_test_session(build_conn(), %{})]
    end

    defp bootstrap!(view) do
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      assert Enum.any?(messages, &Map.has_key?(&1, "createSurface"))
      messages
    end

    defp value_at(messages, path) do
      Enum.find_value(messages, fn
        %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
        _other -> nil
      end)
    end

    describe "what never runs" do
      test "a report the surface does not declare runs nothing", %{conn: conn} do
        {:ok, view, _html} = live(conn, @path <> "?report[nope][up_to]=3")
        bootstrap!(view)

        refute_push_event(view, "a2ui:messages", %{messages: _any}, 200)
      end

      test "a param the report does not declare is dropped, and nothing runs", %{conn: conn} do
        {:ok, view, _html} = live(conn, @path <> "?report[counts][drop_table]=1")
        bootstrap!(view)

        refute_push_event(view, "a2ui:messages", %{messages: _any}, 200)
      end

      test "a blank value is no value", %{conn: conn} do
        {:ok, view, _html} = live(conn, @path <> "?report[counts][up_to]=")
        bootstrap!(view)

        refute_push_event(view, "a2ui:messages", %{messages: _any}, 200)
      end

      test "a value that does not cast is the Run click's error, never rows", %{conn: conn} do
        {:ok, view, _html} = live(conn, @path <> "?report[counts][up_to]=many")
        bootstrap!(view)

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert value_at(messages, "/report/counts/params/up_to") == "many"
        assert value_at(messages, "/report/counts/rows") == nil
        refute Enum.any?(messages, &Map.has_key?(&1, "agentFunctionResponse"))
      end

      test "without the parameter the bootstrap is all that is pushed", %{conn: conn} do
        {:ok, view, _html} = live(conn, @path)
        bootstrap!(view)

        refute_push_event(view, "a2ui:messages", %{messages: _any}, 200)
      end
    end

    test "a named report's params are filled in and it runs once", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path <> "?report[counts][up_to]=2&tab=x")
      bootstrap!(view)

      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      assert value_at(messages, "/report/counts/params/up_to") == "2"

      assert [%{"word" => "w1", "length" => 1}, %{"word" => "w2", "length" => 2}] =
               value_at(messages, "/report/counts/rows")

      # The server's own call: its closing response has no renderer waiting.
      refute Enum.any?(messages, &Map.has_key?(&1, "agentFunctionResponse"))
      refute_push_event(view, "a2ui:messages", %{messages: _again}, 200)
    end
  end
end
