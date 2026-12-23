defmodule AshA2ui.Test.Tape do
  @moduledoc false

  # A source whose answers the test chooses, through the actor: a function of
  # the two arguments each callback got. Without one, two fixed moments.
  @behaviour AshA2ui.Tape.Source

  @impl true
  def marks(context, opts) do
    case opts[:actor] do
      %{marks: answer} ->
        answer.(context, opts)

      _no_answer ->
        [
          %{at: ~U[2026-01-01 12:00:00Z], label: "Opened", tone: :info},
          %{at: ~U[2026-03-01 00:00:00.000123Z], label: "Upgraded", tone: :success}
        ]
    end
  end

  @impl true
  def window(context, opts) do
    case opts[:actor] do
      %{window: answer} -> answer.(context, opts)
      _no_answer -> {~U[2026-01-01 00:00:00Z], ~U[2026-03-31 00:00:00Z]}
    end
  end
end

defmodule AshA2ui.Test.TapeUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.TimeTravel.Plan
    surface_id "tape_plans"

    context :plan do
      resource AshA2ui.Test.TimeTravel.Plan
      option_label :name
    end

    component :table, :plans do
      fields [:name, :tier]
    end

    # The source says the window.
    component :tape, :history do
      label "Plan history"
      source AshA2ui.Test.Tape
    end

    component :tape, :recent do
      source AshA2ui.Test.Tape
      window {:hours, 24}
      live_end? true
    end

    layout :work do
      column :plans do
        components [:plans]
        expanded true
      end

      column :time do
        components [:history, :recent]
      end
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.TapeLive do
    @moduledoc false
    use AshA2ui.LiveRenderer, ui: AshA2ui.Test.TapeUI, time_travel: true
  end

  # The tape on a page of several surfaces, not the first one.
  defmodule AshA2ui.Test.TapeBesideLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.TimeTravel.PlanUI,
      surfaces: [tape: [ui: AshA2ui.Test.TapeUI]],
      time_travel: true
  end
end
