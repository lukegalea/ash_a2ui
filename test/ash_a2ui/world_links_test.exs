defmodule AshA2ui.WorldLinksTest do
  @moduledoc """
  Records of a world that point at live ones: the live ones are no reason to
  find a row, and nothing that is sent to the server writes to them
  (`AshA2ui.World`).
  """

  # Not async: the provider is application environment, the fixtures are shared
  # ETS tables.
  use ExUnit.Case, async: false

  alias AshA2ui.{ActionHandler, World}
  alias AshA2ui.Test.{Messages, WorldClientsUI, WorldLinks, WorldLinksUI}
  alias AshA2ui.Test.WorldLinks.{Client, Job}

  setup do
    Application.put_env(:ash_a2ui, :world_provider, WorldLinks)
    WorldLinks.clear()

    on_exit(fn ->
      Application.delete_env(:ash_a2ui, :world_provider)
      WorldLinks.clear()
    end)

    live = Ash.create!(Client, %{name: "Live client"})
    planned = Ash.create!(Client, %{name: "Planned client", world: "a"})

    job = fn title, client, world ->
      Ash.create!(Job, %{title: title, client_id: client.id, world: world})
    end

    %{
      live: live,
      planned: planned,
      live_job: job.("Live job", live, "live"),
      planned_job: job.("Planned job", planned, "a"),
      # Planned for a client of the live records, who is not in the plan.
      stray: job.("Stray job", live, "a")
    }
  end

  defp call(ui, name, context, ref \\ "sim:a") do
    opts = [authorize?: false, world: World.open(ref)]
    ActionHandler.handle(ui, Messages.call(name, "any", context), opts)
  end

  defp written(messages) do
    for %{"updateDataModel" => update} <- messages,
        into: %{},
        do: {Map.get(update, "path", "/"), update["value"]}
  end

  defp query(state, ref \\ "sim:a") do
    assert {:ok, messages} = call(WorldLinksUI, "query", %{"query" => state}, ref)
    written = written(messages)
    {Enum.sort(for(row <- written["/records"], do: row["title"])), written["/query"]}
  end

  describe "a filter and a search through a relationship" do
    test "find rows by the related records of the world only" do
      assert {["Planned job"], %{"options" => options, "facets" => facets}} =
               query(%{"filters" => %{"client" => "Planned client"}})

      names = fn values -> Enum.map(values, & &1["value"]) end
      assert names.(options["client"]) == ["Planned client"]
      # Through two relationships: the stray job's client has none here.
      assert names.(options["region"]) == ["Planned job"]
      assert facets == %{"client" => %{"Planned client" => 1}}

      for state <- [
            %{"filters" => %{"client" => "Live client"}},
            %{"filters" => %{"region" => "Live job"}},
            %{"filters" => %{"region" => "Stray job"}},
            %{"search" => "Live client"}
          ] do
        assert {[], %{"totalCount" => 0}} = query(state)
      end

      assert {["Planned job"], _query} = query(%{"search" => "planned cl"})
      assert {["Stray job"], _query} = query(%{"search" => "stray"})
    end

    test "go by every related record in the live world, as they did" do
      assert {["Live job", "Stray job"], %{"facets" => facets}} =
               query(%{"filters" => %{"client" => "Live client"}}, nil)

      assert facets == %{"client" => %{"Live client" => 2, "Planned client" => 1}}
      assert {["Live job", "Stray job"], _query} = query(%{"search" => "live cl"}, nil)
    end
  end

  test "the options of a context are those under its parent in the world", context do
    state = %{"context" => "client", "value" => context.planned.id}
    assert {:ok, messages} = call(WorldLinksUI, "context_select", state)
    assert [%{"label" => "Planned job"}] = written(messages)["/options/client_job"]
  end

  describe "a live record the client names" do
    test "is not picked by a form or a cell", context do
      %{live: live, planned: planned, planned_job: job} = context

      for {name, call} <- [
            {"submit_form", %{"values" => %{"title" => "New", "client_id" => live.id}}},
            {"submit_form", %{"recordId" => job.id, "values" => %{"client_id" => [live.id]}}},
            {"edit_cell", %{"recordId" => job.id, "field" => "client_id", "value" => live.id}}
          ] do
        assert {:error, messages} = call(WorldLinksUI, name, call)
        assert Messages.response(messages)["error"]["code"] == "VALIDATION_FAILED"
        assert Jason.encode!(messages) =~ "is not one of the available options"
      end

      assert Ash.get!(Job, job.id).client_id == planned.id

      values = %{"title" => "New", "client_id" => planned.id}
      assert {:ok, _messages} = call(WorldLinksUI, "submit_form", %{"values" => values})
    end

    test "is not written to by a form that takes records", context do
      %{live: live, live_job: live_job, planned_job: job} = context
      gather = &%{"values" => %{"name" => "New", "jobs" => [%{"id" => &1.id}]}}

      assert {:error, messages} = call(WorldClientsUI, "submit_form", gather.(live_job))
      assert Jason.encode!(messages) =~ "is not one of the available options"
      assert Ash.get!(Job, live_job.id).client_id == live.id

      assert {:ok, _messages} = call(WorldClientsUI, "submit_form", gather.(job))
    end

    test "is not written to through a record that points at it", context do
      %{live: live, stray: stray, planned: planned, planned_job: job} = context

      save = fn job, name ->
        call(WorldLinksUI, "save_changes", %{
          "choice" => "save",
          "edits" => %{
            "card" => %{"recordId" => job.id, "values" => %{"client_name" => name}}
          }
        })
      end

      assert {:error, messages} = save.(stray, "Changed")
      assert Jason.encode!(messages) =~ "Editing is not available for this record."
      assert Ash.get!(Client, live.id).name == "Live client"

      assert {:ok, _messages} = save.(job, "Changed")
      assert Ash.get!(Client, planned.id).name == "Changed"
    end
  end
end
