defmodule AshA2ui.ActionHandlerChartTest do
  @moduledoc """
  The `"chart"` action: the params cast and run as the actor, the returned
  rows trimmed to the chart's row keys and written to the reserved
  `/chart/<name>/points`, and the feedback carrying the count. A run that
  finds no rows writes an empty list.
  """

  use ExUnit.Case, async: false

  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.ChartSurfaceUI
  alias AshA2ui.Test.Messages

  defp envelope(context, surface_id \\ "chart_surface") do
    Messages.call("chart", surface_id, context, source: "chart_curve_run_button")
  end

  defp value_at(messages, path) do
    Enum.find_value(messages, fn
      %{"createSurface" => %{"dataModel" => value}} when path == "/" -> value
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp feedback_at(messages) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => "/ui/feedback", "value" => value}} -> value
      _other -> nil
    end)
  end

  test "the run casts the params, runs as the actor and writes the points" do
    assert {:ok, messages} =
             ActionHandler.handle(
               ChartSurfaceUI,
               envelope(%{"component" => "curve", "params" => %{"up_to" => "3"}}),
               actor: nil
             )

    points = value_at(messages, "/chart/curve/points")

    assert length(points) == 3
    # Rows are trimmed to [x | y | band keys]: here [word, length].
    assert Enum.all?(points, &(&1 |> Map.keys() |> Enum.sort() == ["length", "word"]))
    assert Enum.map(points, & &1["word"]) == ["w1", "w2", "w3"]
    assert Enum.map(points, & &1["length"]) == [1, 2, 3]

    feedback = feedback_at(messages)
    assert feedback["kind"] == "success"
    assert feedback["result"]["count"] == 3
  end

  test "params outside the allowlist and blanks are dropped" do
    assert {:ok, messages} =
             ActionHandler.handle(
               ChartSurfaceUI,
               envelope(%{"component" => "curve", "params" => %{"up_to" => "2", "nope" => "x"}}),
               actor: nil
             )

    assert length(value_at(messages, "/chart/curve/points")) == 2
  end

  test "a zero-row run writes an empty list" do
    assert {:ok, messages} =
             ActionHandler.handle(
               ChartSurfaceUI,
               envelope(%{"component" => "curve", "params" => %{"up_to" => "0"}}),
               actor: nil
             )

    assert value_at(messages, "/chart/curve/points") == []

    feedback = feedback_at(messages)
    assert feedback["result"]["count"] == 0
  end

  test "an unknown component is refused on multi-chart surfaces" do
    assert {:error, messages} =
             ActionHandler.handle(
               ChartSurfaceUI,
               envelope(%{"component" => "nowhere"}),
               actor: nil
             )

    assert messages != []
  end

  test "an action that fails comes back as error messages" do
    assert {:error, _messages} =
             ActionHandler.handle(
               ChartSurfaceUI,
               envelope(%{"component" => "curve", "params" => %{"up_to" => "99"}}),
               actor: nil
             )
  end
end
