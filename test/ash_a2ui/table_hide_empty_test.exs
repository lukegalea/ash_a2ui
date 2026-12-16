defmodule AshA2ui.TableHideEmptyTest do
  @moduledoc """
  Catalog 3.87: a table's `hide_empty` fields are left out of a row where they have no
  value. The column carries `hideEmpty`; the renderer leaves out the caption and the value
  on a card or a list row, and draws a blank cell in a table (`test/js/ash_admin_grid_layouts.test.mjs`
  and the dataGrid stories).
  """

  # Not async: the catalog is an application setting, and capture_io(:stderr) a global device.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Test.{Appointment, SchemaHelper, Surface}

  defmodule DueUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource AshA2ui.Test.Appointment

      component :table do
        fields [:title, :status, :scheduled_for]
        hide_empty [:scheduled_for]

        row_layout do
          title :title
          meta [:status, :scheduled_for]
        end
      end
    end
  end

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Appointment)
    end)

    Ash.create!(Appointment, %{title: "Not yet booked"}, authorize?: false)

    Ash.create!(Appointment, %{title: "Booked", scheduled_for: ~U[2026-12-20 09:00:00Z]},
      authorize?: false
    )

    :ok
  end

  defp columns(catalog) do
    Application.put_env(:ash_a2ui, :catalog, catalog)
    surface = AshA2ui.Info.build_surface(DueUI, authorize?: false)
    opts = if catalog == :admin_v1, do: [catalogs: SchemaHelper.admin_catalogs()], else: []
    SchemaHelper.assert_valid_agent_messages(surface, opts)

    case Enum.find(
           Map.values(Surface.components_by_id(surface)),
           &(&1["component"] == "dataGrid")
         ) do
      nil -> nil
      grid -> Map.new(grid["columns"], &{&1["path"], &1})
    end
  end

  test "the column of a field the table leaves out where it is empty says so, and only that one" do
    columns = columns(:admin_v1)

    assert columns["scheduled_for"]["hideEmpty"] == true
    refute Map.has_key?(columns["title"], "hideEmpty")
    refute Map.has_key?(columns["status"], "hideEmpty")
  end

  test "the basic catalog has no grid to say it to, and its payload is valid as before" do
    assert columns(:basic) == nil
  end

  test "a surface written as data says it too, and the table's own DSL reads back with it" do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    spec = %{
      "resource" => "Appointment",
      "components" => [
        %{
          "kind" => "table",
          "fields" => ["title", "scheduled_for"],
          "hide_empty" => ["scheduled_for"],
          "row_layout" => %{"title" => "title", "meta" => ["scheduled_for"]}
        }
      ]
    }

    assert {:ok, surface} =
             Dynamic.resolve(spec, allowlist: Dynamic.allowlist([Appointment]))

    messages = Dynamic.build_surface(surface, authorize?: false)

    grid =
      Enum.find(Map.values(Surface.components_by_id(messages)), &(&1["component"] == "dataGrid"))

    assert Enum.find(grid["columns"], &(&1["path"] == "scheduled_for"))["hideEmpty"] == true

    assert {:ok, imported, _rejections} = Importer.import(DueUI)
    assert [%{"hide_empty" => ["scheduled_for"]}] = imported["components"]
  end

  describe "refused" do
    test "on a table that draws its records as a board, a calendar or a timeline" do
      assert capture_io(:stderr, fn ->
               defmodule OnBoard do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Appointment

                   component :table do
                     display :board
                     fields [:title, :status, :scheduled_for]
                     hide_empty [:scheduled_for]

                     row_layout do
                       title :title
                     end

                     sections do
                       scope_by :status
                       values [:scheduled, :completed]
                     end
                   end
                 end
               end
             end) =~ ~r/hide_empty is not valid on a table with display :board/
    end

    test "naming the row layout's title, which a row always shows" do
      assert capture_io(:stderr, fn ->
               defmodule OnTitle do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Appointment

                   component :table do
                     fields [:title, :status]
                     hide_empty [:title]

                     row_layout do
                       title :title
                     end
                   end
                 end
               end
             end) =~ ~r/hide_empty names :title, the row layout's title/
    end

    test "naming a field the table does not show" do
      assert capture_io(:stderr, fn ->
               defmodule NotShown do
                 @moduledoc false
                 use AshA2ui.Standalone

                 a2ui do
                   for_resource AshA2ui.Test.Appointment

                   component :table do
                     fields [:title]
                     hide_empty [:scheduled_for]
                   end
                 end
               end
             end) =~ ~r/hide_empty names :scheduled_for, which is not one of the table's fields/
    end
  end
end
