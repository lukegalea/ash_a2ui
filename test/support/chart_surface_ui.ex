defmodule AshA2ui.Test.ChartSurfaceUI do
  @moduledoc """
  Fixture surface for the `:chart` component: a line chart with a constant
  band, a stacked bar, and a chart over an argument-less action, over
  `AshA2ui.Test.BucketWord`'s report actions.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BucketWord
    surface_id "chart_surface"

    component :chart, :curve do
      action :count_report
      params [:up_to]
      type :line
      x(:word)
      y([:length])
      band([1, 4])
    end

    component :chart, :bars do
      action :count_report
      type :stacked_bar
      x(:word)
      y([:length])
    end

    # An action with no arguments: the chart's params default to [].
    component :chart, :bare do
      action :broken_report
      type :line
      x(:word)
      y([:length])
    end
  end
end
