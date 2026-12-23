defmodule AshA2ui.Chart do
  @moduledoc """
  The `:chart` component (admin catalog 3.13): a generic action's rows
  drawn as a line, a stacked bar, dots or a calibration, declared like a
  `:report`:

      component :chart, :curve do
        action :curve
        params [:date]
        type :line
        x :at
        y [:mg_dl]
        band [70, 180]      # or: band [:p10, :p90] — two row keys
      end

  The rows are trimmed to `row_keys/1` before they reach the wire
  (`/chart/<name>/points`); the chart reads only what the action returned.
  A value that is missing or not a number is left out of the plot and stays
  in the data table; one the actor's field policies forbid reads "Hidden"
  there.
  The declared series keep their order; series colours come from the
  catalog's tokens in the order primary, success, warning, pending, error,
  gray, accent (repeating). The data table (one column for `x`, one per
  series) stays in the DOM for assistive technology.

  ## Dots

  `type :dots` (admin catalog 3.51) draws one dot per row and series. Many
  rows may share an x, so it shows a distribution, or the samples of a
  simulation where a line would hide their spread. x is a scale of numbers
  when every x is a number.

  ## Calibration

  `type :calibration` (3.51) is a reliability diagram: what was predicted
  against what was observed, over the line where they are equal.

      component :chart, :calibration do
        action :calibration
        type :calibration
        x :predicted
        y [:observed]
        rules [:lambda_low, :lambda]
        synthetic false
      end

  It says whether its set is `synthetic`, `true` or `false`; without one it
  does not compile. The chart reads as a result, and a made-up set with no
  label would be read as a real one.

  A row is a bucket. Beside x and y it has a `count`, and with `rules` also
  a `band_source` and a `band_age`:

      %{predicted: 0.85, observed: 0.81, count: 40, lambda_low: 0.55,
        lambda: 0.72, band_source: "240 labelled replies", band_age: "12 days"}

  `x` and `y` are probabilities, from 0 to 1. A dot's area follows its
  bucket's `count`. A bucket whose `count` is 0 is never a dot, whatever its
  `observed` says: the chart names it as having no data. Without one bucket
  that can be drawn there is no plot at all, so the line of a perfect
  calibration never stands alone. `rules` are row keys that hold a
  threshold on x; each is a line and is written out below the chart, with
  the source and the age of the thresholds, or "not recorded".

  ## Events

  `events :x_events` (3.51, `:line` and `:dots`) names the row key that holds
  what happened: a list of `%{at: ..., label: ..., tone: ...}`. `at` is a
  place on the x axis and `tone` one of `AshA2ui.RowLayout.tones/0`. Each is
  an upright line with its label, and a line of text below the chart. The
  same event in several rows is drawn once.

  ## Simulated and synthetic rows

  `simulated true` (3.51) says that the rows come from a simulation: the
  chart carries the label "Simulated" and each series is named "Balance
  (simulated)". `synthetic true` says that the rows were made up, for a test
  or a demonstration: a banner above the plot says "Synthetic set", and so
  does the title. `synthetic false` states that the rows are real, and draws
  nothing; a `:calibration` has to state one or the other. No option changes or hides either label, a chart draws
  them in every state, and both are translated.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n

  @types [:line, :stacked_bar, :dots, :calibration]

  # The row keys of a calibration beside x, y and its rules.
  @count :count
  @band_facts [:band_source, :band_age]

  @doc "The chart types."
  def types, do: @types

  @doc """
  The `band` option's value: two numbers (a constant range on the y axis)
  or two atoms (row keys of the returned rows — a range per x), never one
  of each. Validated at compile time by the `band` option's custom type.
  """
  def band(value)

  def band([low, high] = band) when is_number(low) and is_number(high) do
    if low <= high do
      {:ok, band}
    else
      {:error, "band numbers must be [low, high], got [#{inspect(low)}, #{inspect(high)}]"}
    end
  end

  def band([low, high] = band) when is_atom(low) and is_atom(high) do
    {:ok, band}
  end

  def band([low, high]) do
    {:error,
     "band takes two numbers (a constant range) or two atoms (row keys, a range per x), " <>
       "never one of each — got #{inspect([low, high])}"}
  end

  def band(value), do: {:error, "band takes exactly two entries, got #{inspect(value)}"}

  @doc """
  Whether the band's entries are row keys (atoms) rather than numbers.
  """
  def band_keys?([low, _high]) when is_atom(low), do: true
  def band_keys?(_), do: false

  @doc """
  The row keys a chart trims its rows to, without duplicates:
  `[x | y | band keys]`, then the `events` key, and on a `:calibration` its
  `rules`, `:count` and, with rules, `:band_source` and `:band_age`. Takes
  the component.
  """
  def row_keys(%{band: band, events: events} = component) do
    band_keys = if band_keys?(band), do: band, else: []

    (label_keys(component) ++ band_keys ++ List.wrap(events))
    |> Enum.uniq()
  end

  @doc """
  The row keys a chart puts on screen by name, which a `field` override may
  label.
  """
  def label_keys(%{type: :calibration, x: x, y: y, rules: rules}),
    do: [x | y || []] ++ (rules || []) ++ [@count | band_facts(rules)]

  def label_keys(%{x: x, y: y}), do: [x | y || []]

  @doc "The row key of a `:calibration` bucket's count."
  def count_key, do: @count

  @doc "The row keys that say where a `:calibration`'s `rules` come from: none without rules."
  def band_facts(rules) when rules in [nil, []], do: []
  def band_facts(_rules), do: @band_facts

  @doc """
  An `events` value as the wire carries it: a list of `%{"at", "label",
  "tone"}`, and no other key of the event. Anything that is not a list of
  maps is an empty list.
  """
  @spec events(term, (term -> term)) :: [map]
  def events(value, to_json) when is_list(value) do
    for event <- value, is_map(event), not is_struct(event) do
      Map.new([:at, :label, :tone], fn key ->
        {Atom.to_string(key), to_json.(Map.get(event, key, Map.get(event, Atom.to_string(key))))}
      end)
    end
  end

  def events(_value, _to_json), do: []

  @doc """
  The series' label and the chart's title with what `simulated` and
  `synthetic` declare written into them. The renderer draws its own label
  for both; these are for what reads the words alone: the data table, a
  legend, the figure's name, and a renderer older than 3.51.
  """
  def series_label(%{simulated: true}, label, l10n),
    do: L10n.t(l10n, msg("%{label} (simulated)"), label: label)

  def series_label(_component, label, _l10n), do: label

  @doc "See `series_label/3`."
  def title(%{synthetic: true}, title, l10n),
    do: L10n.t(l10n, msg("%{title} (synthetic set)"), title: title)

  def title(_component, title, _l10n), do: title

  @doc "The chart element's own words, translated with `l10n`."
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    %{
      "run" => L10n.t(l10n, msg("Run")),
      "empty" => L10n.t(l10n, msg("No data for this range.")),
      "failed" => L10n.t(l10n, msg("The chart could not be drawn.")),
      "simulated" => L10n.t(l10n, msg("Simulated")),
      "synthetic" => L10n.t(l10n, msg("Synthetic set")),
      "syntheticNote" =>
        L10n.t(l10n, msg("These rows were made up. They do not describe real records.")),
      "events" => L10n.t(l10n, msg("Events")),
      "outside" => L10n.t(l10n, msg("not on the chart")),
      "hidden" => AshA2ui.Masked.text(l10n),
      "noData" => L10n.t(l10n, msg("No data")),
      "notRecorded" => L10n.t(l10n, msg("not recorded")),
      "notDrawn" =>
        L10n.t(
          l10n,
          msg("Left off the chart, because a value is missing, hidden or has no place on it")
        ),
      "calibrationNote" =>
        L10n.t(
          l10n,
          msg(
            "On the diagonal, what was observed matches what was predicted. A larger dot has more behind it."
          )
        )
    }
  end

  @doc """
  The band as the wire shape the renderer reads: `{"low", "high"}` numbers
  or `{"lowKey", "highKey"}` row keys, `nil` without a band.
  """
  def band_shape(nil), do: nil
  def band_shape([low, high]) when is_number(low), do: %{"low" => low, "high" => high}

  def band_shape([low, high]),
    do: %{"lowKey" => Atom.to_string(low), "highKey" => Atom.to_string(high)}
end
