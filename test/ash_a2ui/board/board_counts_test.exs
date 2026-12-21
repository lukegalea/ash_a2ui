defmodule AshA2ui.Board.BoardCountsTest do
  @moduledoc """
  A board's `counts_source` (`AshA2ui.Board.Counts`) and the refreshes that
  read only some of its cells. First what must never happen: a total that
  is not known drawn as 0, and a count of rows the reader may not read.
  """

  # Not async: it writes the shared (public ETS) counted-task table.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper
  import ExUnit.CaptureLog

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info}

  alias AshA2ui.Test.{
    CountedBoardUI,
    CountedLanesUI,
    CountedTask,
    Messages,
    TaskCounts,
    UncountedBoardUI
  }

  @ada [actor: %{id: "ada"}, tenant: "north"]
  @cells ~w(board_todo__planner board_doing__planner board_done__planner
            board_todo__builder board_doing__builder board_done__builder)

  setup do
    Ets.stop(CountedTask)
    on_exit(fn -> Ets.stop(CountedTask) end)

    [
      a: task!("a", :todo, :planner),
      b: task!("b", :todo, :planner),
      c: task!("c", :todo, :planner),
      d: task!("d", :doing, :builder)
    ]
  end

  defp task!(name, stage, role, owner \\ "ada", org \\ "north") do
    Ash.create!(CountedTask, %{name: name, stage: stage, role: role, owner_id: owner},
      tenant: org,
      authorize?: false
    )
  end

  def marked(text, _bindings), do: "<#{text}>"

  defp data_model(ui \\ CountedBoardUI, opts \\ @ada) do
    message = Info.build_data_model(ui, opts)
    assert_valid_agent_message(message)
    message["updateDataModel"]["value"]
  end

  defp total(data, name), do: Map.fetch!(data, "_lane_total_#{name}")

  defp calls(acc \\ []) do
    receive do
      {:counts, resource, cells, opts} -> calls(acc ++ [{resource, cells, opts}])
    after
      0 -> acc
    end
  end

  # The paths a call rewrote, with their values.
  defp handled(ui, name, context, opts \\ @ada) do
    {:ok, messages} =
      ActionHandler.handle(ui, Messages.call(name, "counted_tasks", context), opts)

    Enum.each(messages, &assert_valid_agent_message/1)

    for %{"updateDataModel" => %{"path" => path} = update} <- messages,
        into: %{},
        do: {path, update["value"]}
  end

  defp read_cells(paths), do: for("/records/" <> cell <- Map.keys(paths), do: cell) |> Enum.sort()

  describe "a total that is not known" do
    for {what, answer, logged} <- [
          {"the source raises", quote(do: fn _ -> raise "down" end), "down"},
          {"the source exits", quote(do: fn _ -> exit(:gone_away) end), "gone_away"},
          {"the source throws", quote(do: fn _ -> throw(:nothing) end), "nothing"},
          {"the source returns an error", quote(do: fn _ -> {:error, :gone} end), "gone"},
          {"the source returns a list", quote(do: fn counts -> Map.to_list(counts) end),
           "did not return a map"},
          {"the source returns nil", quote(do: fn _ -> nil end), "did not return a map"}
        ] do
      test "#{what}: every total says so" do
        TaskCounts.answer(unquote(answer))

        {data, log} = with_log(fn -> data_model() end)

        for cell <- @cells, do: assert(total(data, cell) == "Not known")

        for path <- ~w(_lane_total_board_todo _lane_total_board_doing _lane_total_board_done
                       _swimlane_total_board__planner _swimlane_total_board__builder),
            do: assert(data[path] == "Not known")

        for cell <- @cells, do: assert(data["query"][cell]["totalCount"] == nil)
        assert log =~ unquote(logged)
        assert log =~ "TaskCounts"

        # The rows are read all the same.
        assert Enum.map(data["records"]["board_todo__planner"], & &1["name"]) == ["a", "b"]
      end
    end

    test "a cell the source leaves out, with its row and column; the others keep theirs" do
      TaskCounts.answer(&Map.delete(&1, "board_done__planner"))

      {data, log} = with_log(fn -> data_model() end)

      # The cell has no rows: 0 would look right, and nobody counted it.
      assert data["records"]["board_done__planner"] == []
      assert total(data, "board_done__planner") == "Not known"
      assert total(data, "board_todo__planner") == "3"
      assert total(data, "board_done__builder") == "0"

      assert data["_swimlane_total_board__planner"] == "Not known"
      assert data["_lane_total_board_done"] == "Not known"
      assert data["_swimlane_total_board__builder"] == "1"
      assert data["_lane_total_board_todo"] == "3"
      assert log =~ "no count for board_done__planner"
    end

    for value <- [-1, 1.0, "2", nil, :many] do
      test "a count of #{inspect(value)}" do
        TaskCounts.answer(&Map.put(&1, "board_done__builder", unquote(value)))
        {data, log} = with_log(fn -> data_model() end)
        assert total(data, "board_done__builder") == "Not known"
        assert log =~ "not a whole number"
      end
    end

    test "a count below the rows the cell shows" do
      TaskCounts.answer(&Map.put(&1, "board_todo__planner", 0))
      assert total(data_model(), "board_todo__planner") == "Not known"
    end

    test "a refresh after an action says so too", %{a: a} do
      TaskCounts.answer(fn _ -> raise "down" end)

      {paths, _log} =
        with_log(fn ->
          handled(CountedBoardUI, "invoke", %{"action" => "start", "recordId" => a.id})
        end)

      assert paths["/_lane_total_board_todo__planner"] == "Not known"
      assert paths["/_lane_total_board_done__planner"] == "Not known"
      assert paths["/_swimlane_total_board__planner"] == "Not known"
    end

    test "is said in the reader's language" do
      TaskCounts.answer(fn _ -> {:error, :gone} end)
      opts = @ada ++ [gettext_fn: {__MODULE__, :marked}]
      {data, _log} = with_log(fn -> data_model(CountedBoardUI, opts) end)
      assert total(data, "board_todo__planner") == "<Not known>"
      assert data["_lane_total_board_todo"] == "<Not known>"
    end
  end

  describe "whose rows are counted" do
    test "the source is asked once, as the reader, with each cell's whole scope" do
      data_model()

      assert [{CountedTask, cells, opts}] = calls()
      assert Enum.map(cells, & &1.key) == @cells

      assert hd(cells) == %{
               key: "board_todo__planner",
               filter: [stage: :todo, role: :planner]
             }

      assert opts == [actor: %{id: "ada"}, tenant: "north", as_of: nil, read_action: :read]
    end

    test "another reader's rows, and another tenant's, are not in the totals" do
      task!("theirs", :todo, :planner, "eve")
      task!("elsewhere", :todo, :planner, "ada", "south")

      assert total(data_model(), "board_todo__planner") == "3"

      assert total(data_model(CountedBoardUI, actor: %{id: "eve"}, tenant: "north"), "board_todo") ==
               "1"

      assert total(data_model(CountedBoardUI, tenant: "north"), "board_todo") == "0"
    end

    test "the action the cells are read with is named" do
      task!("e", :done, :planner)
      data = data_model(CountedLanesUI)

      assert [{CountedTask, [%{key: "board_todo", filter: [stage: :todo]} | _], opts}] = calls()
      assert opts[:read_action] == :unfinished
      assert total(data, "board_done") == "0"
      assert total(data, "board_todo") == "3"
    end
  end

  describe "a cell the reader narrowed" do
    test "is counted on its own, and the source is not asked for it" do
      state = %{"board_todo__planner" => %{"search" => "a"}}
      data = data_model(CountedBoardUI, @ada ++ [query_state: state])

      assert total(data, "board_todo__planner") == "1"
      assert [{_resource, cells, _opts}] = calls()
      assert Enum.map(cells, & &1.key) == @cells -- ["board_todo__planner"]
    end

    test "turning its page asks the source for that cell" do
      paths =
        handled(CountedBoardUI, "query", %{
          "component" => "board_todo__planner",
          "query" => %{"page" => 2}
        })

      assert [{_resource, [%{key: "board_todo__planner"}], _opts}] = calls()
      assert paths["/_lane_total_board_todo__planner"] == "3"
      assert [%{"name" => "c"}] = paths["/records/board_todo__planner"]
    end
  end

  test "the same totals as a board that counts each cell" do
    totals = fn data ->
      Map.filter(data, fn {key, _value} -> key =~ ~r/^_(lane|swimlane)_total/ end)
    end

    assert totals.(data_model()) == totals.(data_model(UncountedBoardUI))
    assert totals.(data_model())["_lane_total_board_todo"] == "3"
  end

  for {ui, how} <- [
        {CountedBoardUI, "with a counts_source"},
        {UncountedBoardUI, "without a counts_source"}
      ] do
    describe "an action that names the stages it touches, #{how}" do
      test "reads those cells only, and keeps every total true", %{a: a} do
        # Changed since the board was drawn, in a stage the action does not name.
        task!("late", :done, :planner)

        paths = handled(unquote(ui), "invoke", %{"action" => "start", "recordId" => a.id})

        assert read_cells(paths) ==
                 ~w(board_doing__builder board_doing__planner board_todo__builder board_todo__planner)

        assert paths["/_lane_total_board_todo__planner"] == "2"
        assert paths["/_lane_total_board_doing__planner"] == "1"

        # The unread cells are counted, so that a row adds up to its cells.
        assert paths["/_lane_total_board_done__planner"] == "1"
        assert paths["/_swimlane_total_board__planner"] == "4"
        assert paths["/_lane_total_board_doing"] == "2"
        refute is_map_key(paths, "/query/board_done__planner")
      end

      test "an action that names none reads the whole board", %{d: d} do
        paths = handled(unquote(ui), "invoke", %{"action" => "finish", "recordId" => d.id})
        assert read_cells(paths) == Enum.sort(@cells)
        assert paths["/_lane_total_board_done"] == "1"
      end

      test "a narrowed cell it does not name keeps its narrowing", %{a: a} do
        task!("late", :done, :planner)
        task!("other", :done, :planner)

        paths =
          handled(unquote(ui), "invoke", %{
            "action" => "start",
            "recordId" => a.id,
            "query" => %{"board_done__planner" => %{"search" => "late"}}
          })

        assert paths["/_lane_total_board_done__planner"] == "1"
      end
    end
  end

  test "the source is asked once for the cells an action reads and counts", %{a: a} do
    handled(CountedBoardUI, "invoke", %{"action" => "start", "recordId" => a.id})
    assert [{_resource, cells, _opts}] = calls()
    assert Enum.sort(Enum.map(cells, & &1.key)) == Enum.sort(@cells)
  end

  describe "cell topics" do
    alias AshA2ui.Board

    test "one per cell, the way the resource's notifier writes it" do
      topics = Board.cell_topics(CountedBoardUI, board: ["counted", :stage, :role])
      assert topics["counted:todo:planner"] == ["board_todo__planner"]
      assert map_size(topics) == 6
    end

    test "a topic with one attribute covers every cell that has it" do
      assert Board.cell_topics(CountedBoardUI, board: ["counted", :stage])["counted:todo"] ==
               ["board_todo__planner", "board_todo__builder"]
    end

    test "an unknown board or attribute is refused" do
      assert_raise ArgumentError, ~r/not a table with display :board/, fn ->
        Board.cell_topics(CountedBoardUI, other: ["counted"])
      end

      assert_raise ArgumentError, ~r/:owner_id, which is neither/, fn ->
        Board.cell_topics(CountedBoardUI, board: ["counted", :owner_id])
      end
    end
  end

  describe "what does not compile" do
    import ExUnit.CaptureIO

    defp compile_ui(body) do
      name = "AshA2ui.Board.BoardCountsTest.Ui#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{name} do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.CountedTask

            query :q do
              page_size 2
            end
        #{body}
          end
        end
        """)
      end)
    end

    defp board(opts) do
      """
      component :table, :board do
        fields [:name]
        #{Keyword.get(opts, :table, "display :board\nquery :q")}
        row_actions [:start]
        row_layout do
          title :name
        end

        sections do
          scope_by :stage
          values [:todo, :doing]
          counts_source #{Keyword.get(opts, :source, "AshA2ui.Test.TaskCounts")}
        end
      end

      action :start do
        refreshes #{Keyword.get(opts, :refreshes, "[:board]")}
      end
      """
    end

    test "a counts_source where there is nothing to count for" do
      assert compile_ui(board([])) == ""
      assert compile_ui(board(table: "query :q")) =~ "needs display :board"
      assert compile_ui(board(table: "display :board")) =~ "counts_source needs a query"
    end

    test "refreshes of sections the table does not have" do
      assert compile_ui(board(refreshes: "board: [:todo]")) == ""
      assert compile_ui(board(refreshes: "other: [:todo]")) =~ "unknown table component :other"
      assert compile_ui(board(refreshes: "board: [:done]")) =~ ":done is not one of its sections"
      assert compile_ui(board(refreshes: "board: []")) =~ "name at least one"
    end
  end
end
