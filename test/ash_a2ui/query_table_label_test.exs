defmodule AshA2ui.QueryTableLabelTest do
  @moduledoc """
  A preset's `table_label` names the table while the preset is selected
  (admin catalog 3.97): the `/query` state carries it as `"tableLabel"`, the
  dataGrid's `presetLabel` binds to it beside its literal `label`, a preset
  without one keeps the table's own name, and a query without the option
  sends what it did. The basic heading binds only when every state has a
  name. The compile-time checks: a name has words, a named query is the
  query of one table, drawn as a grid.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.ActionHandler
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.QueryRunner
  alias AshA2ui.ResolvedView
  alias AshA2ui.Test.Warnings

  alias AshA2ui.Test.{
    Messages,
    SchemaHelper,
    TabTicket,
    TicketNamedNoDefaultUI,
    TicketNamedTablesUI,
    TicketNamedTabsUI,
    TicketPartlyNamedTabsUI,
    TicketTabsUI
  }

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
    :ok
  end

  def translate("Open tickets", _bindings, "fr"), do: "Tickets ouverts"
  def translate("Closed tickets", _bindings, "fr"), do: "Tickets fermés"
  def translate(_msgid, _bindings, _locale), do: nil

  defp components(ui, opts \\ [authorize?: false]) do
    [%{"createSurface" => %{"components" => components, "dataModel" => data}}] =
      AshA2ui.Info.build_surface(ui, opts)

    {Map.new(components, &{&1["id"], &1}), data}
  end

  defp state(ui, query_state) do
    view = ResolvedView.resolve(ui)
    {:ok, params} = QueryRunner.parse(view, %{"query" => query_state})
    {:ok, _records, state} = QueryRunner.run(view, params, authorize?: false)
    state
  end

  defp value_at(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  describe "the query state" do
    test "names the table after the selected preset, the default one first" do
      assert state(TicketNamedTabsUI, %{})["tableLabel"] == "Open tickets"
      assert state(TicketNamedTabsUI, %{"preset" => "closed"})["tableLabel"] == "Closed tickets"
    end

    test "a query whose presets name no table has no tableLabel" do
      refute Map.has_key?(state(TicketTabsUI, %{}), "tableLabel")
    end

    test "the name is translated like a label" do
      {_components, data} =
        components(TicketNamedTabsUI,
          authorize?: false,
          locale: "fr",
          gettext_fn: {__MODULE__, :translate}
        )

      assert data["query"]["tableLabel"] == "Tickets ouverts"
    end
  end

  describe "the admin catalog" do
    test "the dataGrid keeps its literal label and binds presetLabel to tableLabel" do
      {components, data} = components(TicketNamedTabsUI)

      assert is_binary(components["data_grid"]["label"])
      assert components["data_grid"]["presetLabel"] == %{"@path" => "/query/tableLabel"}
      assert data["query"]["tableLabel"] == "Open tickets"
    end

    test "a query without the option sends no presetLabel" do
      {components, data} = components(TicketTabsUI)

      assert is_binary(components["data_grid"]["label"])
      refute Map.has_key?(components["data_grid"], "presetLabel")
      refute Map.has_key?(data["query"], "tableLabel")
    end

    test "a preset without a name leaves tableLabel empty, so the table keeps its own label" do
      {components, data} = components(TicketPartlyNamedTabsUI)

      assert components["data_grid"]["presetLabel"] == %{"@path" => "/query/tableLabel"}
      assert data["query"]["tableLabel"] == ""

      assert state(TicketPartlyNamedTabsUI, %{"preset" => "closed"})["tableLabel"] ==
               "Closed tickets"
    end

    test "on a surface of several tables, each table's name is under its own query" do
      {components, data} = components(TicketNamedTablesUI)

      assert components["data_grid_tickets"]["presetLabel"] == %{
               "@path" => "/query/tickets/tableLabel"
             }

      assert data["query"]["tickets"]["tableLabel"] == "Open tickets"
      refute Map.has_key?(components["data_grid_all_tickets"], "presetLabel")
    end

    test "choosing a tab writes the chosen preset's name" do
      Ash.create!(TabTicket, %{title: "Leak", status: :closed}, authorize?: false)
      tabs = components(TicketNamedTabsUI) |> elem(0) |> Map.fetch!("query_preset_tabs")

      context =
        tabs["action"]["context"]
        |> Map.put("query", %{"preset" => "closed", "page" => 1})

      assert {:ok, messages} =
               ActionHandler.handle(
                 TicketNamedTabsUI,
                 Messages.call("query", "query_preset_tabs", context),
                 authorize?: false
               )

      assert value_at(messages, "/query")["tableLabel"] == "Closed tickets"
    end

    test "what is sent is valid in the catalog" do
      for ui <- [TicketNamedTabsUI, TicketNamedTablesUI, TicketPartlyNamedTabsUI] do
        SchemaHelper.assert_valid_agent_messages(
          AshA2ui.Info.build_surface(ui, authorize?: false),
          catalogs: SchemaHelper.admin_catalogs()
        )
      end
    end
  end

  describe "the basic catalog" do
    setup do
      ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :basic)
      :ok
    end

    test "the table's heading binds the query state's tableLabel" do
      {components, _data} = components(TicketNamedTabsUI)

      assert components["table_heading"]["text"] == %{
               "@call" => "formatString",
               "args" => %{"value" => "## ${/query/tableLabel}"}
             }
    end

    test "a query without the option, or with a preset without a name, keeps the literal heading" do
      for ui <- [TicketTabsUI, TicketPartlyNamedTabsUI] do
        {components, _data} = components(ui)
        assert "## " <> _name = components["table_heading"]["text"]
      end
    end

    test "every preset named but no default_preset: the All state has no name, the heading stays literal" do
      {components, data} = components(TicketNamedNoDefaultUI)

      assert "## " <> _name = components["table_heading"]["text"]
      assert data["query"]["preset"] == ""
      assert data["query"]["tableLabel"] == ""
    end

    test "what is sent is valid" do
      for ui <- [TicketNamedTabsUI, TicketPartlyNamedTabsUI, TicketNamedNoDefaultUI] do
        ui
        |> AshA2ui.Info.build_surface(authorize?: false)
        |> Enum.each(&SchemaHelper.assert_valid_agent_message/1)
      end
    end
  end

  test "the names are metadata to translate" do
    texts = TicketNamedTabsUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))

    assert "Open tickets" in texts
    assert "Closed tickets" in texts
  end

  test "the manifest names the table by its own label" do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
    [table] = AshA2ui.Manifest.for_surface(TicketNamedTabsUI).tables

    assert is_binary(table.label)
    refute table.label in ["Open tickets", "Closed tickets"]
  end

  describe "compile-time checks" do
    test "a table_label is not blank" do
      presets =
        quote do
          preset :open do
            filter(status: :open)
            table_label("  ")
          end
        end

      assert compile(quote(do: nil), presets) =~
               ~r/preset :open of query :default: table_label is blank/
    end

    test "a preset may leave its name out, and no default_preset is needed" do
      presets =
        quote do
          preset :open do
            filter(status: :open)
            table_label("Open tickets")
          end

          preset :closed do
            filter(status: :closed)
          end
        end

      assert compile(quote(do: nil), presets) == ""
    end

    test "every preset naming the table, with a default_preset, compiles cleanly" do
      assert compile(quote(do: default_preset(:open)), named_presets()) == ""
    end

    test "a named query is the query of one table" do
      tables =
        quote do
          component :table, :a do
            fields([:title, :status])
            query(:default)
          end

          component :table, :b do
            fields([:title, :status])
            query(:default)
          end
        end

      assert compile_ui(AshA2ui.Test.TabTicket, named_query(), tables) =~
               ~r/query :default has presets with a table_label, which names one table, but it is the query of 2 tables/
    end

    test "a calendar's query names no table" do
      query =
        quote do
          query :default do
            default_preset(:booked)

            preset :booked do
              filter(status: :booked)
              table_label("Booked events")
            end
          end
        end

      table =
        quote do
          component :table, :schedule do
            fields([:title, :status, :starts_on])
            display(:calendar)
            date_field(:starts_on)
            granularity(:month)
            query(:default)
          end
        end

      assert compile_ui(AshA2ui.Test.Calendar.Event, query, table) =~
               ~r/query :default has presets with a table_label, but it is the query of a display :calendar table/
    end

    test "a board's or a sectioned table's query names no table" do
      query =
        quote do
          query :default do
            sortable([:name])

            preset :all do
              read_action(:read)
              table_label("Every task")
            end
          end
        end

      board =
        quote do
          component :table, :board do
            fields([:name, :priority, :status])
            display(:board)
            query(:default)

            row_layout do
              title(:name)
            end

            sections do
              scope_by(:status)
              values([:open, :claimed])
            end
          end
        end

      sectioned =
        quote do
          component :table, :tasks do
            fields([:name, :status])
            query(:default)

            sections do
              scope_by(:status)
              values([:open, :claimed])
            end
          end
        end

      assert compile_ui(AshA2ui.Test.BoardTask, query, board) =~
               ~r/it is the query of a display :board table/

      assert compile_ui(AshA2ui.Test.BoardTask, query, sectioned) =~
               ~r/it is the query of a sectioned table/
    end

    test "a matrix's query names no table" do
      query =
        quote do
          query :default do
            preset :late do
              read_action(:late)
              table_label("Late stock")
            end
          end
        end

      matrix =
        quote do
          component :table, :matrix do
            display(:matrix)
            fields([:shelf, :week, :checked])
            read_action(:late)
            row_field(:shelf)
            column_field(:week)
            cell_field(:checked)
            query(:default)
          end
        end

      assert compile_ui(AshA2ui.Test.Stock.Item, query, matrix) =~
               ~r/it is the query of a display :matrix table/
    end
  end

  defp named_presets do
    quote do
      preset :open do
        filter(status: :open)
        table_label("Open tickets")
      end

      preset :closed do
        filter(status: :closed)
        table_label("Closed tickets")
      end
    end
  end

  defp named_query do
    quote do
      query :default do
        sortable([:title])
        default_preset(:open)
        unquote(named_presets())
      end
    end
  end

  defp compile_ui(resource, query, components) do
    Warnings.capture(fn ->
      Module.create(
        Module.concat(__MODULE__, :"Ui#{System.unique_integer([:positive])}"),
        quote do
          use AshA2ui.Standalone

          a2ui do
            for_resource unquote(resource)
            unquote(query)
            unquote(components)
          end
        end,
        Macro.Env.location(__ENV__)
      )
    end)
  end

  defp compile(query_body, presets) do
    Warnings.capture(fn ->
      Module.create(
        Module.concat(__MODULE__, :"Fixture#{System.unique_integer([:positive])}"),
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
    end)
  end
end
