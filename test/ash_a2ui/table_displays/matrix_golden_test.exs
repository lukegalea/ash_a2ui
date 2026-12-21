defmodule AshA2ui.TableDisplays.MatrixGoldenTest do
  @moduledoc """
  A matrix that declares nothing beside its cells sends, byte for byte, what it
  sent before cells could have marks: the surface in both catalogs, and a query
  action's reply. The payloads were captured on c8afd07.

  Re-record (only on purpose, when the wire itself changes) with
  `RECORD_MATRIX_GOLDEN=1 mix test test/ash_a2ui/table_displays/matrix_golden_test.exs`.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.Test.Messages
  alias AshA2ui.Test.Surface
  alias AshA2ui.Test.TableDisplays.{ArmMatrixUI, MatrixUI, Result}

  @golden_dir Path.expand("golden", __DIR__)

  setup do
    # One case twice at one cell, one with no outcome, one that has no record.
    records =
      for {rank, case_name, candidate, outcome, arm} <- [
            {1, "dosage check", "v1", :improved, :baseline},
            {2, "dosage check", "v2", :degraded, :candidate},
            {3, "allergy flag", "v1", :failed, :baseline},
            {4, "allergy flag", "v2", nil, :candidate},
            {5, "dosage check", "v1", :skipped, :baseline},
            {6, "triage note", nil, :unmeasured, nil}
          ] do
        Ash.create!(
          Result,
          %{rank: rank, case_name: case_name, candidate: candidate, outcome: outcome, arm: arm},
          authorize?: false
        )
      end

    %{records: records}
  end

  defp assert_golden(file, messages, records) do
    json =
      Enum.reduce(records, Jason.encode!(messages), fn record, json ->
        String.replace(json, record.id, "RESULT_#{record.rank}")
      end)

    path = Path.join(@golden_dir, "#{file}.json")
    if System.get_env("RECORD_MATRIX_GOLDEN"), do: File.write!(path, json)
    assert json == File.read!(path), "#{file} differs from its golden"
  end

  test "a matrix with nothing beside its cells encodes as before", %{records: records} do
    for {ui, name} <- [{MatrixUI, "matrix"}, {ArmMatrixUI, "arm_matrix"}],
        catalog <- [:basic, :admin_v1] do
      messages = Info.build_surface(ui, authorize?: false, catalog: catalog)
      assert_golden("#{name}_#{catalog}", messages, records)
    end
  end

  test "and so does its refresh", %{records: records} do
    query =
      MatrixUI
      |> Info.build_surface(authorize?: false)
      |> Surface.data_model()
      |> Map.get("query")

    call =
      Messages.call(
        "query",
        "result_matrix",
        %{"component" => "results", "query" => Map.put(query, "search", "allergy")},
        id: "call-query"
      )

    assert {:ok, messages} = ActionHandler.handle(MatrixUI, call, authorize?: false)
    assert_golden("matrix_refresh", messages, records)
  end
end
