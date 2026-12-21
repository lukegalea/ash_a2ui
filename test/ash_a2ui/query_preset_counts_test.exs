defmodule AshA2ui.QueryPresetCountsTest do
  @moduledoc """
  `preset_counts` counts the records behind each preset, with search,
  filters, the context scope and the actor's policies, each preset under
  its own filter. `preset_display :tabs` draws the presets as tabs under the
  admin catalog (3.90); the basic catalog keeps the picker, with the count
  in each label. The compile-time checks for both.
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshA2ui.ActionHandler
  alias AshA2ui.Calendar
  alias AshA2ui.Manifest
  alias AshA2ui.QueryRunner
  alias AshA2ui.ResolvedView

  alias AshA2ui.Test.{
    Messages,
    SchemaHelper,
    TabTicket,
    TicketAutoTabsUI,
    TicketPickerUI,
    TicketTablesUI,
    TicketTabsUI,
    VisitTimelineTabsUI
  }

  @reader %{id: "u1"}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)
    :ok
  end

  defp ticket!(title, attrs) do
    Ash.create!(TabTicket, Map.put(attrs, :title, title), authorize?: false)
  end

  defp seed! do
    ticket!("Leak in roof", %{status: :open, priority: :high, team: "a", assignee_id: "u1"})
    ticket!("Broken door", %{status: :open, priority: :low, team: "a", assignee_id: "u2"})
    ticket!("Leak in basement", %{status: :closed, priority: :high, team: "b", assignee_id: "u1"})
    ticket!("Paint hallway", %{status: :closed, priority: :low, team: "a"})

    ticket!("Secret leak", %{
      status: :open,
      priority: :high,
      team: "a",
      assignee_id: "u1",
      secret: true
    })
  end

  defp run!(ui, state, opts \\ [authorize?: true, actor: @reader], scope \\ []) do
    view = ResolvedView.resolve(ui)
    {:ok, params} = QueryRunner.parse(view, %{"query" => state})
    {:ok, records, state} = QueryRunner.run(view, params, opts, scope)
    {Enum.map(records, & &1.title), state}
  end

  defp components(ui, opts \\ [authorize?: false]) do
    [%{"createSurface" => %{"components" => components, "dataModel" => data}}] =
      AshA2ui.Info.build_surface(ui, opts)

    {Map.new(components, &{&1["id"], &1}), data}
  end

  describe "the counts" do
    setup do
      seed!()
      :ok
    end

    test "each preset is counted under its own filter, not the selected one" do
      {titles, state} = run!(TicketTabsUI, %{})

      assert titles == ["Broken door", "Leak in roof"]
      assert state["preset"] == "open"
      assert state["presetCounts"] == %{"open" => 2, "mine" => 2, "closed" => 2}

      assert state["presetLabels"] == %{
               "open" => "Open (2)",
               "mine" => "Mine (2)",
               "closed" => "Closed (2)"
             }

      {titles, closed} = run!(TicketTabsUI, %{"preset" => "closed"})

      assert titles == ["Leak in basement", "Paint hallway"]
      assert closed["presetCounts"] == state["presetCounts"]
    end

    test "they follow search and every filter" do
      {_titles, state} = run!(TicketTabsUI, %{"search" => "leak"})
      assert state["presetCounts"] == %{"open" => 1, "mine" => 2, "closed" => 1}

      {_titles, state} = run!(TicketTabsUI, %{"filters" => %{"priority" => "low"}})
      assert state["presetCounts"] == %{"open" => 1, "mine" => 0, "closed" => 1}
    end

    test "they follow the context scope" do
      {_titles, state} =
        run!(TicketTabsUI, %{}, [authorize?: true, actor: @reader], team: "a")

      assert state["presetCounts"] == %{"open" => 2, "mine" => 1, "closed" => 1}
    end

    test "they count only what the actor may read" do
      {_titles, state} = run!(TicketTabsUI, %{}, authorize?: false, actor: @reader)
      assert state["presetCounts"] == %{"open" => 3, "mine" => 3, "closed" => 2}

      {_titles, state} = run!(TicketTabsUI, %{}, authorize?: true, actor: %{id: "u2"})
      assert state["presetCounts"] == %{"open" => 2, "mine" => 1, "closed" => 2}
    end

    test "a preset that cannot be counted is left out, and its label has no count" do
      {titles, state} = run!(TicketTabsUI, %{}, authorize?: true)

      assert titles == ["Broken door", "Leak in roof"]
      assert state["presetCounts"] == %{"open" => 2, "closed" => 2}

      assert state["presetLabels"] == %{
               "open" => "Open (2)",
               "mine" => "Mine",
               "closed" => "Closed (2)"
             }
    end

    test "a state built without a read holds them empty; other queries have none" do
      view = ResolvedView.resolve(TicketTabsUI)
      state = QueryRunner.state(view.query, QueryRunner.default_params(view.query), 0, false)
      assert state["presetCounts"] == %{}
      assert state["presetLabels"] == %{"open" => "Open", "mine" => "Mine", "closed" => "Closed"}

      view = ResolvedView.resolve(AshA2ui.Test.TabbedPresetsUI)
      state = QueryRunner.state(view.query, QueryRunner.default_params(view.query), 0, false)
      refute Map.has_key?(state, "presetCounts")
      refute Map.has_key?(state, "presetLabels")
    end

    test "the selected preset's count is the read's total" do
      {_titles, state} = run!(TicketTabsUI, %{"search" => "leak"})
      assert state["totalCount"] == 1
      assert state["presetCounts"]["open"] == state["totalCount"]

      {_titles, state} = run!(TicketTabsUI, %{"preset" => "mine"})
      assert state["presetCounts"]["mine"] == state["totalCount"]
      assert state["totalCount"] == 2
    end

    test "on a multi-table surface they are the table's own" do
      {components, data} = components(TicketTablesUI, authorize?: true, actor: @reader)

      assert data["query"]["tickets"]["presetCounts"] == %{"open" => 2, "closed" => 2}
      refute Map.has_key?(data["query"], "presetCounts")

      assert %{
               "component" => "presetTabs",
               "value" => %{"@path" => "/query/tickets/preset"},
               "counts" => %{"@path" => "/query/tickets/presetCounts"},
               "action" => %{"context" => %{"component" => "tickets"}}
             } = components["query_tickets_preset_tabs"]

      refute Map.has_key?(components, "query_preset_tabs")
    end
  end

  describe "a calendar" do
    alias AshA2ui.Test.Calendar.{CountedPresetUI, Event}

    defp event!(title, starts_on, status),
      do:
        Ash.create!(Event, %{title: title, starts_on: starts_on, status: status},
          authorize?: false
        )

    # The calendar's window is the table's, as the action handler runs it.
    defp calendar_run!(state) do
      [table] = ResolvedView.resolve(CountedPresetUI).tables
      {:ok, params} = QueryRunner.parse(table, %{"query" => state})
      {:ok, _records, state} = QueryRunner.run(table, params, authorize?: false)
      state
    end

    test "counts a preset that moves the window in the window it would show" do
      event!("Booked tomorrow", Date.add(Calendar.today(), 1), :booked)
      event!("Booked far away", ~D[2030-01-15], :booked)
      event!("Booked far away too", ~D[2030-01-16], :booked)
      event!("Confirmed far away", ~D[2030-01-20], :confirmed)

      away = %{"preset" => "", "window" => %{"anchor" => "2030-01-01", "preset" => ""}}

      # Choosing :booked would show tomorrow's month; :confirmed stays here.
      assert calendar_run!(away)["presetCounts"] == %{"booked" => 1, "confirmed" => 1}

      # On :booked, where the user took the window, it is counted there.
      followed = %{
        "preset" => "booked",
        "window" => %{"anchor" => "2030-01-01", "preset" => "booked"}
      }

      assert calendar_run!(followed)["presetCounts"] == %{"booked" => 2, "confirmed" => 1}
    end
  end

  describe "the manifest" do
    test "names each tab the admin catalog draws, and no picker" do
      manifest = Manifest.for_surface(TicketTabsUI, catalog: :admin_v1)
      [table] = manifest.tables

      assert table.query.preset_picker_label == nil

      tabs = Enum.filter(manifest.anchors, &(&1.kind == :tab))
      assert Enum.map(tabs, & &1.id) == ["table.tab.open", "table.tab.mine", "table.tab.closed"]

      assert %{
               drawn_by: :catalog,
               preset: :closed,
               label: "Closed",
               row: false,
               selector:
                 ~s([data-a2ui-preset-tabs="query_preset_tabs"] [data-a2ui-preset="closed"]),
               state: "/query/preset"
             } = List.last(tabs)

      assert manifest.locators.preset == %{attribute: "data-a2ui-preset", shadow: false}
    end

    test "scopes a tab to its table on a multi-table surface" do
      manifest = Manifest.for_surface(TicketTablesUI, catalog: :admin_v1)

      assert %{selector: selector, state: "/query/tickets/preset"} =
               Enum.find(manifest.anchors, &(&1.id == "tickets.tab.open"))

      assert selector ==
               ~s([data-a2ui-preset-tabs="query_tickets_preset_tabs"] [data-a2ui-preset="open"])
    end

    test "the basic catalog draws no tabs: the picker, and no tab anchors" do
      manifest = Manifest.for_surface(TicketTabsUI, catalog: :basic)

      assert hd(manifest.tables).query.preset_picker_label == "View"
      refute Enum.any?(manifest.anchors, &(&1.kind == :tab))
      refute Map.has_key?(manifest.locators, :preset)
    end
  end

  describe "the tabs, where the admin catalog does not draw them" do
    test "a timeline keeps the picker, a filterPicker bound to the counts" do
      {components, _data} = components(VisitTimelineTabsUI)

      refute Enum.any?(components, fn {_id, c} -> c["component"] == "presetTabs" end)

      assert %{"component" => "filterPicker", "counts" => %{"@path" => counts}} =
               Enum.find_value(components, fn {id, c} ->
                 String.ends_with?(id, "_preset_picker") && c
               end)

      assert String.ends_with?(counts, "/presetCounts")
      assert Manifest.for_surface(VisitTimelineTabsUI, catalog: :admin_v1).anchors == []
    end
  end

  describe "the tabs (admin catalog)" do
    test "stand over the grid in place of the picker, with the counts and the query event" do
      {components, data} = components(TicketTabsUI)

      assert components["query_preset_tabs"] == %{
               "id" => "query_preset_tabs",
               "component" => "presetTabs",
               "label" => "View",
               "options" => [
                 %{"label" => "Open", "value" => "open"},
                 %{"label" => "Mine", "value" => "mine"},
                 %{"label" => "Closed", "value" => "closed"}
               ],
               "value" => %{"@path" => "/query/preset"},
               "counts" => %{"@path" => "/query/presetCounts"},
               "action" => %{
                 "name" => "query",
                 "context" => %{
                   "query" => %{"@path" => "/query"},
                   "component" => "table",
                   "page" => 1
                 }
               }
             }

      refute Map.has_key?(components, "query_preset_picker")

      assert components["query_controls_body"]["children"] == [
               "query_search_input",
               "query_filter_priority",
               "query_apply_button"
             ]

      # The tabs come first in the table's children, then the controls.
      children =
        Enum.find_value(components, fn {_id, component} ->
          children = component["children"]
          if is_list(children) and "query_preset_tabs" in children, do: children
        end)

      assert children |> Enum.drop_while(&(&1 != "query_preset_tabs")) |> Enum.take(2) ==
               ["query_preset_tabs", "query_controls"]

      assert Map.has_key?(data["query"], "presetCounts")
    end

    test "a query with only presets gets the tabs and no controls card" do
      {components, _data} = components(fixture(quote(do: preset_display(:tabs))))

      assert components["query_preset_tabs"]["component"] == "presetTabs"
      refute Map.has_key?(components, "query_controls")
      refute Map.has_key?(components["query_preset_tabs"], "counts")
    end

    test "with counts and no tabs the picker is a filterPicker bound to the counts" do
      {components, _data} = components(TicketPickerUI)

      assert components["query_preset_picker"] == %{
               "id" => "query_preset_picker",
               "component" => "filterPicker",
               "label" => "View",
               "variant" => "mutuallyExclusive",
               "value" => %{"@path" => "/query/preset"},
               "counts" => %{"@path" => "/query/presetCounts"},
               "options" => [
                 %{"label" => "All", "value" => ""},
                 %{"label" => "Open", "value" => "open"},
                 %{"label" => "Closed", "value" => "closed"}
               ]
             }

      refute Map.has_key?(components, "query_preset_tabs")
    end

    test "what is sent is valid in the catalog" do
      for ui <- [TicketTabsUI, TicketPickerUI] do
        SchemaHelper.assert_valid_agent_messages(
          AshA2ui.Info.build_surface(ui, authorize?: false),
          catalogs: SchemaHelper.admin_catalogs()
        )
      end
    end

    test "a chosen tab reads the preset it names, at page 1, with fresh counts" do
      seed!()
      tabs = components(TicketTabsUI) |> elem(0) |> Map.fetch!("query_preset_tabs")

      # What the element sends: the action's context, its query carrying the
      # chosen preset at page 1.
      context =
        tabs["action"]["context"]
        |> Map.put("query", %{"preset" => "closed", "page" => 1, "search" => "leak"})

      assert {:ok, messages} =
               ActionHandler.handle(
                 TicketTabsUI,
                 Messages.call("query", "query_preset_tabs", context),
                 authorize?: true,
                 actor: @reader
               )

      assert Enum.map(value_at(messages, "/records"), & &1["title"]) == ["Leak in basement"]
      query = value_at(messages, "/query")
      assert query["preset"] == "closed"
      assert query["page"] == 1
      assert query["presetCounts"] == %{"open" => 1, "mine" => 2, "closed" => 1}
    end

    test "on a query that applies on change, its Apply button sends the query: the tabs have no action" do
      {components, _data} = components(TicketAutoTabsUI)

      assert %{"component" => "presetTabs"} = tabs = components["query_preset_tabs"]
      refute Map.has_key?(tabs, "action")
      assert Map.has_key?(components, "query_apply_button")

      SchemaHelper.assert_valid_agent_messages(
        AshA2ui.Info.build_surface(TicketAutoTabsUI, authorize?: false),
        catalogs: SchemaHelper.admin_catalogs()
      )
    end

    test "on a query that applies on change with nothing else to apply, the tabs send it" do
      {components, _data} =
        components(
          fixture(
            quote do
              preset_display(:tabs)
              apply_on_change(true)
            end
          )
        )

      refute Map.has_key?(components, "query_apply_button")
      assert %{"name" => "query"} = components["query_preset_tabs"]["action"]
    end
  end

  describe "the basic catalog" do
    setup do
      Application.put_env(:ash_a2ui, :catalog, :basic)
      :ok
    end

    test "keeps the picker for tabs, each preset's label bound to its label with its count" do
      {components, _data} = components(TicketTabsUI)

      refute Map.has_key?(components, "query_preset_tabs")

      assert %{"component" => "ChoicePicker", "options" => options} =
               components["query_preset_picker"]

      assert options == [
               %{"label" => %{"@path" => "/query/presetLabels/open"}, "value" => "open"},
               %{"label" => %{"@path" => "/query/presetLabels/mine"}, "value" => "mine"},
               %{"label" => %{"@path" => "/query/presetLabels/closed"}, "value" => "closed"}
             ]
    end

    test "a preset without a count is drawn by its plain label" do
      seed!()

      # Without an actor `:mine` cannot be read, so it is not counted.
      {_components, data} = components(TicketTabsUI, authorize?: true)

      assert data["query"]["presetLabels"] == %{
               "open" => "Open (2)",
               "mine" => "Mine",
               "closed" => "Closed (2)"
             }
    end

    test "All has no count, and what is sent is valid" do
      {components, _data} = components(TicketPickerUI)

      assert [%{"label" => "All", "value" => ""} | _counted] =
               components["query_preset_picker"]["options"]

      for ui <- [TicketTabsUI, TicketPickerUI] do
        ui
        |> AshA2ui.Info.build_surface(authorize?: false)
        |> Enum.each(&SchemaHelper.assert_valid_agent_message/1)
      end
    end
  end

  describe "compile-time checks" do
    test "counts and tabs need presets" do
      assert compile(quote(do: preset_counts(true)), quote(do: nil)) =~
               ~r/query :default preset_counts needs presets/

      assert compile(quote(do: preset_display(:tabs)), quote(do: nil)) =~
               ~r/query :default preset_display :tabs needs presets/
    end

    test "tabs need the picker they are drawn in place of" do
      assert compile(
               quote do
                 preset_display(:tabs)
                 preset_picker(false)
               end
             ) =~ ~r/preset_display :tabs draws the preset picker, which preset_picker false/
    end

    test "counts and tabs over presets compile cleanly" do
      assert compile(
               quote do
                 preset_display(:tabs)
                 preset_counts(true)
               end
             ) == ""
    end
  end

  defp value_at(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  @presets quote(
             do:
               (
                 preset :open do
                   filter status: :open
                 end

                 preset :closed do
                   filter status: :closed
                 end
               )
           )

  defp fixture_module(query_body, presets) do
    name = Module.concat(__MODULE__, :"Fixture#{System.unique_integer([:positive])}")

    Module.create(
      name,
      quote do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.TabTicket

          query :default do
            sortable [:title]
            unquote(query_body)
            unquote(presets)
          end

          component :table do
            fields [:title, :status]
            query :default
          end
        end
      end,
      Macro.Env.location(__ENV__)
    )

    name
  end

  defp fixture(query_body), do: fixture_module(query_body, @presets)

  defp compile(query_body, presets \\ @presets) do
    capture_io(:stderr, fn -> fixture_module(query_body, presets) end)
  end
end
