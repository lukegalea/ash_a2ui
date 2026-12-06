defmodule AshA2ui.ChartTest do
  @moduledoc """
  The `:chart` component: the verifier's rules (action, type, x, y; params
  among the action's arguments; band two of one kind, line only) and the
  admin encoder's emission (the `chart` component with the declared shape,
  the Run button dispatching `"chart"`, the root's `chart_<name>` entry).
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshA2ui.Test.ChartSurfaceUI

  defp components(catalog) do
    Application.put_env(:ash_a2ui, :catalog, catalog)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)

    ChartSurfaceUI
    |> AshA2ui.Info.build_surface(authorize?: false)
    |> Enum.find_value(& &1["createSurface"])
    |> Map.fetch!("components")
    |> Map.new(&{&1["id"], &1})
  end

  test "the admin payload carries the chart with its declared shape" do
    chart = components(:admin_v1)["chart_curve"]

    assert chart["component"] == "chart"
    assert chart["type"] == "line"
    assert chart["title"] == "Curve"
    assert chart["x"] == %{"key" => "word", "label" => "Word"}
    assert chart["series"] == [%{"key" => "length", "label" => "Length"}]
    assert chart["band"] == %{"low" => 1, "high" => 4}
    assert chart["points"] == %{"@path" => "/chart/curve/points"}
  end

  test "the stacked bar carries no band and keeps the series" do
    chart = components(:admin_v1)["chart_bars"]

    assert chart["type"] == "stacked_bar"
    refute Map.has_key?(chart, "band")
    assert chart["series"] == [%{"key" => "length", "label" => "Length"}]
  end

  test "the chart carries the declared params and the Run action" do
    chart = components(:admin_v1)["chart_curve"]

    assert chart["params"] == [
             %{"key" => "up_to", "label" => "Up to", "path" => "/chart/curve/params/up_to"}
           ]

    assert chart["runAction"] == %{
             "name" => "chart",
             "context" => %{
               "component" => "curve",
               "params" => %{"@path" => "/chart/curve/params"}
             }
           }
  end

  test "a chart without params carries an empty params list and still the Run action" do
    chart = components(:admin_v1)["chart_bare"]

    assert chart["params"] == []
    assert chart["runAction"]["context"]["component"] == "bare"
  end

  test "the basic catalog draws the report-style fallback, not the chart element" do
    refute Map.has_key?(components(:basic), "chart_curve_chart")
  end

  test "a band of one number and one atom does not compile" do
    assert_raise(Spark.Error.DslError, ~r/two numbers \(a constant range\) or two atoms/, fn ->
      defmodule ChartMixedBand do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.BucketWord

          component :chart, :bad do
            action :count_report
            type :line
            x(:word)
            y([:length])
            band([1, :p90])
          end
        end
      end
    end)
  end

  test "a band on a stacked bar does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartBandOnBars do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :bad do
              action :count_report
              type :stacked_bar
              x(:word)
              y([:length])
              band([1, 4])
            end
          end
        end
      end)

    assert result =~ "`band` is `:line` only"
  end

  test "a chart without a type does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartNoType do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :bad do
              action :count_report
              x(:word)
              y([:length])
            end
          end
        end
      end)

    assert result =~ "a :chart component must declare a `type`"
  end

  test "a chart without x does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartNoX do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :bad do
              action :count_report
              type :line
              y([:length])
            end
          end
        end
      end)

    assert result =~ "a :chart component must declare `x`"
  end

  test "a chart without y does not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartNoY do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :bad do
              action :count_report
              type :line
              x(:word)
            end
          end
        end
      end)

    assert result =~ "a :chart component must declare `y`"
  end

  test "params that are not the action's arguments do not compile" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartBadParams do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :bad do
              action :count_report
              params [:nope]
              type :line
              x(:word)
              y([:length])
            end
          end
        end
      end)

    assert result =~ "are not arguments of action"
  end

  test "two band row keys compile" do
    log =
      capture_io(:stderr, fn ->
        defmodule ChartBandKeys do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :keys do
              action :count_report
              type :line
              x(:word)
              y([:length])
              band([:low, :high])
            end
          end
        end
      end)

    refute log =~ "band"
  end

  test "a field override may label the chart, a series or a param" do
    result =
      capture_io(:stderr, fn ->
        defmodule ChartLabels do
          @moduledoc false
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.BucketWord

            component :chart, :labelled do
              action :count_report
              params [:up_to]
              type :line
              x(:word)
              y([:length])
            end

            field :labelled do
              label "Words charted"
            end

            field :length do
              label "Characters"
            end
          end
        end
      end)

    refute result =~ "does not exist on the resource"
  end
end
