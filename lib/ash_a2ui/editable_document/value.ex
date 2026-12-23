defmodule AshA2ui.EditableDocument.Value do
  @moduledoc """
  How an editable document's value reads as text, and how the text a person
  typed reads back as a value (see `AshA2ui.EditableDocument`).

  Every value is typed as plain text in the document. The server parses it
  by the value's kind, taken from the type of the action input it fills
  (or a declared `kinds` entry), and then casts it with that Ash type, so
  the value the action receives is the one its type accepts:

    * `:date` — `2027-04-15`, `Apr 15, 2027`, `April 15 2027`,
      `15 April 2027`, and the French month names (`15 avril 2027`,
      `15 avr. 2027`). Numeric day/month orders other than ISO are refused:
      `04/05/2027` reads differently in Canada and the United States.
    * `:number` — digits with a decimal mark and grouping: `4,800.50` in
      English, `4 800,50` in French (the reader's locale decides which mark
      is the decimal one).
    * `:money` — a number with an optional three-letter currency code or a
      `$`, `€` or `£` sign (`$4,800 CAD`, `4 800 $`). Parsed to
      `%{amount: Decimal, currency: "CAD"}`, the map AshMoney casts; a
      value with no currency takes the one the document's source gives
      (`currency`), else stays without one.
    * `:choice` — one of the input's `one_of` (or `Ash.Type.Enum`) values,
      matched case-insensitively against the value or its label (`renew`,
      `Renew`).
    * `:list` — an `{:array, _}` input: comma-separated items, each parsed
      by the item's kind.
    * `:text` — anything else, trimmed.

  An empty text is an empty value (`nil`), never an error: whether a value
  is required is the action's to say.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n

  @kinds [:date, :number, :money, :choice, :list, :text]

  @months_en ~w(jan feb mar apr may jun jul aug sep oct nov dec)
  @months_en_long ~w(january february march april may june july august september october november december)
  @months_fr ~w(janv févr mars avr mai juin juil août sept oct nov déc)
  @months_fr_long ~w(janvier février mars avril mai juin juillet août septembre octobre novembre décembre)

  @currency_signs %{"$" => nil, "€" => "EUR", "£" => "GBP"}

  @typedoc """
  A value's kind and what parsing it needs. `:record` is a record choice's
  (`AshA2ui.EditableDocument.RecordChoice`): never declared in `kinds`, and
  parsed by `AshA2ui.EditableDocument`, which reads the chosen record.
  """
  @type kind :: :date | :number | :money | :choice | :list | :text | :record

  @typedoc """
  What a value is parsed and cast against: its kind, the Ash type and
  constraints of the input it fills, the `one_of` values of a choice and
  the item spec of a list; a record choice's also its `choice` (its key
  and option source).
  """
  @type spec :: %{
          required(:kind) => kind,
          required(:type) => term,
          required(:constraints) => keyword,
          required(:options) => [atom] | nil,
          required(:item) => spec | nil,
          optional(:choice) => %{key: String.t(), source: map}
        }

  @doc "The kinds a value can be declared as."
  @spec kinds() :: [kind]
  def kinds, do: @kinds

  @doc """
  The spec of a value filling an input of Ash `type` with `constraints`;
  `kind` overrides the inferred kind (a declared `kinds` entry).
  """
  @spec spec(term, keyword, kind | nil) :: spec
  def spec(type, constraints, kind \\ nil)

  def spec({:array, inner}, constraints, kind) do
    item = spec(inner, Keyword.get(constraints, :items, []), nil)

    %{
      kind: kind || :list,
      type: {:array, inner},
      constraints: constraints,
      options: nil,
      item: item
    }
  end

  def spec(type, constraints, kind) do
    type = Ash.Type.get_type(type)
    options = options(type, constraints)

    %{
      kind: kind || infer(type, options),
      type: type,
      constraints: constraints,
      options: options,
      item: nil
    }
  end

  defp options(type, constraints) do
    cond do
      is_list(constraints[:one_of]) -> constraints[:one_of]
      enum?(type) -> type.values()
      true -> nil
    end
  end

  defp enum?(type) do
    is_atom(type) and Code.ensure_loaded?(type) and function_exported?(type, :values, 0) and
      Spark.implements_behaviour?(type, Ash.Type.Enum)
  end

  defp infer(_type, options) when is_list(options), do: :choice
  defp infer(Ash.Type.Date, _options), do: :date

  defp infer(type, _options) when type in [Ash.Type.Integer, Ash.Type.Decimal, Ash.Type.Float],
    do: :number

  defp infer(type, _options) do
    if money_type?(type), do: :money, else: :text
  end

  # AshMoney's type, named rather than referenced: ash_a2ui does not depend
  # on ash_money.
  defp money_type?(type), do: type in [Module.concat(["AshMoney", "Types", "Money"])]

  @doc """
  Parses `text` by `spec` and casts it with the spec's Ash type. Returns
  `{:ok, value}` (`{:ok, nil}` for an empty text) or `{:error, message}`,
  the message translated with `l10n`. `currency` is the currency a money
  value without one takes.
  """
  @spec parse(spec, term, L10n.t(), String.t() | nil) :: {:ok, term} | {:error, String.t()}
  def parse(spec, text, l10n, currency \\ nil)

  def parse(_spec, nil, _l10n, _currency), do: {:ok, nil}

  def parse(spec, text, l10n, currency) when is_binary(text) do
    case String.trim(text) do
      "" -> {:ok, nil}
      trimmed -> parse_kind(spec, trimmed, l10n, currency)
    end
  end

  def parse(_spec, _text, l10n, _currency), do: {:error, L10n.t(l10n, msg("is invalid"))}

  defp parse_kind(%{kind: :list, item: item} = spec, text, l10n, currency) do
    item = item || spec(:string, [])

    text
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce_while({:ok, []}, fn part, {:ok, acc} ->
      case parse_kind(item, part, l10n, currency) do
        {:ok, value} -> {:cont, {:ok, [value | acc]}}
        {:error, message} -> {:halt, {:error, message}}
      end
    end)
    |> case do
      {:ok, values} -> cast(spec, Enum.reverse(values), l10n)
      error -> error
    end
  end

  defp parse_kind(%{kind: kind} = spec, text, l10n, currency) do
    case read(kind, spec, text, locale(l10n), currency) do
      {:ok, value} -> cast(spec, value, l10n)
      :error -> {:error, kind_error(kind, spec, l10n)}
    end
  end

  defp cast(%{kind: :money, type: type} = spec, value, l10n) do
    if money_type?(type), do: ash_cast(spec, value, l10n), else: {:ok, value}
  end

  defp cast(spec, value, l10n), do: ash_cast(spec, value, l10n)

  defp ash_cast(%{type: type, constraints: constraints, kind: kind} = spec, value, l10n) do
    with {:ok, cast} <- Ash.Type.cast_input(type, value, constraints),
         {:ok, cast} <- Ash.Type.apply_constraints(type, cast, constraints) do
      {:ok, cast}
    else
      _error -> {:error, kind_error(kind, spec, l10n)}
    end
  end

  defp kind_error(:date, _spec, l10n), do: L10n.t(l10n, msg("is not a date"))
  defp kind_error(:number, _spec, l10n), do: L10n.t(l10n, msg("is not a number"))
  defp kind_error(:money, _spec, l10n), do: L10n.t(l10n, msg("is not an amount"))

  defp kind_error(:choice, %{options: options}, l10n),
    do:
      L10n.t(l10n, msg("must be one of: %{options}"),
        options: Enum.map_join(options || [], ", ", &AshA2ui.Label.humanize/1)
      )

  defp kind_error(_kind, _spec, l10n), do: L10n.t(l10n, msg("is invalid"))

  # --- reading text by kind ---------------------------------------------------

  defp read(:date, _spec, text, _locale, _currency), do: read_date(text)
  # The normalized digits, for the Ash type to cast (an integer, a decimal,
  # a float).
  defp read(:number, _spec, text, locale, _currency) do
    with {:ok, decimal} <- read_number(text, locale),
         do: {:ok, Decimal.to_string(decimal, :normal)}
  end

  defp read(:money, _spec, text, locale, currency), do: read_money(text, locale, currency)

  defp read(:choice, %{options: options}, text, _locale, _currency),
    do: read_choice(text, options)

  defp read(_kind, _spec, text, _locale, _currency), do: {:ok, text}

  defp read_date(text) do
    case Date.from_iso8601(text) do
      {:ok, date} -> {:ok, date}
      {:error, _reason} -> read_written_date(text)
    end
  end

  # "Apr 15, 2027", "April 15 2027", "15 April 2027", "15 avr. 2027".
  defp read_written_date(text) do
    words =
      text
      |> String.downcase()
      |> String.replace(~r/[,.]/u, " ")
      |> String.split(~r/\s+/u, trim: true)
      |> Enum.reject(&(&1 in ["le", "the", "of", "de"]))

    with [a, b, c] <- words,
         {:ok, {month, day, year}} <- date_parts(a, b, c),
         {:ok, date} <- Date.new(year, month, day) do
      {:ok, date}
    else
      _no_date -> :error
    end
  end

  defp date_parts(a, b, c) do
    cond do
      month(a) && integer(b) && year(c) -> {:ok, {month(a), integer(b), year(c)}}
      integer(a) && month(b) && year(c) -> {:ok, {month(b), integer(a), year(c)}}
      true -> :error
    end
  end

  defp month(word) do
    word = String.trim_trailing(word, ".")

    Enum.find_value([@months_en, @months_en_long, @months_fr, @months_fr_long], fn months ->
      case Enum.find_index(months, &(&1 == word)) do
        nil -> nil
        index -> index + 1
      end
    end)
  end

  defp integer(word) do
    word = String.replace(word, ~r/(st|nd|rd|th|er)$/u, "")

    case Integer.parse(word) do
      {value, ""} when value > 0 -> value
      _other -> nil
    end
  end

  defp year(word) do
    case Integer.parse(word) do
      {value, ""} when value >= 1000 -> value
      _other -> nil
    end
  end

  defp read_number(text, locale) do
    normalized = normalize_number(text, locale)

    case Decimal.parse(normalized) do
      {decimal, ""} -> {:ok, decimal}
      _other -> :error
    end
  end

  # Grouping spaces (any kind) go; with both marks the last one is the
  # decimal; with one mark the locale decides (a French comma is decimal,
  # an English one groups).
  defp normalize_number(text, locale) do
    text = String.replace(text, ~r/[\s\x{00A0}\x{202F}']/u, "")
    comma = String.contains?(text, ",")
    dot = String.contains?(text, ".")

    cond do
      comma and dot ->
        if last_index(text, ",") > last_index(text, "."),
          do: text |> String.replace(".", "") |> String.replace(",", "."),
          else: String.replace(text, ",", "")

      comma and french?(locale) ->
        String.replace(text, ",", ".")

      comma ->
        String.replace(text, ",", "")

      true ->
        text
    end
  end

  defp last_index(text, char) do
    case :binary.matches(text, char) do
      [] -> -1
      matches -> matches |> List.last() |> elem(0)
    end
  end

  defp read_money(text, locale, currency) do
    {code, rest} = money_currency(text)

    case read_number(rest, locale) do
      {:ok, amount} ->
        case code || currency do
          nil -> {:ok, %{amount: amount}}
          code -> {:ok, %{amount: amount, currency: code}}
        end

      :error ->
        :error
    end
  end

  defp money_currency(text) do
    case Regex.run(~r/\b([A-Za-z]{3})\b/u, text) do
      [match, code] ->
        {String.upcase(code), strip_signs(String.replace(text, match, ""))}

      nil ->
        sign = Enum.find(Map.keys(@currency_signs), &String.contains?(text, &1))
        {sign && @currency_signs[sign], strip_signs(text)}
    end
  end

  defp strip_signs(text),
    do: text |> String.replace(~r/[$€£]/u, "") |> String.trim()

  defp read_choice(text, options) when is_list(options) do
    wanted = fold(text)

    case Enum.find(options, &(fold(&1) == wanted or fold(AshA2ui.Label.humanize(&1)) == wanted)) do
      nil -> :error
      option -> {:ok, option}
    end
  end

  defp read_choice(_text, _options), do: :error

  defp fold(value), do: value |> to_string() |> String.downcase() |> String.replace("_", " ")

  # --- writing values as text ---------------------------------------------------

  @doc """
  The text a value reads as in the document, for `spec`, in the reader's
  locale (`l10n`): a date as `Apr 15, 2027` (`15 avr. 2027` in French), a
  number with grouping, an amount with its currency code, a choice by its
  humanized value, a list joined with commas. `nil` reads as `""`.
  """
  @spec text(spec, term, L10n.t()) :: String.t()
  def text(_spec, nil, _l10n), do: ""

  def text(%{kind: :list, item: item}, values, l10n) when is_list(values) do
    item = item || spec(:string, [])
    Enum.map_join(values, ", ", &text(item, &1, l10n))
  end

  def text(%{kind: :date}, %Date{} = date, l10n), do: date_text(date, locale(l10n))
  def text(%{kind: :number}, value, l10n) when is_number(value), do: number_text(value, l10n)
  def text(%{kind: :number}, %Decimal{} = value, l10n), do: number_text(value, l10n)
  def text(%{kind: :money}, value, l10n), do: money_text(value, l10n)

  def text(%{kind: :choice}, value, _l10n) when is_atom(value),
    do: AshA2ui.Label.humanize(value)

  def text(_spec, value, _l10n) when is_binary(value), do: value
  def text(_spec, %Date{} = date, l10n), do: date_text(date, locale(l10n))
  def text(_spec, value, _l10n) when is_atom(value), do: Atom.to_string(value)
  def text(_spec, value, _l10n) when is_number(value), do: to_string(value)
  def text(_spec, %Decimal{} = value, _l10n), do: Decimal.to_string(value, :normal)
  def text(_spec, value, _l10n), do: to_string(value)

  defp date_text(%Date{year: year, month: month, day: day}, locale) do
    if french?(locale),
      do: "#{day} #{Enum.at(@months_fr, month - 1)} #{year}",
      else: "#{String.capitalize(Enum.at(@months_en, month - 1))} #{day}, #{year}"
  end

  @doc """
  A number with grouping in the reader's locale: `4,800.5` in English,
  `4 800,5` in French (a narrow no-break space groups).
  """
  @spec number_text(number | Decimal.t(), L10n.t()) :: String.t()
  def number_text(value, l10n) do
    string =
      case value do
        %Decimal{} -> Decimal.to_string(value, :normal)
        float when is_float(float) -> :erlang.float_to_binary(float, [:short])
        integer -> Integer.to_string(integer)
      end

    {sign, digits} = split_sign(string)
    {whole, fraction} = split_fraction(digits)
    {group, mark} = if french?(locale(l10n)), do: {"\u202F", ","}, else: {",", "."}

    grouped =
      whole
      |> String.graphemes()
      |> Enum.reverse()
      |> Enum.chunk_every(3)
      |> Enum.map_join(group, &Enum.join/1)
      |> String.reverse()

    sign <> grouped <> if(fraction, do: mark <> fraction, else: "")
  end

  defp split_sign("-" <> rest), do: {"-", rest}
  defp split_sign(rest), do: {"", rest}

  defp split_fraction(digits) do
    case String.split(digits, ".", parts: 2) do
      [whole, fraction] -> {whole, fraction}
      [whole] -> {whole, nil}
    end
  end

  defp money_text(%{amount: amount} = money, l10n) do
    amount = number_text(amount, l10n)

    case Map.get(money, :currency) do
      nil -> amount
      currency -> "#{amount} #{currency}"
    end
  end

  defp money_text(%{"amount" => amount} = money, l10n),
    do: money_text(%{amount: amount, currency: money["currency"]}, l10n)

  defp money_text(value, l10n) when is_number(value), do: number_text(value, l10n)
  defp money_text(%Decimal{} = value, l10n), do: number_text(value, l10n)
  defp money_text(value, _l10n), do: to_string(value)

  @doc """
  The sum of `values` (numbers, decimals, or amounts of one currency), as
  `{:ok, sum}`; `:error` when amounts of two currencies are mixed. `nil`
  values are skipped; no values sum to `nil`.
  """
  @spec sum([term]) :: {:ok, term} | :error
  def sum(values) do
    values
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce_while({:ok, nil}, fn value, {:ok, acc} ->
      case add(acc, value) do
        :error -> {:halt, :error}
        sum -> {:cont, {:ok, sum}}
      end
    end)
  end

  defp add(nil, value), do: amount(value)

  defp add(%{amount: total} = acc, %{amount: _amount} = value) do
    value = amount(value)

    if Map.get(acc, :currency) == Map.get(value, :currency),
      do: %{acc | amount: Decimal.add(total, value.amount)},
      else: :error
  end

  defp add(%{amount: _}, _value), do: :error
  defp add(_acc, %{amount: _}), do: :error
  defp add(acc, value), do: Decimal.add(decimal(acc), decimal(value))

  defp amount(%{amount: amount} = value),
    do: maybe_currency(%{amount: decimal(amount)}, Map.get(value, :currency))

  defp amount(value), do: decimal(value)

  defp maybe_currency(map, nil), do: map
  defp maybe_currency(map, currency), do: Map.put(map, :currency, to_string(currency))

  defp decimal(%Decimal{} = value), do: value
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(value) when is_float(value), do: Decimal.from_float(value)
  defp decimal(value) when is_binary(value), do: Decimal.new(value)

  defp locale(nil), do: nil
  defp locale(%{locale: locale}), do: locale

  defp french?(locale) when is_binary(locale), do: String.starts_with?(locale, "fr")
  defp french?(_locale), do: false
end
