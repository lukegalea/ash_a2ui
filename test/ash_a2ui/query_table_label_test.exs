defmodule AshA2ui.QueryTableLabelTest do
  @moduledoc """
  A preset's `table_label` names the table while the preset is selected
  (admin catalog 3.97): the `/query` state carries it as `"tableLabel"`, the
  dataGrid's label and the basic heading bind to it, and a query without the
  option sends what it did. The compile-time checks: every preset or none,
  and a `default_preset`.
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
    TicketNamedTablesUI,
    TicketNamedTabsUI,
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
    test "the dataGrid's label binds the query state's tableLabel" do
      {components, data} = components(TicketNamedTabsUI)

      assert components["data_grid"]["label"] == %{"@path" => "/query/tableLabel"}
      assert data["query"]["tableLabel"] == "Open tickets"
    end

    test "a query without the option keeps the literal label" do
      {components, data} = components(TicketTabsUI)

      assert is_binary(components["data_grid"]["label"])
      refute Map.has_key?(data["query"], "tableLabel")
    end

    test "on a surface of several tables, each table's name is under its own query" do
      {components, data} = components(TicketNamedTablesUI)

      assert components["data_grid_tickets"]["label"] == %{"@path" => "/query/tickets/tableLabel"}
      assert data["query"]["tickets"]["tableLabel"] == "Open tickets"
      assert is_binary(components["data_grid_all_tickets"]["label"])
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
      for ui <- [TicketNamedTabsUI, TicketNamedTablesUI] do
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

    test "a query without the option keeps the literal heading, and what is sent is valid" do
      {components, _data} = components(TicketTabsUI)
      assert "## " <> _name = components["table_heading"]["text"]

      TicketNamedTabsUI
      |> AshA2ui.Info.build_surface(authorize?: false)
      |> Enum.each(&SchemaHelper.assert_valid_agent_message/1)
    end
  end

  test "the names are metadata to translate" do
    texts = TicketNamedTabsUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))

    assert "Open tickets" in texts
    assert "Closed tickets" in texts
  end

  describe "compile-time checks" do
    test "every preset names the table or none does" do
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

      assert compile(quote(do: default_preset(:open)), presets) =~
               ~r/preset :closed of query :default: declares no table_label, but \[:open\] do/
    end

    test "presets that name the table need a default_preset" do
      assert compile(quote(do: nil), named_presets()) =~
               ~r/query :default has presets with a table_label but no default_preset/
    end

    test "every preset naming the table, with a default_preset, compiles cleanly" do
      assert compile(quote(do: default_preset(:open)), named_presets()) == ""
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
