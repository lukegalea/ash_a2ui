defmodule AshA2ui.PageShapeTest.ShapedUI do
  @moduledoc "Fixture surface that fits its window, and whose columns say what they are for (admin catalog 3.72)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BucketWord
    surface_id "shaped"
    page_flow :fit

    context :word_ctx do
      resource AshA2ui.Test.BucketWord
      option_label :word
    end

    component :table do
      fields [:word]
      read_action :read
    end

    component :detail, :pair do
      context :word_ctx
      fields [:word]
    end

    component :detail, :verdict do
      context :word_ctx
      fields [:state]
    end

    layout :review do
      column :queue, components: [:table], purpose: :watch
      column :record, weight: 2, expanded: true, components: [:pair], purpose: :evidence
      column :decision, components: [:verdict]
    end
  end
end

defmodule AshA2ui.PageShapeTest do
  @moduledoc """
  How a page uses its window (`page_flow`) and what a column is for
  (`purpose`), admin catalog 3.72: what is sent, what is sent without them,
  and what does not compile.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.Info
  alias AshA2ui.PageShapeTest.ShapedUI
  alias AshA2ui.Test.WorkSurfaceUI

  defp components(ui, catalog \\ :admin_v1) do
    ui
    |> Info.build_surface(authorize?: false, catalog: catalog)
    |> Enum.find_value(& &1["createSurface"])
    |> Map.fetch!("components")
    |> Map.new(&{&1["id"], &1})
  end

  test "the page and its columns say how the page uses its window" do
    assert %{"root" => root, "layout_review" => split} = components(ShapedUI)
    assert {root["flow"], split["flow"]} == {"fit", "fit"}
  end

  test "a column says what it is for, and one that does not sends nothing" do
    assert %{"layout_review" => %{"columns" => columns}} = components(ShapedUI)
    assert Enum.map(columns, & &1["purpose"]) == ["watch", "evidence", nil]
    refute Map.has_key?(List.last(columns), "purpose")
  end

  test "a surface that says neither sends neither" do
    assert %{"root" => root, "layout_review" => split} = components(WorkSurfaceUI)
    refute Map.has_key?(root, "flow")
    refute Map.has_key?(split, "flow")
    refute Enum.any?(split["columns"], &Map.has_key?(&1, "purpose"))
  end

  test "the basic catalog reads neither" do
    sent = ShapedUI |> components(:basic) |> Jason.encode!()
    refute sent =~ ~s("flow")
    refute sent =~ "purpose"
  end

  test "a surface with a document pane takes no page flow" do
    assert output("""
           page_flow :page

           document_pane :source do
             context :word_ctx
             source :word
           end
           """) =~ "a document_pane follows the window by itself"
  end

  test "a section nav is for a page that scrolls" do
    nav = ~s(section_nav do\n nav_item :proof, label: "Proof", anchor: "proof"\n end)

    assert output("page_flow :fit\n" <> nav) =~ "a section_nav goes through a page that scrolls"
    refute output("page_flow :page\n" <> nav) =~ "section_nav"
  end

  defp output(body) do
    module = "AshA2ui.PageShapeTest.Refused#{System.unique_integer([:positive])}"

    Warnings.capture(fn ->
      Code.compile_string("""
      defmodule #{module} do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.BucketWord

          context :word_ctx do
            resource AshA2ui.Test.BucketWord
            option_label :word
          end

          component :detail, :proof do
            section "Proof"
            context :word_ctx
            fields [:word]
          end

          #{body}
        end
      end
      """)
    end)
  end
end
