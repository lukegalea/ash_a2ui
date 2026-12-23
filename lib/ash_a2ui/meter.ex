defmodule AshA2ui.Meter do
  @moduledoc """
  A value against its limit, as spent of a budget (admin catalog 3.67, ADR 0035).

      field :spent do
        meter maximum: {:calc, :budget},
              unlimited: {:calc, :uncapped},
              tone: {:calc, :budget_tone}
      end

  The value of the field is the one that is measured. The rest is read from
  public attributes, calculations or aggregates of the same record:

    * `maximum` is the limit, a number that is not below 0;
    * `unlimited`, when it is declared, says which records have none: `true`, and
      nothing else, does. A `nil` limit does not: nobody may have set it, and
      "no limit" is a statement about the record;
    * `tone` is the colour of the bar, one of `AshA2ui.RowLayout.tones/0` or
      `{:calc, :name}` for another field that names one. Without one it is
      `:neutral`, and `:danger` over the limit. It changes the colour and nothing
      that the meter says.

  Numbers are integers, floats and decimals. Another type of value, as an amount
  with its currency, has a calculation that gives its number.

  ## What it says

  | The record | Words | Drawn |
  | --- | --- | --- |
  | 4,200, and a limit of 5,000 | "of 5,000" | a bar, filled as far |
  | 0, and a limit of 5,000 | "of 5,000" | an empty bar |
  | 6,250, and a limit of 5,000 | "over 5,000 by 1,250" | a full bar, and a part beyond its end |
  | 4,200, and no limit | "no limit" | a line with no end, and no bar |
  | a value or a limit that is not known | "Share of the limit: not known" | hatched |

  Not known is a value or a limit that is `nil`, that nothing read, that the
  reader may not see or that is computed from a field they may not see, a limit
  below 0, and a record that is `unlimited` and has a limit. It is never 0.

  A renderer writes the numbers in the reader's locale, so `"words"` and `"text"`
  (which begins with the value) have `{value}`, `{maximum}` and `{over}` in their
  place. `"label"` has them filled in as they are, for one that only shows text.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{L10n, RowLayout}

  @typedoc "What a field declares."
  @type declared :: [
          maximum: {:calc, atom},
          unlimited: {:calc, atom},
          tone: atom | {:calc, atom}
        ]

  @typedoc "Reads another field of the record, or says that its reader may not know what it holds."
  @type read :: (atom -> {:ok, term} | :unseen)

  @doc "The fields of the record that a meter is read from, beside its value."
  @spec reads(declared) :: [atom]
  def reads(declared), do: for({_option, {:calc, name}} <- declared, do: name)

  @doc """
  What a record carries at `_meter_<field>`: its `"state"` (`"within"`, `"over"`,
  `"unlimited"` or `"unknown"`), its numbers, its `"tone"` and its words.
  """
  @spec wire(declared, {:ok, term} | :unseen, read, L10n.t()) :: %{String.t() => term}
  def wire(declared, value, read, l10n \\ nil) do
    case {number(value), limit(declared, read)} do
      {value, limit} when is_nil(value) or is_nil(limit) ->
        unknown(l10n)

      {value, :none} ->
        said(:unlimited, %{value: value}, tone(declared, read, "neutral"), l10n)

      {value, maximum} ->
        over = Decimal.sub(value, maximum)
        numbers = %{value: value, maximum: maximum}

        if Decimal.positive?(over),
          do: said(:over, Map.put(numbers, :over, over), tone(declared, read, "danger"), l10n),
          else: said(:within, numbers, tone(declared, read, "neutral"), l10n)
    end
  end

  @doc "What a value carries whose share of its limit is not known."
  @spec unknown(L10n.t()) :: %{String.t() => term}
  def unknown(l10n), do: said(:unknown, %{}, "neutral", l10n)

  # One that says it has no limit and has one is not believed either way.
  defp limit(declared, read) do
    case {read.(calc(declared, :maximum)), unlimited(declared[:unlimited], read)} do
      {{:ok, nil}, {:ok, true}} -> :none
      {_maximum, {:ok, true}} -> nil
      {_maximum, :unseen} -> nil
      {maximum, {:ok, _limited}} -> not_negative(number(maximum))
    end
  end

  defp unlimited(nil, _read), do: {:ok, false}
  defp unlimited({:calc, name}, read), do: read.(name)

  defp calc(declared, option) do
    {:calc, name} = Keyword.fetch!(declared, option)
    name
  end

  defp not_negative(nil), do: nil
  defp not_negative(number), do: if(Decimal.negative?(number), do: nil, else: number)

  defp number({:ok, value}) when is_integer(value), do: Decimal.new(value)
  defp number({:ok, value}) when is_float(value), do: Decimal.from_float(value)
  defp number({:ok, %Decimal{coef: digits} = value}) when is_integer(digits), do: value
  defp number(_no_number), do: nil

  defp tone(declared, read, default) do
    said =
      case declared[:tone] do
        {:calc, name} -> read.(name)
        tone -> {:ok, tone}
      end

    with {:ok, tone} <- said,
         tone when not is_nil(tone) <- Enum.find(RowLayout.tones(), &same?(&1, tone)) do
      Atom.to_string(tone)
    else
      _none -> default
    end
  end

  defp same?(tone, said) when is_atom(said), do: tone == said
  defp same?(tone, said) when is_binary(said), do: Atom.to_string(tone) == said
  defp same?(_tone, _said), do: false

  defp said(state, numbers, tone, l10n) do
    {words, text} = words(state)
    words = L10n.t(l10n, words)

    numbers
    |> Map.new(fn {name, number} -> {Atom.to_string(name), json(number)} end)
    |> Map.merge(%{
      "state" => Atom.to_string(state),
      "tone" => tone,
      "words" => words,
      "text" => L10n.t(l10n, text),
      "label" =>
        Enum.reduce(numbers, words, fn {name, number}, words ->
          String.replace(words, "{#{name}}", plain(number))
        end)
    })
  end

  # What follows the value, and the same with the value in it.
  defp words(:within), do: {msg("of {maximum}"), msg("{value} of {maximum}")}

  defp words(:over),
    do: {msg("over {maximum} by {over}"), msg("{value}, over {maximum} by {over}")}

  defp words(:unlimited), do: {msg("no limit"), msg("{value}, no limit")}

  defp words(:unknown),
    do: {msg("Share of the limit: not known"), msg("Share of the limit: not known")}

  defp plain(number), do: number |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp json(number),
    do:
      if(Decimal.integer?(number), do: Decimal.to_integer(number), else: Decimal.to_float(number))
end
