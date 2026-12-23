defmodule AshA2ui.TableDisplays.SignedMatrixTest do
  @moduledoc """
  A matrix whose cells are a yes or a no (`cell_sign :yes_no`, admin catalog
  3.68): the sign is of the value and the mark of how it is known, and a cell
  with no value to read is neither.
  """

  # Not async: the fixture is a shared ETS table, and capture_io(:stderr)
  # captures a global device.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Info}
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Test.{MarkedResult, PseudoLocale, SchemaHelper, SignedMatrixUI, Surface}

  @admin %{role: :admin}
  @reader %{role: :reader}
  @unknown %{"mark" => "unknown", "label" => "Unknown"}
  @admitted %{"mark" => "admitted", "label" => "Admitted"}

  setup do
    Ets.stop(MarkedResult)
    on_exit(fn -> Ets.stop(MarkedResult) end)

    for {candidate, holds, more} <- [
          {"yes", true, %{holds_mark: "admitted", outcome_evidence: "accepted"}},
          {"no", false, %{holds_mark: "admitted", outcome_evidence: "established"}},
          {"doubted", false, %{holds_mark: "unknown", outcome_evidence: "conflicting"}},
          {"none", nil, %{}},
          {"sealed", true, %{sealed: true, holds_mark: "admitted", outcome_evidence: "accepted"}},
          {"twice", true, %{holds_mark: "admitted"}},
          {"twice", true, %{holds_mark: "admitted"}}
        ] do
      values = %{case_name: "dosage", candidate: candidate, holds: holds}
      Ash.create!(MarkedResult, Map.merge(values, more), authorize?: false)
    end

    :ok
  end

  defp build(opts \\ []) do
    [message] = Info.build_surface(SignedMatrixUI, Keyword.put_new(opts, :actor, @reader))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  # The cells of the one row, by their column.
  defp cells(table, opts \\ []) do
    grid = Surface.data_model(build(opts))["_matrix_#{table}"]
    [%{"cells" => [_heading | cells]}] = grid["rows"]
    [_corner | columns] = Enum.map(grid["columns"], & &1["text"])
    Map.new(Enum.zip(columns, cells))
  end

  test "a cell has its value's sign, and its word" do
    cells = cells("alone")
    assert cells["yes"] == %{"text" => "Yes", "recorded" => true, "sign" => "yes"}
    assert cells["no"] == %{"text" => "No", "recorded" => true, "sign" => "no"}
  end

  test "a cell with no value to read is unknown, and never a no" do
    cells = cells("alone")
    unknown = &%{"text" => &1, "recorded" => false, "mark" => @unknown}
    assert cells["none"] == unknown.("Not known")
    assert cells["twice"] == unknown.("More than one record")
    # Whether it is a yes or a no is what this reader may not see.
    assert cells["sealed"] == unknown.("Hidden")
    assert cells("alone", actor: @admin)["sealed"]["sign"] == "yes"
  end

  test "the sign says what the value is, and the mark how it is known" do
    cells = cells("marked")
    said = fn name -> Map.take(cells[name], ["sign", "mark"]) end
    assert said.("yes") == %{"sign" => "yes", "mark" => @admitted}
    assert said.("no") == %{"sign" => "no", "mark" => @admitted}
    # A value that nobody vouches for is shown, under a mark that is unknown.
    assert said.("doubted") == %{"sign" => "no", "mark" => @unknown}
    assert said.("sealed") == %{"mark" => @unknown}
  end

  test "it goes with the evidence and the rest of what a cell can have" do
    cells = cells("evidenced")

    assert %{"sign" => "no", "mark" => %{"evidence" => "established"}, "receipt" => []} =
             cells["no"]

    assert cells["none"]["assurance"]["value"] == nil
    refute Map.has_key?(cells["none"], "sign")
  end

  test "a matrix that does not declare it sends what it sent" do
    cells = cells("words")
    assert cells["yes"] == %{"text" => "true", "recorded" => true, "mark" => @admitted}
    assert cells["no"]["text"] == "false"
  end

  test "the admin catalog is told of it, and the basic catalog has the word" do
    components = Map.new(Surface.components(build(catalog: :admin_v1)), &{&1["id"], &1})
    grids = for {_id, %{"component" => "matrixGrid"} = grid} <- components, do: grid["beside"]

    assert Enum.sort(grids) == [
             ~w(mark),
             ~w(mark assurance receipt sign),
             ~w(mark sign),
             ~w(sign)
           ]

    basic = Map.new(Surface.components(build()), &{&1["id"], &1})
    assert basic["matrix_alone_cell_text"]["text"] == %{"@path" => "text"}
    refute Enum.any?(basic, fn {_id, component} -> component["component"] == "matrixGrid" end)
  end

  test "its words are translated" do
    cells = cells("alone", gettext_fn: {PseudoLocale, :translate}, locale: "pseudo")
    assert Enum.any?(cells, &match?({_, %{"text" => "⟦Yes⟧", "sign" => "yes"}}, &1))
  end

  describe "a composed surface" do
    defp resolve(more) do
      table = %{
        "kind" => "table",
        "name" => "rules",
        "fields" => ["case_name", "candidate", "holds"],
        "display" => "matrix",
        "row_field" => "case_name",
        "column_field" => "candidate",
        "cell_field" => "holds"
      }

      Dynamic.resolve(
        %{"resource" => "MarkedResult", "components" => [Map.merge(table, more)]},
        surface_id: "s",
        allowlist: Dynamic.allowlist([MarkedResult])
      )
    end

    test "has it where the cell is a boolean" do
      assert {:ok, surface} = resolve(%{"cell_sign" => "yes_no"})
      grid = Surface.data_model(Dynamic.build_surface(surface, actor: @reader))["_matrix_rules"]
      assert inspect(grid) =~ ~s("sign" => "yes")

      assert {:error, [%{path: "a2ui.component.rules.cell_sign", message: message}]} =
               resolve(%{
                 "cell_sign" => "yes_no",
                 "cell_field" => "outcome",
                 "fields" => ["case_name", "candidate", "outcome"]
               })

      assert message =~ "cell_field :outcome is not a boolean"
      assert {:error, [%{message: message}]} = resolve(%{"cell_sign" => "tick"})
      assert message =~ "cell_sign must be one of: yes_no"
    end

    test "is imported and promoted with it" do
      assert {:ok, spec, _rejections} = Importer.import(SignedMatrixUI)

      assert Enum.map(spec["components"], & &1["cell_sign"]) == [
               "yes_no",
               "yes_no",
               "yes_no",
               nil
             ]

      assert {:ok, surface} = resolve(%{"cell_sign" => "yes_no"})

      assert {:ok, source} =
               Dynamic.to_dsl_source(surface,
                 module: MyApp.RulesUI,
                 allowlist: Dynamic.allowlist([MarkedResult])
               )

      assert source =~ "cell_sign :yes_no"
    end
  end

  describe "does not compile" do
    defp compile(display, cell, resource \\ MarkedResult) do
      name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

      matrix =
        if display == :matrix do
          quote do
            row_field :case_name
            column_field :candidate
            cell_field unquote(cell)
          end
        end

      capture_io(:stderr, fn ->
        Code.compile_quoted(
          quote do
            defmodule unquote(name) do
              use AshA2ui.Standalone

              a2ui do
                for_resource unquote(resource)

                component :table do
                  display unquote(display)
                  unquote(matrix)
                  cell_sign(:yes_no)
                end
              end
            end
          end
        )
      end)
    end

    test "where the cell is no boolean" do
      assert compile(:matrix, :holds) == ""

      assert compile(:matrix, :outcome) =~
               ~r/cell_sign :yes_no draws a cell as a yes or a no, and cell_field\s+:outcome is not\s+a boolean/
    end

    test "without a matrix" do
      assert compile(:list, nil) =~ "cell_sign is only supported with display :matrix"
    end
  end
end
