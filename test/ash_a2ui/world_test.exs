defmodule AshA2ui.WorldTest do
  @moduledoc """
  A surface in a world that is not the live one (`AshA2ui.World`): what it
  reads, what it says, what its actions and its sources are given, what stands
  beside it with `world :live`, and that a surface in the live world is the
  surface it was. What a world never does is in `AshA2ui.WorldRefusalsTest`.
  """

  # Not async: the provider is application environment, the fixtures are shared
  # ETS tables and the test process has a name.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, Info, World}
  alias AshA2ui.Test.{Messages, SchemaHelper, Surface, Worlds}
  alias AshA2ui.Test.Worlds.{Customer, Note, Order}

  alias AshA2ui.Test.{
    WorldBaselineUI,
    WorldDelegatesUI,
    WorldForkUI,
    WorldNotesUI,
    WorldOrdersUI,
    WorldSilentSourcesUI,
    WorldSourcesUI
  }

  doctest AshA2ui.World

  setup do
    Process.register(self(), :world_test)
    Application.put_env(:ash_a2ui, :world_provider, Worlds)
    Worlds.clear()

    on_exit(fn ->
      Application.delete_env(:ash_a2ui, :world_provider)
      Worlds.clear()
    end)

    live = Ash.create!(Customer, %{name: "Live customer"})
    planned = Ash.create!(Customer, %{name: "Planned customer", world: "a"})

    %{
      live: Ash.create!(Order, %{title: "Live order", customer_id: live.id}),
      planned: Ash.create!(Order, %{title: "Planned order", customer_id: planned.id, world: "a"})
    }
  end

  defp world(ref), do: World.open(ref)

  defp build(ui, opts) do
    [message] = Info.build_surface(ui, [authorize?: false] ++ opts)
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp handle(ui, name, context, opts) do
    ActionHandler.handle(ui, Messages.call(name, "any", context), [authorize?: false] ++ opts)
  end

  defp written(messages) do
    for %{"updateDataModel" => update} <- messages,
        into: %{},
        do: {Map.get(update, "path", "/"), update["value"]}
  end

  defp component(surface, id), do: Enum.find(Surface.components(surface), &(&1["id"] == id))
  defp titles(rows), do: Enum.map(rows, & &1["title"])

  describe "open/1" do
    test "no reference, and one the provider calls live, are the live world" do
      assert World.open(nil) == nil
      assert World.open("live") == nil
      assert World.from_params(%{}) == nil
      assert World.from_params(:not_mounted_at_router) == nil
    end

    test "an opened world has the provider's own term and its label" do
      assert %World{ref: "sim:a", value: {:sim, "a"}, label: "Simulation a", refused: nil} =
               World.from_params(%{"world" => "sim:a"})
    end

    test "without a provider nothing says what a reference names, and none is live" do
      Application.delete_env(:ash_a2ui, :world_provider)
      assert World.open(nil) == nil

      log =
        capture_log(fn ->
          for ref <- ["sim:a", "live", "", ["x"]],
              do: assert(%World{ref: ^ref, refused: :failed} = World.open(ref))
        end)

      assert log =~ "no :world_provider is configured"
    end
  end

  describe "the live world" do
    # What a build sends, with the ids it made up taken out.
    defp payloads(opts) do
      for ui <- [WorldOrdersUI, WorldNotesUI, WorldSourcesUI, WorldSilentSourcesUI],
          catalog <- [:basic, :admin_v1] do
        opts = [authorize?: false, catalog: catalog] ++ opts
        [Info.build_surface(ui, opts), Info.build_data_model(ui, opts)]
      end
      |> Jason.encode!()
    end

    test "is the surface it was, with a provider and with none" do
      plain = payloads([])
      assert payloads(world: world("live")) == plain
      Application.delete_env(:ash_a2ui, :world_provider)
      assert payloads([]) == plain
      assert payloads(world: World.from_params(%{})) == plain
      refute plain =~ "world_notice"
      refute plain =~ ~s("world":)
    end

    test "asks the provider nothing more" do
      build(WorldOrdersUI, world: world("live"))
      refute_received {:prepared, _resource}
    end

    test "a `world :live` component says nothing, reads as the others do, and does not act", %{
      live: live
    } do
      state = Info.context_state_for(WorldBaselineUI, %{"order" => live.id}, authorize?: false)

      for catalog <- [:basic, :admin_v1] do
        surface = build(WorldBaselineUI, catalog: catalog, context_state: state)
        refute Enum.any?(Surface.components(surface), &(&1["id"] =~ "world_"))
        data = Surface.data_model(surface)
        assert titles(data["records"]["live_orders"]) == ["Live order"]
        assert data["detail_live"]["order"]["title"] == "Live order"
        refute Map.has_key?(data, "world")
      end
    end

    test "has no world to leave" do
      assert {:error, messages} = handle(WorldOrdersUI, "world", %{"live" => true}, [])
      assert Messages.response(messages)["error"]["message"] =~ "no such world"
    end
  end

  describe "a surface in a world" do
    test "says so first, in both catalogs, and offers the live records" do
      for catalog <- [:basic, :admin_v1] do
        surface = build(WorldOrdersUI, world: world("sim:a"), catalog: catalog)

        assert Surface.data_model(surface)["world"] == %{
                 "ref" => "sim:a",
                 "label" => "Simulation a",
                 "live" => false,
                 "refused" => false,
                 "text" => "You are looking at Simulation a, not at the live records."
               }

        children = component(surface, "root")["children"] -- ["surface_title"]
        assert hd(children) == "world_notice"
        action = live_action(surface, catalog)
        assert %{"name" => "world", "context" => %{"live" => true}} = action

        assert {:ok, messages} =
                 handle(WorldOrdersUI, "world", action["context"], opts_in("sim:a"))

        assert [%{"agentFunctionResponse" => _}] = messages
      end
    end

    defp live_action(surface, :basic) do
      assert component(surface, "world_notice_text")["text"] == %{"@path" => "/world/text"}
      component(surface, "world_notice_live")["action"]["functionCall"]["args"]
    end

    defp live_action(surface, :admin_v1) do
      picker = component(surface, "world_notice")
      assert %{"component" => "worldPicker", "world" => %{"@path" => "/world"}} = picker
      refute Map.has_key?(picker, "forkAction")
      picker["liveAction"]
    end

    test "the host's words are drawn as it wrote them, in both catalogs" do
      text = fn catalog ->
        surface = build(WorldOrdersUI, world: world("nope"), catalog: catalog)
        Surface.data_model(surface)["world"]["text"]
      end

      assert text.(:admin_v1) =~ "There is no [such](http://example.com) world."
      assert text.(:basic) =~ ~S"There is no \[such\](http://example.com) world."
    end

    test "shows its rows, their relationships, counts and facets" do
      data = WorldOrdersUI |> build(world: world("sim:a")) |> Surface.data_model()

      assert [%{"title" => "Planned order", "customer_name" => "Planned customer"}] =
               data["records"]

      assert data["query"]["totalCount"] == 1
      assert data["query"]["facets"] == %{"status" => %{"open" => 1, "closed" => 0}}
      assert_received {:prepared, Order}
      assert_received {:prepared, Customer}
    end

    test "has the rows of that one only" do
      data = WorldOrdersUI |> build(world: world("sim:b")) |> Surface.data_model()
      assert data["records"] == []
    end

    test "a resource the world does not have has no rows" do
      Ash.create!(Note, %{body: "Live note"})
      surface = build(WorldNotesUI, world: world("sim:a"))
      records = Surface.data_model(surface)["records"]
      assert records["notes"] == []
      # The sections over the world's own records, and over its values.
      assert Jason.encode!(records) =~ "Planned order"
      assert Jason.encode!(Surface.components(surface)) =~ "Planned customer"
    end

    test "its options, searches, pages and export are of it", %{planned: planned} do
      opts = opts_in("sim:a")

      assert {:ok, messages} =
               handle(
                 WorldOrdersUI,
                 "context_search",
                 %{"context" => "order", "search" => "order"},
                 opts
               )

      assert [%{"label" => "Planned order"}] = written(messages)["/options/order"]

      assert {:ok, messages} =
               handle(
                 WorldOrdersUI,
                 "option_search",
                 %{"field" => "customer_id", "search" => "customer"},
                 opts
               )

      assert Jason.encode!(messages) =~ "Planned customer"

      assert {:ok, messages} = handle(WorldOrdersUI, "export", %{"component" => "orders"}, opts)

      assert Jason.encode!(messages) =~
               Base.encode64(
                 "Title,Status,Customer name\r\nPlanned order,open,Planned customer\r\n"
               )

      assert {:ok, messages} =
               handle(
                 WorldOrdersUI,
                 "context_select",
                 %{"context" => "order", "value" => planned.id},
                 opts
               )

      assert %{"title" => "Planned order", "customer_name" => "Planned customer"} =
               written(messages)["/detail/order"]
    end

    test "an action carries the provider's context, with what it is for", %{planned: planned} do
      opts = opts_in("sim:a")

      for {name, context, action} <- [
            {"invoke", %{"action" => "close", "recordId" => planned.id}, :close},
            {"invoke", %{"action" => "recount", "recordId" => planned.id}, :recount},
            {"submit_form", %{"values" => %{"title" => "New"}}, :place},
            {"submit_form", %{"recordId" => planned.id, "values" => %{"title" => "Changed"}},
             :rename},
            {"edit_cell",
             %{"recordId" => planned.id, "field" => "title", "value" => "Changed again"},
             :rename},
            {"bulk_invoke",
             %{
               "action" => "close",
               "component" => "orders",
               "records" => [%{"id" => planned.id, "_selected" => true}]
             }, :close},
            {"report", %{"component" => "totals", "params" => %{}}, :totals}
          ] do
        assert {:ok, _messages} = handle(WorldOrdersUI, name, context, opts)
        assert_received {:action_context, Order, ^action}
        assert_received {:ran, ^action, :scenario}
      end

      assert {:ok, _messages} =
               handle(WorldNotesUI, "chart", %{"component" => "trend", "params" => %{}}, opts)

      assert_received {:ran, :totals, :scenario}

      assert {:ok, _messages} =
               handle(
                 WorldSourcesUI,
                 "document_submit",
                 %{"document" => "paper", "values" => %{}},
                 opts
               )

      assert_received {:ran, :draft, :scenario}

      # The record it made is one of the world, and the live ones are as they were.
      assert [%{title: "Live order", status: :open}] = Ash.read!(Order)

      assert [_, _] = build(WorldOrdersUI, opts) |> Surface.data_model() |> Map.get("records")
    end

    test "a live action carries nothing", %{live: live} do
      assert {:ok, _} =
               handle(WorldOrdersUI, "invoke", %{"action" => "close", "recordId" => live.id}, [])

      assert_received {:ran, :close, nil}
      refute_received {:action_context, _resource, _action}
    end

    test "a source that knows worlds is given the provider's own term" do
      opts = [
        world: world("sim:a"),
        catalog: :admin_v1,
        context_state: %{"receipt" => %{"value" => "order/1", "label" => ""}}
      ]

      data = WorldSourcesUI |> build(opts) |> Surface.data_model()
      told = inspect({:sim, "a"})
      assert hd(data["tape"]["tape"]["marks"])["label"] == told
      assert hd(data["log_tail"]["log"]["lines"])["text"] == told
      assert data["receipt"]["why"]["subject"] == told
      assert hd(data["diagram"]["flow"]["markers"]["a"])["label"] == told
      assert_received {:source, {:sim, "a"}}
      refute_received {:source, nil}

      assert AshA2ui.LogTail.topics(WorldSourcesUI, opts ++ [authorize?: false]) ==
               %{log: "worlds:" <> told}
    end

    test "a live source is given no world" do
      build(WorldSourcesUI, [])
      assert_received {:source, nil}
      refute_received {:source, {:sim, _name}}
    end

    defp opts_in(ref), do: [world: world(ref)]
  end

  describe "a host function that runs the action (`via`)" do
    test "is told the world and what the action carries", %{planned: planned} do
      context = %{"action" => "close", "recordId" => planned.id}
      assert {:ok, _messages} = handle(WorldDelegatesUI, "invoke", context, opts_in("sim:a"))
      carried = %{shared: %{execution_context: :scenario, world: {:sim, "a"}}}
      assert_received {:delegate, {:sim, "a"}, ^carried}

      bulk = %{
        "action" => "close",
        "component" => "table",
        "records" => [%{"id" => planned.id, "_selected" => true}],
        "contexts" => %{"order" => %{"value" => planned.id, "label" => ""}}
      }

      assert {:ok, _messages} = handle(WorldDelegatesUI, "bulk_invoke", bulk, opts_in("sim:a"))
      assert_received {:delegate, {:sim, "a"}, ^carried}
    end

    test "is not called when it does not say that it knows worlds", %{planned: planned} do
      row = %{"action" => "recount", "recordId" => planned.id}

      bulk = %{
        "action" => "recount",
        "component" => "table",
        "records" => [%{"id" => planned.id, "_selected" => true}],
        "contexts" => %{"order" => %{"value" => planned.id, "label" => ""}}
      }

      log =
        capture_log(fn ->
          for {name, context} <- [{"invoke", row}, {"bulk_invoke", bulk}] do
            assert {:error, messages} =
                     handle(WorldDelegatesUI, name, context, opts_in("sim:a"))

            assert %{"error" => %{"code" => "WORLD_REFUSED", "message" => message}} =
                     Messages.response(messages)

            assert message == "This action cannot run in this world. It was not run."
          end
        end)

      assert log =~ "does not say that it knows worlds"
      refute_received {:delegate, _world, _context}
    end

    test "gets no world in the live one", %{live: live} do
      context = %{"action" => "recount", "recordId" => live.id}
      assert {:ok, _messages} = handle(WorldDelegatesUI, "invoke", context, [])
      assert_received {:delegate, nil, nil}
    end
  end

  describe "the actions of a page header and of a field" do
    test "carry the context, and the record they re-send is the world's", %{planned: planned} do
      selected = %{"order" => %{"value" => planned.id, "label" => ""}}

      for {name, context} <- [
            {"page_action", %{"action" => "rename", "recordId" => planned.id}},
            {"field_action",
             %{"component" => "card", "field" => "title", "recordId" => planned.id}},
            {"field_action",
             %{"component" => "table", "field" => "title", "recordId" => planned.id}}
          ] do
        context = Map.put(context, "contexts", selected)
        assert {:ok, messages} = handle(WorldDelegatesUI, name, context, opts_in("sim:a"))
        assert_received {:ran, :rename, :scenario}
        assert written(messages)["/detail/order"]["title"] == "Planned order"
      end
    end

    test "a page action is not offered when what it must carry is not known", %{planned: planned} do
      capture_log(fn ->
        opts = [world: world("noaction")]

        state =
          Info.context_state_for(
            WorldDelegatesUI,
            %{"order" => planned.id},
            [authorize?: false] ++ opts
          )

        data = WorldDelegatesUI |> build(opts ++ [context_state: state]) |> Surface.data_model()
        assert data["detail"]["order"]["title"] == "Planned order"
        assert data["detail"]["order"]["_header_action_rename"] == false
      end)
    end
  end

  describe "`action :fork_world`" do
    defp fork(opts), do: handle(WorldForkUI, "fork_world", %{"from" => "sim:b"}, opts)

    defp offered(opts) do
      for catalog <- [:basic, :admin_v1] do
        surface = build(WorldForkUI, opts ++ [catalog: catalog])

        case {catalog, component(surface, "world_notice")} do
          {_catalog, nil} -> nil
          {:admin_v1, picker} -> {picker["forkLabel"], picker["forkAction"]["name"]}
          {:basic, _row} -> basic_fork(surface)
        end
      end
      |> Enum.uniq()
    end

    defp basic_fork(surface) do
      if button = component(surface, "world_notice_fork") do
        {component(surface, button["child"])["text"],
         button["action"]["functionCall"]["args"]["name"]}
      else
        {nil, nil}
      end
    end

    test "is offered on the live records too, which then say that they are" do
      assert offered([]) == [{"Plan from here", "fork_world"}]
      data = WorldForkUI |> build([]) |> Surface.data_model()

      assert data["world"] == %{
               "ref" => "",
               "label" => "",
               "live" => true,
               "refused" => false,
               "text" => "You are looking at the live records."
             }

      refute component(build(WorldForkUI, []), "world_notice_live")
      assert offered(world: world("sim:a")) == [{"Plan from here", "fork_world"}]
    end

    test "is not where it cannot be run" do
      # Refused, of an earlier moment, and without worlds at all.
      assert offered(world: world("nope")) == [{nil, nil}]
      assert offered(as_of: ~U[2026-01-01 00:00:00Z]) == [nil]
      Application.delete_env(:ash_a2ui, :world_provider)
      assert offered([]) == [nil]

      assert {:error, _messages} = fork([])
      Application.put_env(:ash_a2ui, :world_provider, Worlds)
      assert {:error, _messages} = fork(world: world("nope"))
      assert {:error, messages} = fork(as_of: ~U[2026-01-01 00:00:00Z])
      assert Messages.response(messages)["error"]["code"] == "READ_ONLY_AS_OF"
      assert {:error, _messages} = handle(WorldOrdersUI, "fork_world", %{}, [])
      refute_received {:forked, _from}
    end

    test "is given the world shown, whatever the client says, and answers with the new one" do
      assert {:ok, messages} = fork([])
      assert_received {:forked, nil}
      assert_received {:ran, :fork_world, nil}
      assert %{"kind" => "success", "result" => result} = written(messages)["/ui/feedback"]
      assert result == %{"world" => "sim:a"}

      assert {:ok, messages} = fork(world: world("sim:a"))
      assert_received {:forked, "sim:a"}
      assert_received {:ran, :fork_world, :scenario}
      assert written(messages)["/ui/feedback"]["result"] == %{"world" => "sim:b"}
    end

    test "a world that cannot be opened is not answered as one" do
      assert {:error, messages} = fork(world: world("sim:b"))
      assert %{"error" => %{"code" => "WORLD_REFUSED"}} = Messages.response(messages)
      refute Jason.encode!(messages) =~ "sim:made"
    end

    test "does not run when what it must carry is not known" do
      capture_log(fn ->
        assert {:error, messages} = fork(world: world("noaction"))
        assert Messages.response(messages)["error"]["code"] == "WORLD_REFUSED"
      end)

      refute_received {:forked, _from}
    end
  end

  describe "`world :live`" do
    test "shows the live rows beside the world's, and says so", %{planned: planned} do
      for catalog <- [:basic, :admin_v1] do
        opts = opts_in("sim:a")

        state =
          Info.context_state_for(
            WorldBaselineUI,
            %{"order" => planned.id},
            [authorize?: false] ++ opts
          )

        surface = build(WorldBaselineUI, opts ++ [catalog: catalog, context_state: state])
        data = Surface.data_model(surface)

        assert titles(data["records"]["orders"]) == ["Planned order"]

        assert [%{"title" => "Live order", "customer_name" => "Live customer"}] =
                 data["records"]["live_orders"]

        # The selected record is only in the world: the live one is empty.
        assert data["detail"]["order"]["title"] == "Planned order"
        assert data["detail_live"]["order"] == %{}

        for key <- ["live_orders", "live_card", "live_log"] do
          assert component(surface, "world_live_#{key}")["text"] ==
                   "These are the live records."
        end

        for key <- ["orders", "card"], do: refute(component(surface, "world_live_#{key}"))

        # The line is in the column, over what it is about.
        if catalog == :admin_v1 do
          [_plan, now] = component(surface, "layout_compare")["columns"]
          assert ["world_live_live_orders" | [_ | _]] = now["childIds"]
        end

        # A live part asks its source without a world, whatever it knows.
        assert data["log_tail"]["live_log"]["status"] == "ok"
        assert_received {:source, nil}
        refute_received {:source, {:sim, _name}}
      end
    end

    test "the live record of a selection follows it", %{live: live} do
      # The same record in both: a simulation that starts from the live rows.
      Ash.destroy!(live)
      Ash.create!(Order, %{id: live.id, title: "Now", world: "live"})

      context = %{"context" => "order", "value" => live.id}
      assert {:ok, messages} = handle(WorldBaselineUI, "context_select", context, [])
      written = written(messages)
      assert written["/detail/order"]["title"] == "Now"
      assert %{"title" => "Now", "status" => "Open"} = written["/detail_live/order"]

      assert {:ok, messages} = handle(WorldBaselineUI, "context_clear", context, [])
      assert written(messages)["/detail_live/order"] == %{}
    end

    test "has no controls to act with, and the handler takes none", %{planned: planned} do
      for catalog <- [:basic, :admin_v1] do
        surface = build(WorldBaselineUI, opts_in("sim:a") ++ [catalog: catalog])

        live =
          for part <- Surface.components(surface), part["id"] =~ "live", do: Jason.encode!(part)

        refute Enum.any?(live, &(&1 =~ "invoke"))
      end

      for {name, context} <- [
            {"edit_cell",
             %{
               "component" => "live_orders",
               "recordId" => planned.id,
               "field" => "title",
               "value" => "x"
             }},
            {"bulk_invoke",
             %{
               "action" => "close",
               "component" => "live_orders",
               "records" => [%{"id" => planned.id, "_selected" => true}]
             }},
            {"field_action",
             %{"component" => "live_orders", "field" => "title", "recordId" => planned.id}}
          ] do
        assert {:error, _messages} = handle(WorldBaselineUI, name, context, opts_in("sim:a"))
      end

      refute_received {:ran, _action, _context}
    end
  end

  describe "what does not compile" do
    defp warning(declaration, resource \\ Order) do
      capture_io(:stderr, fn ->
        Code.eval_string("""
        defmodule AshA2ui.Test.Worlds.Refused#{System.unique_integer([:positive])} do
          use AshA2ui.Standalone
          a2ui do
            for_resource #{inspect(resource)}
            surface_id "refused"

            context :order do
              resource #{inspect(resource)}
            end

            #{declaration}
          end
        end
        """)
      end)
    end

    test "an `action :fork_world` a world cannot be made with" do
      table = "component :table do\n fields [:title]\n row_actions [:recount]\nend\n"
      assert warning(table <> "action :fork_world") == ""
      assert warning(table <> "action :recount\naction :fork_wrld") =~ "not reachable"

      fork =
        "component :table do\n fields [:body]\nend\naction :fork_world do\n label \"Fork\"\nend"

      assert warning(fork, AshA2ui.Test.Worlds.Note) =~ "the resource has no action of that name"

      argument = fn name, options ->
        struct!(
          Ash.Resource.Actions.Argument,
          [name: name, type: Ash.Type.String, public?: true, allow_nil?: true] ++ options
        )
      end

      action = fn arguments, returns ->
        %Ash.Resource.Actions.Action{
          name: :fork_world,
          type: :action,
          arguments: arguments,
          returns: returns
        }
      end

      from = argument.(:from, [])
      assert World.Fork.problem(action.([from], Ash.Type.String)) == nil
      assert World.Fork.problem(%Ash.Resource.Actions.Update{type: :update}) =~ "generic"
      assert World.Fork.problem(action.([], Ash.Type.String)) =~ "argument :from"
      assert World.Fork.problem(action.([from], Ash.Type.Map)) =~ "returns a `:string`"

      other = argument.(:name, allow_nil?: false)
      assert World.Fork.problem(action.([from, other], Ash.Type.String)) =~ "no other argument"
      named = argument.(:name, allow_nil?: false, default: "New")
      assert World.Fork.problem(action.([from, named], Ash.Type.String)) == nil
    end

    test "a `world :live` part that acts" do
      for {declaration, text} <- [
            {"component :form do\n fields [:title]\n create_action :place\n world :live\nend",
             "it cannot be a :form"},
            {"component :table do\n fields [:title]\n row_actions [:close]\n world :live\nend",
             "it takes no `row_actions`"},
            {"component :table do\n fields [:title]\n world :live\n" <>
               "editable do\n fields [:title]\n update_action :rename\nend\nend",
             "it takes no `editable`"},
            {"component :detail do\n context :order\n fields [:title]\n lead true\n world :live\nend",
             "it takes no `lead`"},
            {"field :title do\n field_action :rename\nend\n" <>
               "component :table do\n fields [:title]\n world :live\nend",
             "declares a `field_action`"},
            {"component :table, :t do\n fields [:title]\n bulk_actions [:close]\nend\n" <>
               "component :table, :u do\n fields [:title]\nend\n" <>
               "layout :l do\n column :a do\n components [:t]\n world :live\nend\n" <>
               "column :b do\n components [:u]\nend\nend", "it takes no `bulk_actions`"}
          ] do
        assert warning(declaration) =~ text
      end
    end
  end
end
