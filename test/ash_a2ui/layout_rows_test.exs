defmodule AshA2ui.LayoutRowsTest.RowsUI do
  @moduledoc """
  Fixture surface for a `layout` of two rows (admin catalog 3.50): a queue
  beside its record, and a detail beside a report below them. The second
  row's first column is declared between the first row's two, so a test can
  tell declared order from row order.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BucketWord
    surface_id "work_surface_rows"

    context :word_ctx do
      resource AshA2ui.Test.BucketWord
      option_label :word
      option_search [:word]
    end

    component :table do
      fields [:word, :state]
      read_action :read
      select_context :word_ctx
    end

    component :detail, :pair do
      context :word_ctx
      fields [:word]
    end

    component :detail, :evidence do
      section "Proof"
      context :word_ctx
      fields [:state]
    end

    component :report, :counts do
      action :count_report
      params [:up_to]
      fields [:word, :length]
    end

    layout :review do
      column :queue, weight: 1, min: 280, components: [:table], contexts: [:word_ctx]
      column :evidence, row: 2, weight: 2, components: [:evidence]
      column :record, weight: 2, expanded: true, components: [:pair]
      column :totals, row: 2, weight: 1, min: 240, components: [:counts]
    end
  end
end

defmodule AshA2ui.LayoutRowsTest do
  @moduledoc """
  A `layout` of two rows (admin catalog 3.50): what compiles, what the
  split view carries, and that a layout of one row sends nothing new.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.LayoutRowsTest.RowsUI
  alias AshA2ui.Test.SchemaHelper
  alias AshA2ui.Test.WorkSurfaceUI

  # Compiles a surface with six details, `a` to `f`, and the given columns.
  # Returns what the compiler printed.
  defp compile(columns) do
    name = "AshA2ui.LayoutRowsTest.Surface#{System.unique_integer([:positive])}"

    details =
      for key <- ~w(a b c d e f g) do
        "component :detail, :#{key} do\ncontext :word_ctx\nfields [:word]\nend\n"
      end

    source = """
    defmodule #{name} do
      use AshA2ui.Standalone

      a2ui do
        for_resource AshA2ui.Test.BucketWord

        context :word_ctx do
          resource AshA2ui.Test.BucketWord
          option_label :word
        end

        #{details}

        layout :review do
          #{Enum.join(columns, "\n")}
        end
      end
    end
    """

    Warnings.capture(fn -> Code.compile_string(source) end)
  end

  defp column(key, opts \\ []) do
    "column :#{key}_column, #{inspect(Keyword.merge([components: [key]], opts))}"
  end

  defp split(ui) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
    messages = AshA2ui.Info.build_surface(ui, authorize?: false)

    SchemaHelper.assert_valid_agent_messages(messages, catalogs: SchemaHelper.admin_catalogs())

    messages
    |> Enum.find_value(& &1["createSurface"])
    |> Map.fetch!("components")
    |> Enum.find(&(&1["component"] == "splitView"))
  end

  describe "what compiles" do
    test "two rows of three, six columns" do
      assert compile([
               column(:a, expanded: true),
               column(:b),
               column(:c),
               column(:d, row: 2),
               column(:e, row: 2),
               column(:f, row: 2)
             ]) == ""
    end

    test "a row of one column beside another row, above or below" do
      assert compile([column(:a, expanded: true), column(:b, row: 2), column(:c, row: 2)]) == ""
      assert compile([column(:a), column(:b), column(:c, row: 2, expanded: true)]) == ""
      assert compile([column(:a), column(:b, row: 2, expanded: true)]) == ""
    end

    test "an explicit row: 1 is the default" do
      assert compile([column(:a, row: 1, expanded: true), column(:b)]) == ""
    end
  end

  describe "what does not compile" do
    test "a third row" do
      assert compile([column(:a, expanded: true), column(:b), column(:c, row: 3)]) =~
               "a layout has at most two rows, got `row: 3`"
    end

    for row <- [0, -1, 1.5, nil, "2"] do
      test "row: #{inspect(row)}, which is not a whole number from 1 up" do
        assert_raise Spark.Error.DslError, ~r/invalid value for :row option/, fn ->
          compile([column(:a, expanded: true), column(:b, row: unquote(row))])
        end
      end
    end

    test "every column in row 2" do
      assert compile([column(:a, row: 2, expanded: true), column(:b, row: 2)]) =~
               "a layout's first row is row 1"
    end

    test "four columns in a row" do
      assert compile([
               column(:a, expanded: true),
               column(:b, row: 2),
               column(:c, row: 2),
               column(:d, row: 2),
               column(:e, row: 2)
             ]) =~ "a row of a layout has at most three columns, row 2 has 4"
    end

    test "one column in the only row" do
      assert compile([column(:a, expanded: true)]) =~ "two or three columns, got 1"
    end

    test "an expanded column in each row" do
      assert compile([
               column(:a, expanded: true),
               column(:b),
               column(:c, row: 2, expanded: true),
               column(:d, row: 2)
             ]) =~ "exactly one column must set `expanded: true`"
    end

    test "a component placed in both rows" do
      assert compile([
               column(:a, expanded: true),
               column(:b),
               column(:c, row: 2, components: [:a])
             ]) =~
               "already placed in another column"
    end
  end

  describe "Layout.rows/1" do
    test "groups the columns by row and keeps the declared order inside one" do
      assert RowsUI
             |> AshA2ui.Layout.layout()
             |> AshA2ui.Layout.rows()
             |> Enum.map(fn columns -> Enum.map(columns, & &1.name) end) ==
               [[:queue, :record], [:evidence, :totals]]
    end

    test "a layout without row is one row" do
      assert [[_, _, _]] = WorkSurfaceUI |> AshA2ui.Layout.layout() |> AshA2ui.Layout.rows()
    end
  end

  describe "the split view" do
    test "every column carries its row, in declared order" do
      split = split(RowsUI)

      assert Enum.map(split["columns"], &{&1["name"], &1["row"]}) ==
               [{"queue", 1}, {"evidence", 2}, {"record", 1}, {"totals", 2}]

      assert split["children"] == Enum.flat_map(split["columns"], & &1["childIds"])
      assert split["listColumn"] == "queue"
    end

    test "a layout of one row sends no row" do
      for column <- split(WorkSurfaceUI)["columns"] do
        assert Enum.sort(Map.keys(column)) ==
                 ~w(childIds collapse expanded id label min name weight)
      end
    end

    test "the manifest names every column as a tab, in declared order" do
      anchors = AshA2ui.Manifest.for_surface(RowsUI).anchors

      assert for(%{id: "l.tab." <> name} <- anchors, do: name) ==
               ~w(queue evidence record totals)
    end
  end
end
