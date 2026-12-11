defmodule AshA2ui.TableHideWhenEmptyTest do
  @moduledoc """
  `hide_when_empty` on a table: the table, its heading included, is left
  out of the surface while its read returns no rows, and comes back when a
  re-read returns some.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{Appointment, Clinic, Messages, OptionalVisitsUI, Owner, SchemaHelper}

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      for resource <- [Appointment, Clinic, Owner], do: Ets.stop(resource)
    end)

    ada = Ash.create!(Owner, %{name: "Ada", email: "ada@example.com"}, authorize?: false)
    bob = Ash.create!(Owner, %{name: "Bob", email: "bob@example.com"}, authorize?: false)
    Ash.create!(Appointment, %{title: "Checkup", owner_id: ada.id}, authorize?: false)
    %{ada: ada, bob: bob}
  end

  defp build(catalog, owner) do
    Application.put_env(:ash_a2ui, :catalog, catalog)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(OptionalVisitsUI,
        authorize?: false,
        context_state: %{"owner" => %{"search" => "", "value" => owner.id, "label" => "x"}}
      )

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  describe "admin catalog" do
    test "the grid sits in a zero-or-one List over the table's rows sentinel", %{ada: ada} do
      {components, data} = build(:admin_v1, ada)

      assert "table_gate_visits" in components["root"]["children"]
      refute "data_grid_visits" in components["root"]["children"]

      assert components["table_gate_visits"] == %{
               "id" => "table_gate_visits",
               "component" => "List",
               "children" => %{
                 "componentId" => "table_gate_visits_body",
                 "path" => "/_rows_visible_visits"
               },
               "@catalogId" => components["table_gate_visits"]["@catalogId"]
             }

      assert components["table_gate_visits_body"]["children"] == ["data_grid_visits"]
      assert components["data_grid_visits"]["heading"] == "Visits"

      assert data["_rows_visible_visits"] == [%{"id" => "on"}]
    end

    test "an owner with no visits: the sentinel is empty, the other table stays", %{bob: bob} do
      {components, data} = build(:admin_v1, bob)

      assert data["_rows_visible_visits"] == []
      assert data["_empty_visible_visits"] == [%{"id" => "on"}]

      # A table without the option has no gate and no sentinel.
      assert "data_grid_all_visits" in components["root"]["children"]
      refute Map.has_key?(components, "table_gate_all_visits")
      refute Map.has_key?(data, "_rows_visible_all_visits")
    end
  end

  test "basic catalog: the gate holds the table's heading, rows and empty state", %{bob: bob} do
    {components, data} = build(:basic, bob)

    assert "table_gate_visits" in components["root"]["children"]
    body = components["table_gate_visits_body"]["children"]

    assert "table_heading_visits" in body
    assert "table_visits_card_heading" in body
    assert "records_list_visits" in body
    assert "empty_state_visits" in body
    refute "table_heading_visits" in components["root"]["children"]

    assert data["_rows_visible_visits"] == []
  end

  test "a re-read rewrites the sentinel: the table comes back with rows", %{ada: ada, bob: bob} do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    select = fn owner ->
      {:ok, messages} =
        ActionHandler.handle(
          OptionalVisitsUI,
          Messages.call("context_select", "optional_visits", %{
            "context" => "owner",
            "value" => owner.id
          }),
          authorize?: false
        )

      Enum.find_value(messages, fn
        %{"updateDataModel" => %{"path" => "/_rows_visible_visits", "value" => value}} -> value
        %{"updateDataModel" => %{"path" => "/", "value" => %{"_rows_visible_visits" => v}}} -> v
        _other -> nil
      end)
    end

    assert select.(bob) == []
    assert select.(ada) == [%{"id" => "on"}]
  end

  describe "compile-time checks" do
    test "on a detail card" do
      assert capture_io(:stderr, fn ->
               defmodule HideWhenEmptyOnDetail do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Owner

                   context :owner do
                     resource AshA2ui.Test.Owner
                     picker false
                   end

                   component :detail, :card do
                     context :owner
                     fields [:name]
                     hide_when_empty true
                   end
                 end
               end
             end) =~ ~r/hide_when_empty but it is only valid on :table components/
    end

    test "with a query that searches" do
      assert capture_io(:stderr, fn ->
               defmodule HideWhenEmptyWithSearch do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Appointment

                   query :visits do
                     search_fields [:title]
                   end

                   component :table do
                     fields [:title]
                     query :visits
                     hide_when_empty true
                   end
                 end
               end
             end) =~ ~r/hide_when_empty with query :visits, which has search, filters or presets/
    end

    test "with display :calendar" do
      assert capture_io(:stderr, fn ->
               defmodule HideWhenEmptyOnCalendar do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Appointment

                   query :visits do
                     page_size 50
                   end

                   component :table do
                     fields [:title]
                     query :visits
                     display :calendar
                     date_field :scheduled_for
                     hide_when_empty true
                   end
                 end
               end
             end) =~ ~r/hide_when_empty with display :calendar/
    end
  end
end
