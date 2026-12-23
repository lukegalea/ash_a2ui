defmodule AshA2ui.WorldRefusalsTest do
  @moduledoc """
  What a world never does (`AshA2ui.World`): show the live rows under the
  reference of a world that is unknown, malformed, refused or unreadable, show
  them in an opened world without saying so, or run an action that does not
  carry where it runs.
  """

  # Not async: the provider is application environment, the fixtures are shared
  # ETS tables and the test process has a name.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, Info, World}
  alias AshA2ui.Test.{Messages, Surface, WorldOrdersUI}
  alias AshA2ui.Test.{WorldBaselineUI, WorldNotesUI, WorldSilentSourcesUI, WorldSourcesUI}
  alias AshA2ui.Test.Worlds
  alias AshA2ui.Test.Worlds.{Customer, Note, Order}

  @uis [WorldOrdersUI, WorldBaselineUI, WorldNotesUI, WorldSourcesUI, WorldSilentSourcesUI]

  # References no world is opened for, and opened worlds that cannot be read.
  @refused [
    "nope",
    "",
    "sim:",
    "sim:a ",
    "SIM:A",
    "Live",
    "raise",
    "exit",
    "odd",
    "mute",
    "unsure",
    "blank",
    ["live"],
    %{"a" => "live"},
    <<255>>
  ]
  @unreadable ~w(unreadable badquery badoptions readeroptions)
  @unrunnable ~w(noaction emptyaction badaction)

  setup do
    Process.register(self(), :world_test)
    Application.put_env(:ash_a2ui, :world_provider, Worlds)
    Worlds.clear()

    on_exit(fn ->
      Application.delete_env(:ash_a2ui, :world_provider)
      Worlds.clear()
    end)

    live = customer("Live customer", "live")
    planned = customer("Planned customer", "a")
    Ash.create!(Note, %{body: "Live note"}, authorize?: false)

    %{
      live: order("Live order", live, "live"),
      planned: order("Planned order", planned, "a"),
      customer: live,
      planned_customer: planned
    }
  end

  defp customer(name, world),
    do: Ash.create!(Customer, %{name: name, world: world}, authorize?: false)

  defp order(title, customer, world),
    do: Ash.create!(Order, %{title: title, customer_id: customer.id, world: world})

  defp world(ref), do: World.from_params(%{"world" => ref})

  defp build(ui, opts), do: hd(Info.build_surface(ui, [authorize?: false] ++ opts))

  defp handle(ui, name, context, opts) do
    ActionHandler.handle(
      ui,
      Messages.call(name, "any", context),
      [authorize?: false] ++ opts
    )
  end

  # Everything that could be live, or that only a log may have, anywhere in what
  # is sent.
  defp assert_nothing_live(messages) do
    sent = Jason.encode!(messages)
    # An export is a file in the message.
    files = for [_, file] <- Regex.scan(~r/base64,([^"]+)/, sent), do: Base.decode64!(file)
    sent = Enum.join([sent | files])
    for text <- ["Live order", "Live customer", "Live note", "secret"], do: refute(sent =~ text)
  end

  defp refute_read do
    refute_received {:live_read, _resource}
    refute_received {:prepared, _resource}
    refute_received {:source, _world}
  end

  # The calls of a person (or of anyone who can write a message) that act.
  defp acts(order, customer) do
    [
      {"invoke", %{"action" => "close", "recordId" => order.id}},
      {"invoke", %{"action" => "recount", "recordId" => order.id}},
      {"invoke", %{"action" => "destroy", "recordId" => order.id}},
      {"bulk_invoke",
       %{
         "action" => "close",
         "component" => "orders",
         "records" => [%{"id" => order.id, "_selected" => true}]
       }},
      {"edit_cell", %{"recordId" => order.id, "field" => "title", "value" => "Changed"}},
      {"submit_form", %{"values" => %{"title" => "New", "customer_id" => customer.id}}},
      {"submit_form", %{"recordId" => order.id, "values" => %{"title" => "Changed"}}},
      {"report", %{"component" => "totals", "params" => %{}}}
    ]
  end

  @reads [
    {"query", %{"query" => %{"page" => 1}}},
    {"context_search", %{"context" => "order", "search" => "Live"}},
    {"option_search", %{"field" => "customer_id", "search" => "Live"}},
    {"start_create", %{}},
    {"export", %{"component" => "orders"}}
  ]

  describe "a reference no world is opened for" do
    for ref <- @refused do
      test "#{inspect(ref)} shows no live row under that reference, and reads nothing" do
        ref = unquote(Macro.escape(ref))

        capture_log(fn ->
          world = world(ref)
          assert %World{ref: ^ref} = world
          assert World.refused?(world)

          for ui <- @uis, catalog <- [:basic, :admin_v1] do
            surface = build(ui, world: world, catalog: catalog)
            assert_nothing_live(surface)
            assert Surface.data_model(surface)["records"] in [nil, [], %{}]
            assert Jason.encode!(surface) =~ "This world could not be opened"
            assert_nothing_live(Info.build_data_model(ui, authorize?: false, world: world))
          end
        end)

        refute_read()
      end
    end

    test "says the provider's reason as plain text, and never what it raised" do
      sent = Jason.encode!(build(WorldOrdersUI, world: world("nope")))
      assert sent =~ "http://example.com"
      refute sent =~ "[such](http"

      log =
        capture_log(fn ->
          refute Jason.encode!(build(WorldOrdersUI, world: world("raise"))) =~ "secret"
        end)

      assert log =~ "the secret reason"
    end

    test "nothing it is sent acts or reads", %{live: live, customer: customer} do
      for call <- acts(live, customer) ++ @reads, ref <- ["nope", "raise"] do
        {name, context} = call

        capture_log(fn ->
          assert {:error, messages} = handle(WorldOrdersUI, name, context, world: world(ref))
          assert_nothing_live(messages)
          assert %{"error" => %{"code" => "WORLD_REFUSED"}} = Messages.response(messages)
        end)
      end

      refute_received {:ran, _action, _context}
      refute_read()
      assert [%{title: "Live order", status: :open}] = Ash.read!(Order)
    end

    test "a selection carried in the address selects nothing", %{live: live} do
      assert Info.context_state_for(WorldOrdersUI, %{"order" => live.id},
               world: world("nope"),
               authorize?: false
             ) == %{}

      refute_read()
    end

    test "a log of it is followed nowhere" do
      opts = [world: world("nope"), authorize?: false, follow_logs: true]
      assert AshA2ui.LogTail.topics(WorldSourcesUI, opts) == %{}
      assert AshA2ui.LogTail.follow(WorldSourcesUI, :log, nil, opts) == {nil, []}
      refute_read()
    end

    test "the functions under the surface raise rather than read" do
      for call <- [
            fn opts -> World.for_read(Order, :read, %{}, opts) end,
            fn opts -> World.load(Ash.Query.new(Order), [:customer], opts) end,
            fn opts -> World.action_opts(opts, Order, :close) end,
            fn opts -> World.source_opt(opts, Worlds.Source) end
          ] do
        assert_raise World.Refused, fn -> call.(world: world("nope")) end
      end
    end
  end

  describe "a world its provider cannot read" do
    for ref <- @unreadable do
      test "#{ref} refuses the surface, a refresh and every read", %{live: live} do
        world = world(unquote(ref))
        refute World.refused?(world)

        capture_log(fn ->
          for ui <- [WorldOrdersUI, WorldBaselineUI, WorldNotesUI] do
            surface = build(ui, world: world)
            assert_nothing_live(surface)
            assert Jason.encode!(surface) =~ "could not be read"
            assert_nothing_live(Info.build_data_model(ui, authorize?: false, world: world))
          end

          assert_raise World.Refused, fn ->
            ActionHandler.refresh_tables!(WorldOrdersUI, [:orders], world: world)
          end

          for {name, context} <- @reads -- [{"start_create", %{}}] do
            assert {:error, messages} = handle(WorldOrdersUI, name, context, world: world)
            assert_nothing_live(messages)
          end

          assert {:error, messages} =
                   handle(WorldOrdersUI, "invoke", %{"action" => "close", "recordId" => live.id},
                     world: world
                   )

          assert_nothing_live(messages)
        end)

        refute_received {:live_read, _resource}
        refute_received {:ran, _action, _context}
      end
    end
  end

  describe "an action in a world" do
    for ref <- @unrunnable do
      test "#{ref}: is refused when what it must carry is not known", context do
        %{planned: planned, planned_customer: customer} = context

        for {name, call} <- acts(planned, customer) do
          log =
            capture_log(fn ->
              assert {:error, messages} =
                       handle(WorldOrdersUI, name, call, world: world(unquote(ref)))

              assert_nothing_live(messages)
              assert %{"error" => %{"code" => "WORLD_REFUSED"}} = Messages.response(messages)
            end)

          assert log =~ "action_context"
        end

        assert {:error, _messages} =
                 handle(
                   WorldSourcesUI,
                   "document_submit",
                   %{"document" => "paper", "values" => %{}},
                   world: world(unquote(ref))
                 )

        refute_received {:ran, _action, _context}
        assert length(Ash.read!(Order)) == 1
      end
    end

    test "never reaches a live record by its id", %{live: live, customer: customer} do
      opts = [world: world("sim:a")]

      for {name, context} <- acts(live, customer),
          context["recordId"] || context["records"] do
        assert {_outcome, messages} = handle(WorldOrdersUI, name, context, opts)
        assert_nothing_live(messages)
      end

      refute_received {:ran, _action, _context}
      refute_received {:live_read, _resource}
      assert %{title: "Live order", status: :open} = Ash.get!(Order, live.id)
    end

    test "cannot pick a live record for a relationship", %{customer: customer} do
      assert {_outcome, messages} =
               handle(
                 WorldOrdersUI,
                 "option_select",
                 %{"field" => "customer_id", "value" => customer.id},
                 world: world("sim:a")
               )

      assert_nothing_live(messages)
    end
  end

  describe "an opened world" do
    test "reads no resource past its provider, on any surface" do
      for ui <- @uis -- [WorldBaselineUI], catalog <- [:basic, :admin_v1] do
        capture_log(fn ->
          assert_nothing_live(build(ui, world: world("sim:a"), catalog: catalog))
        end)

        refute_received {:live_read, _resource}
      end
    end

    test "a selected live record is not found", %{live: live} do
      opts = [authorize?: false, world: world("sim:a")]

      assert %{"order" => %{"value" => "", "label" => ""}} =
               Info.context_state_for(WorldOrdersUI, %{"order" => live.id}, opts)

      # Not even when the client carries it as if it had been.
      state = %{"order" => %{"value" => live.id, "label" => "It"}}
      assert_nothing_live(build(WorldOrdersUI, context_state: state, world: world("sim:a")))
      refute_received {:live_read, _resource}
    end

    test "a source that does not say it knows worlds is not asked, and its part says so" do
      log =
        capture_log(fn ->
          opts = [
            world: world("sim:a"),
            catalog: :admin_v1,
            context_state: %{"receipt" => %{"value" => "order/1", "label" => ""}}
          ]

          data = WorldSilentSourcesUI |> build(opts) |> Surface.data_model()
          assert data["tape"]["tape"]["status"] == "failed"
          assert data["log_tail"]["log"]["status"] == "failed"
          assert data["receipt"]["why"]["status"] == "failed"
          assert data["diagram"]["flow"]["error"] =~ "unavailable"
          assert Jason.encode!(data["query"]) =~ "Not known"
        end)

      assert log =~ "does not say that it knows worlds"
      refute_received {:source, _world}
    end

    test "every read of an exported, searched or refreshed table stays in it" do
      opts = [world: world("sim:a")]

      for {name, context} <- @reads do
        assert {:ok, messages} = handle(WorldOrdersUI, name, context, opts)
        assert_nothing_live(messages)
      end

      messages =
        ActionHandler.refresh_tables!(WorldOrdersUI, [:orders], [authorize?: false] ++ opts)

      assert_nothing_live(messages)
      refute_received {:live_read, _resource}
    end
  end

  describe "the option" do
    test "takes what open/1 returns, and no reference that would be read as no world" do
      for bad <- ["sim:a", :live, {:sim, "a"}, %{}, false] do
        for call <- [
              &Info.build_surface/2,
              &Info.build_data_model/2,
              &Info.context_state_for(&1, %{}, &2),
              &ActionHandler.refresh_tables!(&1, [:orders], &2),
              &AshA2ui.LogTail.topics/2,
              &ActionHandler.handle(&1, Messages.call("query", "any", %{}), &2)
            ] do
          assert_raise ArgumentError, ~r/:world takes what/, fn ->
            call.(WorldOrdersUI, authorize?: false, world: bad)
          end
        end
      end
    end
  end

  describe "the library's own code" do
    # Files that read Ash and are no part of a surface (they are listed in
    # AshA2ui.World), or that read nothing a person sees.
    @elsewhere ~w(
      lib/ash_a2ui/world.ex
      lib/ash_a2ui/actor.ex
      lib/ash_a2ui/refusal.ex
      lib/ash_a2ui/shell/search.ex
      lib/ash_a2ui/canvas/object_resolver.ex
    )

    # A read or an action built without AshA2ui.World would leave the world.
    @ways_out [
      ~r/Ash\.Query\.for_read\(/,
      ~r/Ash\.get!?\(/,
      ~r/Ash\.load!?\(/,
      ~r/Ash\.Query\.load\([^,]*(?:loads|,)/
    ]

    test "builds every read of a surface through AshA2ui.World" do
      found =
        for file <- Path.wildcard("lib/**/*.ex"),
            file not in @elsewhere,
            {line, number} <- code_lines(file),
            Enum.any?(@ways_out, &(line =~ &1)),
            do: "#{file}:#{number}: #{String.trim(line)}"

      assert found == []
    end

    test "gives every action of a surface its options through AshA2ui.World.action_opts" do
      built = ~r/(Ash\.Changeset\.for_(create|update|destroy)|Ash\.ActionInput\.for_action)\(/

      for file <- Path.wildcard("lib/**/*.ex"), file not in @elsewhere do
        lines = code_lines(file)

        for {line, number} <- lines, line =~ built do
          # The function it is in, to the end of the call.
          {_line, from} =
            lines
            |> Enum.filter(fn {text, at} -> at <= number and text =~ ~r/^  defp? / end)
            |> List.last()

          call = for {text, at} <- lines, at in from..(number + 8), into: "", do: text

          assert call =~ ~r"action_opts|save\.opts",
                 "#{file}:#{number} takes its options from elsewhere"
        end
      end
    end

    # Without comments and documentation: an example there is no code of ours.
    defp code_lines(file) do
      source = File.read!(file)

      documented =
        ~r/@(?:module|type)?doc\s+(?:~S)?""".*?"""/s
        |> Regex.replace(source, &String.duplicate("\n", length(String.split(&1, "\n")) - 1))

      for {line, number} <- documented |> String.split("\n") |> Enum.with_index(1),
          not String.starts_with?(String.trim(line), "#"),
          do: {line, number}
    end
  end
end
