defmodule AshA2ui.DefaultSortEchoTest.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.DefaultSortEchoTest.Step
  end
end

defmodule AshA2ui.DefaultSortEchoTest.Step do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.DefaultSortEchoTest.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    attribute :id, :integer, primary_key?: true, allow_nil?: false, public?: true
    attribute :name, :string, public?: true, allow_nil?: false
    attribute :phase, :integer, public?: true
    attribute :position, :integer, public?: true
    attribute :done, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :position do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.DefaultSortEchoTest.StepsUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.DefaultSortEchoTest.Step
    surface_id "default_sort_steps"
    title "Steps"

    query :default do
      sortable [:name]
      default_sort position: :asc
      page_size 2

      preset :open do
        filter done: false
      end

      preset :finished do
        filter done: true
      end
    end

    component :table do
      fields [:name, :position]
      read_action :read
      query :default
    end
  end
end

defmodule AshA2ui.DefaultSortEchoTest.PhasesUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.DefaultSortEchoTest.Step
    surface_id "default_sort_phases"
    title "Phases"

    query :default do
      sortable [:name, :phase]
      default_sort phase: :asc, position: :asc
      page_size 2
    end

    component :table do
      fields [:name, :phase, :position]
      read_action :read
      query :default
    end
  end
end

defmodule AshA2ui.DefaultSortEchoTest do
  @moduledoc """
  The query state a client is given carries the sort its rows were read in,
  and the client sends that state back. A `default_sort` need not be
  `sortable`, so the state's own sort has to be read as the default it is,
  and the client can still ask for no other order than the `sortable` ones.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.ActionHandler
  alias AshA2ui.DefaultSortEchoTest.PhasesUI
  alias AshA2ui.DefaultSortEchoTest.Step
  alias AshA2ui.DefaultSortEchoTest.StepsUI
  alias AshA2ui.Info
  alias AshA2ui.QueryRunner
  alias AshA2ui.ResolvedView
  alias AshA2ui.Test.Messages

  @admin %{role: :admin}
  @reader %{role: :reader}

  setup do
    # The position runs against the id, which orders rows that tie.
    for {id, name, phase, position, done} <- [
          {1, "fourth", 1, 4, false},
          {2, "third", 1, 3, false},
          {3, "second", 1, 2, true},
          {4, "first", 2, 1, false}
        ] do
      Ash.create!(
        Step,
        %{id: id, name: name, phase: phase, position: position, done: done},
        authorize?: false
      )
    end

    :ok
  end

  # The state a page is given when it loads.
  defp loaded(ui, actor) do
    [%{"createSurface" => %{"dataModel" => %{"query" => state}}}] =
      Info.build_surface(ui, actor: actor)

    state
  end

  # What a refresh writes: the names on the page, and the state.
  defp refreshed(ui, actor, state \\ nil) do
    assert %{"updateDataModel" => %{"value" => %{"records" => records, "query" => query}}} =
             Info.build_data_model(ui, actor: actor, query_state: state)

    {Enum.map(records, & &1["name"]), query}
  end

  # What the page does with it: its controls write into that state, and a
  # button sends all of it.
  defp send_query(ui, state, actor, context \\ %{"page" => 1}) do
    envelope = Messages.call("query", surface_id(ui), Map.put(context, "query", state))

    with {:ok, messages} <- ActionHandler.handle(ui, envelope, actor: actor) do
      values =
        for %{"updateDataModel" => %{"path" => path, "value" => value}} <- messages,
            into: %{},
            do: {path, value}

      {Enum.map(values["/records"], & &1["name"]), values["/query"]}
    end
  end

  defp surface_id(StepsUI), do: "default_sort_steps"
  defp surface_id(PhasesUI), do: "default_sort_phases"

  defp sort(field, dir), do: %{"field" => field, "dir" => dir}

  describe "a default_sort that is not sortable" do
    test "picking a preset works, and so does the request after it" do
      state = loaded(StepsUI, @admin)
      assert state["sort"] == sort("position", "asc")

      assert {["first", "third"], state} =
               send_query(StepsUI, %{state | "preset" => "open"}, @admin)

      assert state["sort"] == sort("position", "asc")
      assert {["fourth"], state} = send_query(StepsUI, state, @admin, %{"pageDelta" => 1})
      assert {["second"], _state} = send_query(StepsUI, %{state | "preset" => "finished"}, @admin)
    end

    test "a refresh that carries the state keeps the preset" do
      state = %{loaded(StepsUI, @admin) | "preset" => "finished"}

      assert {["second"], %{"preset" => "finished"}} = refreshed(StepsUI, @admin, state)
    end

    test "lets the client ask for no other order by that field, or by another" do
      state = loaded(StepsUI, @admin)

      for asked <- [sort("position", "desc"), sort("phase", "asc"), sort("done", "asc")] do
        assert {:error, messages} = send_query(StepsUI, %{state | "sort" => asked}, @admin)
        assert inspect(messages) =~ "is not allowlisted"
      end

      assert {:error, messages} =
               send_query(StepsUI, %{state | "sort" => sort("position", "up")}, @admin)

      assert inspect(messages) =~ "is not allowlisted"

      assert {["first", "fourth"], _} =
               send_query(StepsUI, %{state | "sort" => sort("name", "asc")}, @admin)
    end

    test "gives its order away to nobody who may not see the field" do
      order = fn actor, state ->
        {names, state} = send_query(StepsUI, state, actor)
        {rest, _state} = send_query(StepsUI, state, actor, %{"pageDelta" => 1})
        names ++ rest
      end

      by_id = ["fourth", "third", "second", "first"]
      state = loaded(StepsUI, @reader)

      assert order.(@admin, state) == ["first", "second", "third", "fourth"]
      assert order.(@reader, state) == by_id
      assert order.(@reader, Map.delete(state, "sort")) == by_id

      assert {["fourth", "third"], _state} = refreshed(StepsUI, @reader)
    end
  end

  describe "a default_sort of several fields" do
    test "keeps all of them on the next page" do
      assert {["second", "third"], state} = refreshed(PhasesUI, @admin)

      assert {["fourth", "first"], _state} =
               send_query(PhasesUI, state, @admin, %{"pageDelta" => 1})
    end

    test "is asked for by its first field only" do
      view = ResolvedView.resolve(PhasesUI)
      parse = &QueryRunner.parse(view, %{"query" => %{"sort" => &1}})

      assert {:error, "Sort field \"position\"" <> _} = parse.(sort("position", "asc"))
      assert {:ok, %{sort: {:phase, :desc}}} = parse.(sort("phase", "desc"))
    end
  end
end
