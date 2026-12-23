defmodule AshA2ui.ReadErrorsTest do
  @moduledoc """
  A table whose read failed (`AshA2ui.ReadErrors`, admin catalog 3.79): it says so, never looks empty, and takes
  nothing else with it. What says something about the reader or the request still fails whole.
  """

  # Not async: the catalog and what fails are global.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Ash.DataLayer.Ets
  alias Ash.Error.Forbidden.Policy
  alias Ash.Error.Invalid.Timeout
  alias Ash.Error.Query.NoSuchField
  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.Test.{Messages, SchemaHelper, Stock}
  alias AshA2ui.Test.Stock.{BoardUI, Item, ManyUI, OneUI}

  @moduletag :capture_log

  @unread "This table could not be read, so none of its records are shown."
  @broken {:error, %RuntimeError{message: "the disk of shelf 9 is full"}}
  @late {:error, %Timeout{name: "late", timeout: 50}}
  @keeper %{id: "k", role: :keeper}
  @visitor %{id: "v", role: :visitor}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    Stock.recover()

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Stock.recover()
      Ets.stop(Item)
    end)
  end

  defp item(name, attrs \\ %{}),
    do: Ash.create!(Item, Map.merge(%{name: name}, attrs), authorize?: false)

  defp opts(opts), do: Keyword.merge([actor: @keeper, read_errors: :show], opts)

  defp surface(ui, opts \\ []) do
    {[%{"createSurface" => surface} = message], _log} =
      with_log(fn -> Info.build_surface(ui, opts(opts)) end)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    surface
  end

  defp model(ui, opts \\ []), do: surface(ui, opts)["dataModel"]

  defp run(ui, name, context, opts \\ []) do
    surface_id = AshA2ui.ResolvedView.resolve(ui).surface_id
    action = Messages.call(name, surface_id, context)

    {result, _log} = with_log(fn -> ActionHandler.handle(ui, action, opts(opts)) end)
    {_ok_or_error, messages} = result

    for message <- messages,
        not is_map_key(message, "callRendererFunction"),
        do:
          SchemaHelper.assert_valid_agent_message(message,
            catalogs: SchemaHelper.admin_catalogs()
          )

    result
  end

  # The data model after the writes of `messages`, those of the root paths that these tables have.
  defp after_writes(model, messages) do
    for %{"updateDataModel" => %{"path" => "/" <> path, "value" => value}} <- messages,
        path != "",
        reduce: model do
      model -> put_in(model, path |> String.split("/") |> Enum.map(&Access.key(&1, %{})), value)
    end
  end

  # Everything that could say that there is nothing.
  defp assert_unread(model) do
    assert model["records"] == []
    assert model["_read_failed"] == true
    assert model["_empty_message"] == @unread
    assert model["_empty_visible"] == [%{"id" => "on"}]
    assert %{"totalCount" => nil, "hasMore" => false, "_range_text" => ""} = model["query"]

    assert model["query"]["emptyState"] == %{
             "title" => "",
             "message" => @unread,
             "icon" => "",
             "clear" => false
           }

    refute inspect(model) =~ "disk"
  end

  describe "a surface that did not ask for it" do
    test "raises for any failed read, as it did" do
      item("Anvil")

      for how <- [@broken, @late, {:raise, %RuntimeError{message: "the disk of shelf 9 is full"}}],
          ui <- [OneUI, ManyUI, BoardUI] do
        Stock.fail(:late, how)
        assert is_exception(catch_error(Info.build_surface(ui, actor: @keeper)))
        assert is_exception(catch_error(Info.build_data_model(ui, actor: @keeper)))
      end
    end

    test "is sent what it was sent" do
      item("Anvil")
      [%{"createSurface" => surface}] = Info.build_surface(OneUI, actor: @keeper)
      refute is_map_key(surface["dataModel"], "_read_failed")
      refute inspect(surface["components"]) =~ "_read_failed"
    end

    test "an unknown word for it is refused" do
      assert_raise ArgumentError, ~r/:read_errors must be :raise or :show/, fn ->
        Info.build_surface(OneUI, read_errors: true)
      end
    end
  end

  describe "a table that could not be read" do
    test "says so, whether it returned an error, timed out, raised or exited" do
      item("Anvil")

      for how <- [
            @broken,
            @late,
            {:raise, %RuntimeError{message: "the disk is full"}},
            {:exit, {:timeout, :pool}}
          ] do
        Stock.fail(:late, how)
        assert_unread(model(OneUI))
        assert_unread(Info.build_data_model(OneUI, opts([]))["updateDataModel"]["value"])
      end
    end

    test "the error is in the log, and only there" do
      Stock.fail(:late, @broken)
      log = capture_log(fn -> Info.build_surface(OneUI, opts([])) end)
      assert log =~ "could not be read" and log =~ "the disk of shelf 9 is full"
    end

    test "is not what an empty one is" do
      empty = model(OneUI)
      assert empty["_read_failed"] == false
      assert empty["_empty_message"] != @unread
      assert empty["query"]["totalCount"] == 0
      assert empty["query"]["emptyState"]["title"] == "Nothing in stock"

      Stock.fail(:late, @broken)
      assert_unread(model(OneUI))
    end

    test "the component that says so is told" do
      [empty] =
        for %{"component" => "emptyState"} = each <- surface(OneUI)["components"], do: each

      assert empty["failed"] == %{"@path" => "_read_failed"}
    end

    test "one of several: the others stay" do
      item("Anvil", %{shelf: "A", week: "1"})
      Stock.fail(:late, @broken)
      model = model(ManyUI)

      assert [%{"name" => "Anvil"}] = model["records"]["listed"]
      assert model["_read_failed_listed"] == false
      assert model["query"]["listed"]["totalCount"] == 1

      for table <- ~w(late checks matrix) do
        assert model["records"][table] == []
        assert model["_read_failed_#{table}"] == true
        assert model["_empty_message_#{table}"] == @unread
        assert model["_empty_visible_#{table}"] != []
      end

      # One that leaves the page when it is empty has something to say.
      assert model["_rows_visible_late"] != []
      assert model["query"]["checks"]["totalCount"] == nil
      assert model["_matrix_matrix"]["rows"] == []
    end

    test "a lane is not counted as 0, nor is its board" do
      item("Anvil")
      assert model(BoardUI)["_lane_total_board_open"] == "1"
      Stock.fail(:late, @broken)

      assert %{"_lane_total_board_open" => "Not known", "_lane_total_board_sold" => "Not known"} =
               model(BoardUI)
    end
  end

  describe "what fails whole, with the words it had" do
    test "a refusal, alone or among others" do
      mixed = Ash.Error.to_error_class([%RuntimeError{message: "full"}, Policy.exception([])])

      for how <- [
            {:error, Policy.exception([])},
            {:error, mixed},
            {:raise, Ash.Error.to_error_class(Policy.exception([]))}
          ] do
        Stock.fail(:late, how)
        assert_same_failure()
      end
    end

    test "a policy that refuses the reader" do
      raised = fn opts -> catch_error(Info.build_surface(OneUI, [actor: @visitor] ++ opts)) end
      assert %Ash.Error.Forbidden{} = raised.([])
      assert %Ash.Error.Forbidden{} = raised.(read_errors: :show)
      assert Exception.message(raised.([])) == Exception.message(raised.(read_errors: :show))
    end

    test "a request that is invalid, also one that timed out as well" do
      invalid = NoSuchField.exception(resource: Item, field: :nothing)

      for how <- [
            {:error, invalid},
            {:error, Ash.Error.to_error_class([invalid, elem(@late, 1)])}
          ] do
        Stock.fail(:late, how)
        assert_same_failure()
      end
    end

    defp assert_same_failure do
      for ui <- [OneUI, ManyUI] do
        whole = catch_error(Info.build_surface(ui, actor: @keeper))
        assert catch_error(Info.build_surface(ui, opts([]))).__struct__ == whole.__struct__
      end

      assert asked(read_errors: :raise) == asked([])
      refute inspect(asked([])) =~ "could not be read"
    end

    defp asked(opts) do
      {:error, messages} = run(OneUI, "query", %{"query" => %{}}, opts)
      messages |> Enum.reject(&is_map_key(&1, "agentFunctionResponse")) |> Enum.map(&without_id/1)
    rescue
      # One that was raised leaves the handler as it was raised.
      error in [Ash.Error.Forbidden, Ash.Error.Invalid] -> error.__struct__
    end

    defp without_id(%{"updateDataModel" => %{"value" => %{"functionCallId" => _id}}} = message),
      do: put_in(message, ["updateDataModel", "value", "functionCallId"], nil)

    defp without_id(message), do: message
  end

  describe "a read after a good one" do
    test "that fails leaves no old rows, and one that succeeds takes it back" do
      for name <- ~w(Anvil Bellows Clamp), do: item(name)
      good = model(OneUI)
      assert length(good["records"]) == 2

      Stock.fail(:late, @broken)
      asked = %{"query" => Map.put(good["query"], "page", 2)}
      assert {:error, messages} = run(OneUI, "query", asked)
      failed = after_writes(good, messages)

      assert failed["records"] == []
      assert failed["_read_failed"] == true
      assert failed["_empty_message"] == @unread
      assert failed["query"]["emptyState"]["message"] == @unread
      assert failed["query"]["totalCount"] == nil
      assert %{"kind" => "error", "message" => @unread} = Messages.feedback(messages)
      assert %{"error" => %{"message" => @unread}} = Messages.response(messages)

      # What was asked for is kept, and is what the next read is of.
      assert failed["query"]["page"] == 2
      Stock.recover()
      assert {:ok, messages} = run(OneUI, "query", %{"query" => failed["query"]})
      back = after_writes(failed, messages)

      assert [%{"name" => "Clamp"}] = back["records"]
      assert back["_read_failed"] == false
      assert back["_empty_visible"] == []
      refute back["_empty_message"] == @unread
      assert back["query"]["totalCount"] == 3
      assert back["query"]["emptyState"]["title"] == "Nothing in stock"
    end

    test "after an act: the act is done, and the table says that it was not read again" do
      item = item("Anvil")
      good = model(ManyUI)
      Stock.fail(:late, @broken)

      context = %{"action" => "sell", "recordId" => item.id, "component" => "listed"}
      assert {:ok, messages} = run(ManyUI, "invoke", context)
      failed = after_writes(good, messages)

      assert Messages.feedback(messages)["kind"] == "success"
      assert Ash.get!(Item, item.id, authorize?: false).state == :sold
      assert [%{"name" => "Anvil"}] = failed["records"]["listed"]
      assert failed["records"]["late"] == []
      assert failed["_rows_visible_late"] != []
      assert failed["_read_failed_late"] == true
      assert failed["_matrix_matrix"]["rows"] == []

      Stock.recover()
      assert {:ok, messages} = run(ManyUI, "invoke", context)
      back = after_writes(failed, messages)
      assert [%{"name" => "Anvil"}] = back["records"]["late"]
      assert back["_read_failed_late"] == false
      refute back["_empty_message_late"] == @unread
    end

    test "of a lane" do
      item("Anvil")
      good = model(BoardUI)
      Stock.fail(:late, @broken)

      {messages, _log} =
        with_log(fn -> ActionHandler.refresh_tables!(BoardUI, ["board_open"], opts([])) end)

      failed = after_writes(good, messages)
      assert failed["_lane_total_board_open"] == "Not known"
      assert failed["_lane_total_board_sold"] == "0"
    end

    test "its rows cannot be selected, and its export is no file" do
      item("Anvil")
      good = model(ManyUI)
      Stock.fail(:late, @broken)

      assert {:error, messages} =
               run(ManyUI, "bulk_select", %{"component" => "checks", "selected" => true})

      assert after_writes(good, messages)["records"]["checks"] == []

      assert {:error, messages} = run(OneUI, "export", %{"component" => "table"})
      refute Enum.any?(messages, &is_map_key(&1, "callRendererFunction"))
    end
  end
end
