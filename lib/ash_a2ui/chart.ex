defmodule AshA2ui.Chart do
  @moduledoc """
  The `:chart` component (admin catalog 3.13): a generic action's rows
  drawn as a line or a stacked bar, declared like a `:report`:

      component :chart, :curve do
        action :curve
        params [:date]
        type :line
        x :at
        y [:mg_dl]
        band 70, 180        # or: band [:p10, :p90] — two row keys
      end

  The rows are trimmed to `[x | y | band keys]` before they reach the wire
  (`/chart/<name>/points`); the chart reads only what the action returned.
  The declared series keep their order; series colours come from the
  catalog's tokens in the order primary, success, warning, pending, error,
  gray, accent (repeating). The data table (one column for `x`, one per
  series) stays in the DOM for assistive technology.

  More chart types are additive (`:dots` for a distribution, `:calibration`
  for a reliability diagram); they are not separate components.
  """

  @types [:line, :stacked_bar]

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
  The row keys a chart trims its rows to: `[x | y | band keys]`, without
  duplicates.
  """
  def row_keys(%{x: x, y: y, band: band}) do
    keys = [x | y] ++ ((band_keys?(band) && band) || [])
    Enum.uniq(keys)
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
