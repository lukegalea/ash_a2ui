defmodule AshA2ui.EncoderSplitViewTest do
  @moduledoc """
  The `splitView` emission (admin catalog 3.13): the split view carries one
  column per declared column with the exact `childIds` slices, the root
  lists it once in the first placed entry's place, the basic catalog leaves
  it out, and the manifest names each column as a tab anchor.
  """

  use ExUnit.Case, async: false

  alias AshA2ui.Test.WorkSurfaceUI

  defp payload(catalog, ui \\ WorkSurfaceUI) do
    Application.put_env(:ash_a2ui, :catalog, catalog)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)

    ui
    |> AshA2ui.Info.build_surface(authorize?: false)
    |> Enum.find_value(& &1["createSurface"])
  end

  defp components(catalog, ui \\ WorkSurfaceUI) do
    payload(catalog, ui)
    |> Map.fetch!("components")
    |> Map.new(&{&1["id"], &1})
  end

  test "a retained inspector column carries its preset and context" do
    split = components(:admin_v1, AshA2ui.Test.InspectSurfaceUI)["layout_inspect"]
    record = Enum.find(split["columns"], &(&1["name"] == "record"))

    assert record["preset"] == "retained_inspector"
    assert record["context"] == "word_ctx"
    assert Enum.find(split["columns"], &(&1["name"] == "queue"))["preset"] == nil
  end

  test "the admin payload carries one splitView with the declared columns" do
    split = components(:admin_v1)["layout_review"]

    assert split["component"] == "splitView"
    assert %{"columns" => columns} = split

    assert Enum.map(columns, & &1["name"]) ==
             [:queue, :record, :evidence] |> Enum.map(&to_string/1)

    assert Enum.map(columns, & &1["id"]) == [
             "layout_review_queue",
             "layout_review_record",
             "layout_review_evidence"
           ]

    assert Enum.count(columns, & &1["expanded"]) == 1

    [record] = Enum.filter(columns, & &1["expanded"])
    assert record["weight"] == 2
    assert record["childIds"] == ["detail_pair"]

    evidence = Enum.find(columns, &(&1["name"] == "evidence"))
    # The `:evidence` detail sits in a declared section: its placed id is
    # the section wrapper's, and the report beside it keeps its own.
    assert evidence["childIds"] == ["section_evidence", "report_counts"]

    queue = Enum.find(columns, &(&1["name"] == "queue"))
    assert queue["min"] == 280
    assert queue["collapse"] == false
    assert "context_word_ctx" in queue["childIds"]
  end

  test "the split view's children list every placed id in column order" do
    split = components(:admin_v1)["layout_review"]
    placed = Enum.flat_map(split["columns"], & &1["childIds"])

    assert split["children"] == placed
  end

  test "the root lists the split view once in the first placed entry's place" do
    payload = payload(:admin_v1)
    root = payload["components"] |> Map.new(&{&1["id"], &1}) |> Map.fetch!("root")

    assert Enum.count(root["children"], &(&1 == "layout_review")) == 1

    split = components(:admin_v1)["layout_review"]
    placed = Enum.flat_map(split["columns"], & &1["childIds"])

    # The other placed entries are not in the root: they render inside the
    # split view.
    refute Enum.any?(tl(placed), &(&1 in root["children"]))
  end

  test "the split view binds the first named context as activateOn" do
    split = components(:admin_v1)["layout_review"]

    assert split["activateOn"] == %{"@path" => "/context/word_ctx/value"}
    # 3.22: while nothing is selected the surface opens on the column that
    # names the context — the list beside the record.
    assert split["listColumn"] == "queue"
  end

  test "a layout whose columns name no context carries no listColumn" do
    defmodule ContextlessLayoutUI do
      @moduledoc false
      use AshA2ui.Standalone

      a2ui do
        for_resource AshA2ui.Test.BucketWord
        surface_id "contextless_layout"

        component :table do
          fields [:word, :state]
          read_action :read
        end

        component :detail, :pair do
          context :word_ctx
          fields [:word]
        end

        context :word_ctx do
          resource AshA2ui.Test.BucketWord
          option_label :word
          picker false
        end

        layout :browse do
          column :list, weight: 1, components: [:table]
          column :record, weight: 2, expanded: true, components: [:pair]
        end
      end
    end

    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)

    assert surface =
             ContextlessLayoutUI
             |> AshA2ui.Info.build_surface(authorize?: false)
             |> Enum.find_value(& &1["createSurface"])

    split = Enum.find(surface["components"], &(&1["component"] == "splitView"))
    assert split["columns"] |> Enum.map(& &1["name"]) == ["list", "record"]
    refute Map.has_key?(split, "listColumn")
    refute Map.has_key?(split, "activateOn")
  end

  test "the basic catalog carries no splitView" do
    refute Map.has_key?(components(:basic), "layout_review")
  end

  test "the manifest marks each column as a tab anchor" do
    manifest = AshA2ui.Manifest.for_surface(WorkSurfaceUI)

    anchors =
      for %{id: id} = anchor <- manifest.anchors, String.starts_with?(id, "l.tab."), do: anchor

    assert Enum.map(anchors, & &1.id) == ["l.tab.queue", "l.tab.record", "l.tab.evidence"]
    assert Enum.all?(anchors, &(&1.kind == :tab))
    assert Enum.all?(anchors, &(&1.drawn_by == :catalog))

    assert Enum.map(anchors, & &1.selector) == [
             ~s([data-a2ui-tab="queue"]),
             ~s([data-a2ui-tab="record"]),
             ~s([data-a2ui-tab="evidence"])
           ]

    assert Enum.map(anchors, & &1.label) == ["Queue", "Record", "Evidence"]
  end

  test "a surface without a layout has no column anchors" do
    manifest = AshA2ui.Manifest.for_surface(AshA2ui.Test.BucketWordsUI)

    refute Enum.any?(manifest.anchors, &String.starts_with?(&1.id, "l.tab."))
  end
end
