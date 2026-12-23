# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LogTailLiveTest do
    # Not async: the log is an agent with a name.
    use ExUnit.Case, async: false

    import ExUnit.CaptureIO
    import ExUnit.CaptureLog
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.LogTail
    alias AshA2ui.Test.{Messages, RunLog, Surface}

    @endpoint AshA2ui.Test.Endpoint
    @path "/live-renderer/run-log"

    setup do
      start_supervised!({RunLog, self()})
      :ok
    end

    # The page with run 7 selected, after the read that closes the gap between
    # its build and its subscription.
    defp open(path \\ @path <> "?ctx[run]=7") do
      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, path)
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      {view, Surface.data_model(messages)["log_tail"]}
    end

    defp pushed(view) do
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

      for %{"updateDataModel" => update} <- messages,
          into: %{},
          do: {Map.get(update, "path", "/"), update["value"]}
    end

    defp settled(view), do: {view, pushed(view)}
    defp lines(texts), do: Enum.map(texts, &RunLog.line/1)
    defp texts(state), do: Enum.map(state["lines"], & &1["text"])
    defp notify(run), do: LogTail.broadcast(AshA2ui.Test.PubSub, "run_log:#{run}")

    test "new lines are sent to the log's own path, and nothing else is" do
      RunLog.append("7", lines(["a"]))
      {view, %{"output" => state}} = open()
      assert texts(state) == ["a"]
      assert state["live"]
      {view, _caught_up} = settled(view)

      RunLog.append("7", lines(["b"]))
      :ok = notify("7")
      written = pushed(view)
      assert Map.keys(written) == ["/log_tail/output"]
      assert texts(written["/log_tail/output"]) == ["a", "b"]

      # Read on from where it was, and bounded.
      assert_received {:tail, "7", "1", 3}
      RunLog.append("7", lines(~w(c d e)))
      :ok = notify("7")
      assert texts(pushed(view)["/log_tail/output"]) == ~w(c d e)
      assert_received {:tail, "7", "2", 3}
    end

    test "a line written between the build and the subscription is not lost" do
      {view, %{"output" => %{"status" => "empty"}}} = open()
      RunLog.append("7", lines(["early"]))
      {_view, written} = settled(view)
      assert texts(written["/log_tail/output"]) == ["early"]
    end

    test "many messages are one read, and what they hold is not drawn" do
      {view, _state} = open()
      {view, _caught_up} = settled(view)
      RunLog.append("7", lines(["real"]))

      for n <- 1..50 do
        @endpoint.broadcast("run_log:7", "line", %{text: "forged #{n}"})
      end

      assert texts(pushed(view)["/log_tail/output"]) == ["real"]
      refute_push_event(view, "a2ui:messages", %{}, 60)
    end

    test "a failed read is said, keeps the lines, and is put right by the next" do
      RunLog.append("7", lines(["a"]))
      {view, _state} = open()
      {view, _caught_up} = settled(view)

      capture_log(fn ->
        RunLog.answer("7", {:error, :down})
        :ok = notify("7")
        written = pushed(view)

        assert Map.keys(written) == ["/log_tail/output"]
        assert written["/log_tail/output"]["status"] == "failed"
        assert texts(written["/log_tail/output"]) == ["a"]
      end)

      RunLog.answer("7", lines(["a", "b"]))
      :ok = notify("7")
      assert texts(pushed(view)["/log_tail/output"]) == ["a", "b"]
    end

    test "the lines of the build stay when the first read after it fails" do
      RunLog.append("7", lines(["a"]))
      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, @path <> "?ctx[run]=7")
      assert_push_event(view, "a2ui:messages", %{messages: _build}, 1_000)

      capture_log(fn ->
        RunLog.answer("7", {:error, :down})
        # The read that closes the gap may have come before the log went down.
        _caught_up = pushed(view)
        :ok = notify("7")
        written = pushed(view)
        assert written["/log_tail/output"]["status"] == "failed"
        assert texts(written["/log_tail/output"]) == ["a"]
      end)
    end

    test "the page follows the run that is selected, and no other" do
      RunLog.append("7", lines(["of seven"]))
      RunLog.append("8", lines(["of eight"]))
      {view, _state} = open()
      {view, _caught_up} = settled(view)

      render_hook(
        view,
        "a2ui:message",
        Messages.call("context_select", "run_log", %{"context" => "run", "value" => "8"})
      )

      assert texts(pushed(view)["/log_tail/output"]) == ["of eight"]
      # The read that follows the new subscription.
      assert texts(pushed(view)["/log_tail/output"]) == ["of eight"]

      RunLog.append("7", lines(["more of seven"]))
      :ok = notify("7")
      refute_push_event(view, "a2ui:messages", %{}, 60)

      RunLog.append("8", lines(["more of eight"]))
      :ok = notify("8")
      assert texts(pushed(view)["/log_tail/output"]) == ["of eight", "more of eight"]
    end

    test "a page that shows an instant follows nothing, and says so" do
      {view, %{"output" => state}} =
        open(@path <> "?ctx[run]=7&as_of=2026-01-02T00:00:00Z")

      assert %{"live" => false, "readout" => "As of 2026-01-02 00:00 UTC"} = state
      :ok = notify("7")
      refute_push_event(view, "a2ui:messages", %{}, 60)
    end

    test "a refresh of the whole surface reads the log whole, and follows on" do
      RunLog.append("7", lines(["a"]))
      {view, _state} = open()
      {view, _caught_up} = settled(view)

      RunLog.append("7", lines(["b"]))
      @endpoint.broadcast("run_log:whole", "changed", %{})
      assert texts(pushed(view)["/log_tail"]["output"]) == ["a", "b"]

      RunLog.append("7", lines(["c"]))
      :ok = notify("7")
      assert texts(pushed(view)["/log_tail/output"]) == ["a", "b", "c"]
      RunLog.append("7", lines(["d"]))
      :ok = notify("7")
      assert texts(pushed(view)["/log_tail/output"]) == ["b", "c", "d"]
    end

    test "a log on a surface beside the main one" do
      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, "/live-renderer/run-log-beside")
      for _surface <- 1..2, do: assert_push_event(view, "a2ui:messages", %{}, 1_000)
      {view, _caught_up} = settled(view)

      RunLog.append(nil, lines(["beside"]))
      :ok = notify("")

      assert_push_event(view, "a2ui:messages", %{messages: [message]}, 1_000)

      assert %{"surfaceId" => "run_log_layout", "path" => "/log_tail/log_tail"} =
               message["updateDataModel"]

      assert texts(message["updateDataModel"]["value"]) == ["beside"]
    end

    test "a renderer with no PubSub for a log that follows does not compile quietly" do
      compile = fn ui, opts ->
        name = "AshA2ui.LogTailLiveTest.Compiled#{System.unique_integer([:positive])}"

        capture_io(:stderr, fn ->
          Code.compile_string("""
          defmodule #{name} do
            use AshA2ui.LiveRenderer, ui: #{ui}#{opts}
          end
          """)
        end)
      end

      warning = compile.("AshA2ui.Test.RunLogUI", "")
      assert warning =~ "whose :log_tail :output follows its log, but has no PubSub"
      refute warning =~ ":system"
      assert compile.("AshA2ui.Test.RunLogUI", ", pubsub: [module: AshA2ui.Test.PubSub]") == ""
      assert compile.("AshA2ui.Test.ValueReceiptDrawerUI", "") == ""
    end
  end
end
