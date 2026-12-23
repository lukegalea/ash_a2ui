defmodule AshA2ui.WorldPlacesTest do
  # Not async: the provider is application environment, the fixtures are shared
  # ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, Info, World}
  alias AshA2ui.Test.{Messages, Surface, WorldTenants}
  alias AshA2ui.Test.{WorldEntriesUI, WorldLedgersUI}
  alias AshA2ui.Test.WorldTenants.{Entry, Ledger}

  @message "This action cannot run in this world. It was not run."

  # The same record ids in the live tenant and in that of a world, as when the
  # world was copied from the live records: an action that runs in the wrong
  # one finds a record there.
  setup do
    Process.register(self(), :world_test)
    Application.put_env(:ash_a2ui, :world_provider, WorldTenants)

    on_exit(fn ->
      Application.delete_env(:ash_a2ui, :world_provider)
      WorldTenants.clear()
    end)

    id = Ash.UUID.generate()

    for {tenant, name, entries} <- [{"live", "Live", 3}, {"plan", "Planned", 1}] do
      Ash.create!(Ledger, %{id: id, title: name <> " ledger"}, tenant: tenant)

      for _ <- 1..entries,
          do: Ash.create!(Entry, %{text: name <> " entry", ledger_id: id}, tenant: tenant)
    end

    %{id: id}
  end

  defp opts(ref), do: [authorize?: false, tenant: "live", world: World.open(ref)]

  defp data(ui, ref, more \\ []),
    do: ui |> Info.build_surface(opts(ref) ++ more) |> hd() |> Surface.data_model()

  defp call(name, context, ref, ui \\ WorldLedgersUI, more \\ []),
    do: ActionHandler.handle(ui, Messages.call(name, "any", context), opts(ref) ++ more)

  defp written(messages) do
    for %{"updateDataModel" => update} <- messages,
        into: %{},
        do: {Map.get(update, "path", "/"), update["value"]}
  end

  defp titles(tenant),
    do: Ledger |> WorldTenants.rows(tenant) |> Enum.map(& &1.title) |> Enum.sort()

  describe "a world that is a tenant" do
    test "is read there, with its counts, its related records and its filters" do
      assert [%{"title" => "Planned ledger", "entry_count" => 1}] =
               data(WorldLedgersUI, "in:plan")["records"]

      data = data(WorldEntriesUI, "in:plan")
      assert [%{"text" => "Planned entry", "ledger_title" => "Planned ledger"}] = data["records"]
      assert data["query"]["facets"] == %{"ledger" => %{"Planned ledger" => 1}}
      refute Jason.encode!(data) =~ "Live"
    end

    test "is written there, and the live records stay as they were", %{id: id} do
      row = &%{"action" => &1, "recordId" => id}

      assert {:ok, _} = call("submit_form", %{"values" => %{"title" => "New"}}, "in:plan")
      assert titles("plan") == ["New", "Planned ledger"]

      changed = %{"recordId" => id, "values" => %{"title" => "Changed"}}
      assert {:ok, _} = call("submit_form", changed, "in:plan")
      assert titles("plan") == ["Changed", "New"]

      assert {:ok, _} = call("invoke", row.("recount"), "in:plan")
      assert_received {:recounted, "plan", "plan", "plan"}

      assert {:ok, _} = call("invoke", row.("destroy"), "in:plan")
      assert titles("plan") == ["New"]

      assert titles("live") == ["Live ledger"]
    end

    test "is told to a host function that runs the action, and to a source", %{id: id} do
      assert {:ok, _} = call("invoke", %{"action" => "update", "recordId" => id}, "in:plan")
      assert_received {:delegated, "plan", %{shared: %{told: "plan"}}}

      capture_log(fn ->
        tails = data(WorldLedgersUI, "in:plan", catalog: :admin_v1)["log_tail"]
        assert [%{"text" => "tenant plan"}] = tails["log"]["lines"]
      end)
    end

    test "is not the live one's tenant: that is the surface's", %{id: id} do
      assert [%{"title" => "Live ledger", "entry_count" => 3}] =
               data(WorldLedgersUI, nil)["records"]

      assert {:ok, _} =
               call("submit_form", %{"recordId" => id, "values" => %{"title" => "Changed"}}, nil)

      assert {titles("live"), titles("plan")} == {["Changed"], ["Planned ledger"]}
    end

    test "every read of the options of a filter is told who reads" do
      ActionHandler.handle(
        WorldEntriesUI,
        Messages.call("query", "any", %{"query" => %{}}),
        opts("in:plan") ++ [actor: %{id: 1}]
      )

      assert_received {:read_options, %{id: 1}}
      refute_received {:read_options, nil}
    end
  end

  describe "a provider that does not say where its records are" do
    for {ref, problem} <- [
          {"query tenant", "set the tenant of the query"},
          {"query instant", "set the instant of the query"},
          {"query error", "returned a query with errors"},
          {"no tenant", "returned no tenant"},
          {"a load", "returned :load"},
          {"odd context", "returned a `:context` that is not a map"},
          {"odd instant", "returned an `:as_of` that is not a DateTime"}
        ] do
      test "#{ref}: nothing is read or written", %{id: id} do
        log =
          capture_log(fn ->
            for data <- [
                  data(WorldLedgersUI, unquote(ref)),
                  Info.build_data_model(WorldLedgersUI, opts(unquote(ref)))
                ] do
              assert Jason.encode!(data) =~ "This world could not be read. No records are shown."
              refute Jason.encode!(data) =~ ~r/(Live|Planned) ledger/
            end

            for {name, context} <- [
                  {"submit_form", %{"values" => %{"title" => "New"}}},
                  {"invoke", %{"action" => "recount", "recordId" => id}},
                  {"invoke", %{"action" => "update", "recordId" => id}},
                  {"invoke", %{"action" => "destroy", "recordId" => id}}
                ] do
              assert {:error, messages} = call(name, context, unquote(ref))
              assert Messages.response(messages)["error"]["code"] == "WORLD_REFUSED"
            end

            assert {:error, messages} =
                     call("submit_form", %{"values" => %{"title" => "New"}}, unquote(ref))

            assert Messages.response(messages)["error"]["message"] == @message
          end)

        assert log =~ unquote(problem)
        assert {titles("live"), titles("plan")} == {["Live ledger"], ["Planned ledger"]}
        refute_received {:recounted, _, _, _}
        refute_received {:delegated, _, _}
      end
    end
  end

  describe "a world that cannot be named" do
    for ref <- ["blank label", "unseen label", "broken label"] do
      test "#{ref}: is refused, never shown without its name" do
        log =
          capture_log(fn ->
            assert %World{refused: :failed} = World.open(unquote(ref))
            json = WorldLedgersUI |> Info.build_surface(opts(unquote(ref))) |> Jason.encode!()
            assert json =~ "This world could not be opened. No records are shown."
            refute json =~ "You are looking at"
          end)

        assert log =~ "returned no text a person could read"
      end
    end
  end

  describe "an action that ran, on a page whose world is then gone" do
    test "is said to be done, and to have left the page unread", %{id: id} do
      for {name, context, done} <- [
            {"submit_form", %{"values" => %{"title" => "New"}}, "Created successfully."},
            {"submit_form", %{"recordId" => id, "values" => %{"title" => "Changed"}},
             "Updated successfully."},
            {"invoke", %{"action" => "recount", "recordId" => id}, "Recount completed."},
            {"invoke", %{"action" => "destroy", "recordId" => id}, "Destroy completed."}
          ] do
        WorldTenants.end_after_next_action()

        log =
          capture_log(fn ->
            assert {:ok, messages} = call(name, context, "in:plan")

            assert %{"kind" => "warning", "message" => message} =
                     written(messages)["/ui/feedback"]

            assert message == done <> " This world could not be read."
            assert written(messages)["/form"] == %{}

            # And nothing more is run in it.
            assert {:error, messages} = call(name, context, "in:plan")
            assert Messages.response(messages)["error"]["code"] == "WORLD_REFUSED"
          end)

        assert log =~ "the secret reason"
        Process.delete(WorldTenants)
      end

      assert {titles("live"), titles("plan")} == {["Live ledger"], ["New"]}
    end
  end

  test "a source that cannot say whether it knows worlds is not asked" do
    log =
      capture_log(fn ->
        tail = data(WorldLedgersUI, "in:plan", catalog: :admin_v1)["log_tail"]["unsure"]
        refute Jason.encode!(tail) =~ "Live line"
        assert data(WorldLedgersUI, nil, catalog: :admin_v1)["log_tail"]["unsure"]["lines"] != []
      end)

    assert log =~ "UnsureSource.worlds? raised RuntimeError"
  end
end
