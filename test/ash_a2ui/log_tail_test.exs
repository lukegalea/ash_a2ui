defmodule AshA2ui.LogTailTest do
  @moduledoc """
  The `:log_tail` component (admin catalog 3.54): what is said when there is
  nothing to show, what its source's answers become on the wire in both
  catalogs, what is kept between two reads, and what does not compile.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, LogTail}
  alias AshA2ui.Test.{Messages, RunLog, RunLogLayoutUI, RunLogUI, SchemaHelper, Surface}

  @run %{"run" => %{"value" => "7"}}

  defp build(tail, opts \\ [], ui \\ RunLogUI) do
    actor = %{tail: tail, topic: opts[:topic] || fn _context, _opts -> "run_log:7" end}

    [message] =
      AshA2ui.Info.build_surface(
        ui,
        Keyword.merge(
          [authorize?: false, actor: actor, context_state: @run],
          Keyword.delete(opts, :topic)
        )
      )

    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp output(tail, opts \\ []), do: Surface.data_model(build(tail, opts))["log_tail"]["output"]
  defp lines(lines), do: fn _context, _opts -> {:ok, %{lines: lines, cursor: nil}} end
  defp words(state), do: Enum.map(state["notices"], & &1["text"])
  defp texts(state), do: Enum.map(state["lines"], & &1["text"])

  describe "a log that could not be read" do
    test "is said to be one, whatever the source does, and the reason stays here" do
      answers = [
        fn _context, _opts -> {:error, "secret reason"} end,
        fn _context, _opts -> raise "secret reason" end,
        fn _context, _opts -> exit("secret reason") end,
        fn _context, _opts -> throw("secret reason") end,
        fn _context, _opts -> nil end,
        fn _context, _opts -> [RunLog.line("x")] end,
        fn _context, _opts -> {:ok, [RunLog.line("x")]} end,
        fn _context, _opts -> {:ok, %{lines: nil, cursor: nil}} end,
        fn _context, _opts -> {:ok, %{lines: [RunLog.line("x")], cursor: 7}} end
      ]

      for answer <- answers do
        log =
          capture_log(fn ->
            state = output(answer)
            assert %{"status" => "failed", "lines" => [], "block" => ""} = state
            assert words(state) == ["This log could not be read."]
            refute inspect(state) =~ "secret"
          end)

        assert log =~ "log tail :output: AshA2ui.Test.RunLog.tail/2"
      end
    end

    test "nor is one that an encoder was given nothing for" do
      view = AshA2ui.ResolvedView.resolve(RunLogUI)
      [tail | _] = view.log_tails
      state = LogTail.unread(tail, view)
      assert %{"status" => "failed", "lines" => []} = state
      assert words(state) == ["This log could not be read."]
    end

    test "a log with no lines says that, which is something else" do
      state = output(lines([]))
      assert %{"status" => "empty", "lines" => []} = state
      assert words(state) == ["This log has no lines yet."]
    end

    test "a line that cannot be read is counted, and never drawn" do
      broken = [nil, "text", %{}, %{text: nil}, %{text: 7}, %{text: "x", at: "yesterday"}]

      capture_log(fn ->
        assert output(lines(Enum.take(broken, 3)))["status"] == "ok"
      end)

      state = output(lines([RunLog.line("kept") | Enum.take(broken, -2)]))
      assert texts(state) == ["kept"]
      assert "2 lines could not be read and are left out." in words(state)
      assert words(output(lines([nil]))) == ["1 line could not be read and is left out."]
    end

    test "with nothing selected the source is not asked" do
      asked = fn _context, _opts -> flunk("asked for no run") end
      state = output(asked_for_run(asked), context_state: %{})
      assert %{"status" => "none", "lines" => [], "live" => false, "readout" => ""} = state
      assert words(state) == ["Nothing is selected to show the log of."]
    end
  end

  # The surface's other log has no context: it is asked all the same.
  defp asked_for_run(answer) do
    fn
      %{name: :output} = context, opts -> answer.(context, opts)
      _system, _opts -> {:ok, %{lines: [], cursor: nil}}
    end
  end

  describe "the state" do
    test "the lines, oldest first, as text" do
      state =
        output(
          lines([
            RunLog.line("<b>Started</b> & `done`"),
            RunLog.line("Retrying", %{level: :warn, source: nil, at: nil}),
            RunLog.line("Odd", %{level: "TRACE"})
          ])
        )

      assert state["status"] == "ok"

      assert [
               %{
                 "at" => "2026-10-17T14:03:05Z",
                 "level" => "info",
                 "levelText" => "Info",
                 "source" => "web",
                 "text" => "<b>Started</b> & `done`"
               },
               %{"at" => "", "level" => "warning", "levelText" => "Warning", "source" => ""},
               %{"level" => "", "levelText" => "TRACE"}
             ] = state["lines"]
    end

    test "the source is asked as the reader, for its run" do
      test = self()

      answer = fn context, opts ->
        send(test, {:asked, context, opts})
        {:ok, %{lines: [], cursor: nil}}
      end

      build(answer, tenant: "acme", locale: "de", as_of: ~U[2026-01-02 00:00:00Z])

      assert_received {:asked, %{name: :output} = context, opts}
      assert %{surface_id: "run_log", contexts: %{run: "7"}} = context
      assert %{tail: ^answer} = opts[:actor]
      assert opts[:tenant] == "acme"
      assert opts[:locale] == "de"
      assert opts[:as_of] == ~U[2026-01-02 00:00:00Z]
      assert opts[:limit] == 3
      assert opts[:cursor] == nil
      assert_received {:asked, %{name: :system}, opts}
      assert opts[:limit] == 500
    end

    test "no more than `limit` lines are kept, the newest, and the page says so" do
      state = output(lines(for n <- 1..10, do: RunLog.line("line #{n}")))
      assert texts(state) == ["line 8", "line 9", "line 10"]
      assert words(state) == ["Only the newest 3 lines are kept here."]
      assert words(output(lines([RunLog.line("one")]))) == []
    end

    test "a line is cut at a bound, and says so" do
      [line] = output(lines([RunLog.line(String.duplicate("é", 10_000))]))["lines"]
      assert line["text"] == String.duplicate("é", 4000) <> " [cut: this line is longer]"
    end

    test "bytes that are no text do not stop the page" do
      state = output(lines([RunLog.line("a" <> <<0xFF>> <> "b")]))
      assert [%{"text" => "a�b"}] = state["lines"]
      assert Jason.encode!(state)
    end

    test "a value the reader may not see says so" do
      hidden = %Ash.ForbiddenField{field: :text, type: :attribute, original_value: "secret"}
      state = output(lines([RunLog.line(hidden, %{source: hidden})]))
      assert [%{"text" => "Hidden", "source" => "Hidden"}] = state["lines"]
      refute inspect(state) =~ "secret"
    end
  end

  describe "live" do
    test "only a transport that follows it, on a topic, at no instant" do
      assert %{"live" => true, "readout" => "Live: new lines appear here"} =
               output(lines([]), follow_logs: true)

      assert %{"live" => false, "readout" => "Not live" <> _} = output(lines([]))

      for topic <- [nil, "", 7] do
        capture_log(fn ->
          state = output(lines([]), follow_logs: true, topic: fn _context, _opts -> topic end)
          assert %{"live" => false, "readout" => "Not live" <> _} = state
        end)
      end

      state = output(lines([]), follow_logs: true, as_of: ~U[2026-01-02 00:00:00Z])
      assert %{"live" => false, "readout" => "As of 2026-01-02 00:00 UTC"} = state
    end

    test "a topic that raises is a log that is not live, not a page that fails" do
      raises = fn _context, _opts -> raise "no" end

      assert capture_log(fn ->
               state =
                 output(lines([RunLog.line("x")]), follow_logs: true, topic: raises)

               assert %{"live" => false, "status" => "ok"} = state
             end) =~ "topic/2"
    end

    test "topics/2 names the logs to follow" do
      opts = [actor: nil, context_state: @run]
      assert LogTail.topics(RunLogUI, opts) == %{output: "run_log:7", system: "run_log:system"}
      assert LogTail.topics(RunLogUI, actor: nil) == %{system: "run_log:system"}
      assert LogTail.topics(RunLogUI, [as_of: ~U[2026-01-02 00:00:00Z]] ++ opts) == %{}
    end
  end

  describe "follow/4" do
    defp follow(held, tail, opts \\ []) do
      opts =
        Keyword.merge(
          [actor: %{tail: tail}, context_state: @run, follow_logs: true],
          opts
        )

      LogTail.follow(RunLogUI, :output, held, opts)
    end

    defp written(messages) do
      Map.new(messages, fn %{"updateDataModel" => %{"path" => path, "value" => value}} ->
        {path, value}
      end)
    end

    test "goes on from the cursor, and keeps `limit` lines" do
      test = self()

      tail = fn _context, opts ->
        send(test, {:cursor, opts[:cursor]})
        from = String.to_integer(opts[:cursor] || "0")
        lines = for n <- (from + 1)..(from + 2)//1, do: RunLog.line("line #{n}")
        {:ok, %{lines: lines, cursor: to_string(from + 2)}}
      end

      {held, messages} = follow(nil, tail)
      assert_received {:cursor, nil}
      assert Map.keys(written(messages)) == ["/log_tail/output"]

      {held, messages} = follow(held, tail)
      assert_received {:cursor, "2"}
      state = written(messages)["/log_tail/output"]
      assert texts(state) == ["line 2", "line 3", "line 4"]
      assert state["live"]
      assert length(held.lines) == 3

      {held, _messages} =
        Enum.reduce(1..20, {held, []}, fn _, {held, _} -> follow(held, tail) end)

      assert length(held.lines) == 3
    end

    test "a source without cursors is read whole each time" do
      {held, _} = follow(nil, lines([RunLog.line("a")]))
      {_held, messages} = follow(held, lines([RunLog.line("a"), RunLog.line("b")]))
      assert texts(written(messages)["/log_tail/output"]) == ["a", "b"]
    end

    test "a failed read keeps the lines that are drawn, says so, and goes on from there" do
      answer = fn lines, cursor -> fn _, _ -> {:ok, %{lines: lines, cursor: cursor}} end end
      {held, _} = follow(nil, answer.([RunLog.line("a")], "1"))

      for broken <- [fn _, _ -> {:error, :down} end, fn _, _ -> raise "down" end] do
        capture_log(fn ->
          assert {^held, messages} = follow(held, broken)

          assert %{"/log_tail/output" => state} = written(messages)

          assert %{
                   "status" => "failed",
                   "notices" => [
                     %{"text" => "New lines could not be read. Some may be missing here."}
                   ]
                 } = state

          assert texts(state) == ["a"]
          if state["block"], do: assert(state["block"] =~ "a")

          # Nothing is held: there are no lines to keep.
          assert {nil, [message]} = follow(nil, broken)

          assert %{
                   "status" => "failed",
                   "lines" => [],
                   "notices" => [%{"text" => "This log could not be read."}]
                 } = message["updateDataModel"]["value"]
        end)
      end

      {_held, messages} = follow(held, answer.([RunLog.line("b")], "2"))
      state = written(messages)["/log_tail/output"]
      assert %{"status" => "ok", "notices" => []} = state
      assert texts(state) == ["a", "b"]
    end

    test "nothing is read for a log of nothing, or a name that is no log" do
      asked = fn _context, _opts -> flunk("asked") end
      assert {nil, []} = follow(nil, asked, context_state: %{})
      assert {nil, []} = LogTail.follow(RunLogUI, :other, nil, context_state: @run)
    end
  end

  describe "the admin catalog" do
    test "draws a logTail bound to the whole state, with no block beside it" do
      message = build(lines([RunLog.line("x")]), catalog: :admin_v1)
      component = Surface.components_by_id(message)["log_tail_output"]

      assert %{
               "component" => "logTail",
               "label" => "Output",
               "log" => %{"@path" => "/log_tail/output"},
               "limit" => 3,
               "follow" => true
             } = component

      refute Map.has_key?(Surface.data_model(message)["log_tail"]["output"], "block")
      refute Surface.components_by_id(message)["log_tail_system"]["follow"]
    end

    test "in a layout's column" do
      message = build(lines([]), [catalog: :admin_v1], RunLogLayoutUI)
      components = Surface.components_by_id(message)
      split = Enum.find(Map.values(components), &(&1["component"] == "splitView"))
      assert inspect(split) =~ "log_tail_log_tail"
    end
  end

  describe "the basic catalog" do
    test "draws the lines as one block that nothing in a line can end" do
      nasty = "```\n# Title <img src=x onerror=alert(1)>\n````"

      state =
        output(lines([RunLog.line(nasty), RunLog.line("plain", %{at: nil, level: nil})]))

      assert state["block"] ==
               """
               `````
               2026-10-17T14:03:05Z  Info  web  ```
                   # Title <img src=x onerror=alert(1)>
                   ````
               web  plain
               `````
               """
               |> String.trim_trailing()

      components = Surface.components_by_id(build(lines([])))
      assert %{"component" => "Text"} = block = components["log_tail_output_block"]
      assert block["text"] == %{"@path" => "/log_tail/output/block"}
    end
  end

  test "a change of context reads the log again, as the reader" do
    tail =
      asked_for_run(fn context, _opts ->
        {:ok, %{lines: [RunLog.line("of " <> context.contexts.run)], cursor: nil}}
      end)

    call =
      Messages.call("context_select", "run_log", %{"context" => "run", "value" => "9"})

    for {opts, live?} <- [{[], false}, {[follow_logs: true], true}] do
      {:ok, messages} =
        ActionHandler.handle(RunLogUI, call, [actor: %{tail: tail}, authorize?: false] ++ opts)

      state =
        Enum.find_value(messages, fn
          %{"updateDataModel" => %{"path" => "/log_tail/output", "value" => value}} -> value
          _other -> nil
        end)

      assert texts(state) == ["of 9"]
      assert state["live"] == live?
    end
  end

  describe "what does not compile" do
    defmodule TailOnly do
      @moduledoc false
      def tail(_context, _opts), do: {:ok, %{lines: [], cursor: nil}}
    end

    defp compile_component(body, kind \\ ":log_tail, :output") do
      name = "AshA2ui.LogTailTest.Compiled#{System.unique_integer([:positive])}"

      Warnings.capture(fn ->
        Code.compile_string("""
        defmodule #{name} do
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.ValueReceiptCase

            component :table, :cases do
              fields [:name]
            end

            component #{kind} do
              #{body}
            end
          end
        end
        """)
      end)
    end

    test "a log tail that is not sound" do
      source = "source AshA2ui.Test.RunLog"

      for {body, words} <- [
            {"label \"x\"", "must declare a `source`"},
            {"source String", "does not export tail/2"},
            {"source AshA2ui.LogTailTest.TailOnly", "does not export topic/2"},
            {source <> "\ncontext :run", "context :run is not a declared context"},
            {source <> "\nlimit 5001", "keeps at most 5000 lines"},
            {source <> "\nfields [:name]", "`fields` is not an option of a :log_tail"},
            {source <> "\nwindow {:hours, 1}", "`window` is not an option of a :log_tail"}
          ] do
        assert compile_component(body) =~ words, body
      end

      assert compile_component(source, ":log_tail, :\"Run log\"") =~ "lowercase identifier"
      assert compile_component(source <> "\nlimit 5000\nfollow false") == ""
    end

    test "its options on another component" do
      for option <- ["limit 5", "follow false"] do
        assert compile_component("fields [:name]\n#{option}", ":table, :others") =~
                 "is an option of :log_tail components only"
      end
    end
  end
end
