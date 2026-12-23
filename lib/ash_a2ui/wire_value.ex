defmodule AshA2ui.WireValue do
  @moduledoc """
  What is sent for a value of a record: the one place that turns an Elixir
  term into what a page can draw, whichever way the record came (a row, a
  record opened by its address, the result of an action, an export).

  * `nil`, text, numbers and booleans are sent as they are, atoms as their
    name, maps and lists with each of their values by the same rules;
  * a `Decimal` is its digits, a date or time (and a `Duration`) its ISO 8601
    text, an `Ash.CiString` its text, an `Ash.Union` the value it holds;
  * any other struct is the text that its type says for a reader
    (`String.Chars`, as a `Money` or a `URI` has), else what its
    `Jason.Encoder` makes of it;
  * a struct that has neither, and a tuple, reads "Not shown"
    (`not_shown/1`). An inspected term never reaches a page: it is no word of
    the reader's, and it would show what nobody chose to show.

  `Ash.NotLoaded` and `Ash.ForbiddenField` are `nil`. Where a forbidden field
  is drawn, `AshA2ui.Masked` has said so before a value gets here.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.L10n

  @doc "What is sent for `value` where it is read."
  @spec value(term, L10n.t()) :: term
  def value(value, l10n), do: sent(value, l10n, :read)

  @doc """
  What is sent for `value` where an input starts from it. As `value/2`, but
  for a struct that has only a text for a reader: that text need not be read
  back as the same value (`$10.00` is an amount in more than one currency),
  so it is what `Jason.Encoder` makes of it, or "Not shown", which its type
  refuses when it comes back.
  """
  @spec input(term, L10n.t()) :: term
  def input(value, l10n), do: sent(value, l10n, :input)

  @doc "The text of `value` as the label of a link: `\"\"` when it has none, so that the link reads as one without."
  @spec label(term) :: String.t()
  def label(value) do
    case sent(value, nil, :label) do
      text when is_binary(text) -> text
      value when is_number(value) or is_boolean(value) -> to_string(value)
      _none -> ""
    end
  end

  @doc "The words for a value that has no text: \"Not shown\", translated."
  @spec not_shown(L10n.t()) :: String.t()
  def not_shown(l10n), do: L10n.t(l10n, msg("Not shown"))

  defp sent(%Ash.NotLoaded{}, _l10n, _for), do: nil
  defp sent(%Ash.ForbiddenField{}, _l10n, _for), do: nil
  defp sent(%Ash.CiString{} = value, _l10n, _for), do: to_string(value)
  defp sent(%Ash.Union{value: value}, l10n, for), do: sent(value, l10n, for)
  defp sent(%Decimal{} = value, _l10n, _for), do: Decimal.to_string(value)
  defp sent(%Date{} = value, _l10n, _for), do: Date.to_iso8601(value)
  defp sent(%Time{} = value, _l10n, _for), do: Time.to_iso8601(value)
  defp sent(%DateTime{} = value, _l10n, _for), do: DateTime.to_iso8601(value)
  defp sent(%NaiveDateTime{} = value, _l10n, _for), do: NaiveDateTime.to_iso8601(value)
  defp sent(%Duration{} = value, _l10n, _for), do: Duration.to_iso8601(value)

  defp sent(value, l10n, for) when is_struct(value) do
    cond do
      for != :input and String.Chars.impl_for(value) != nil -> to_string(value)
      Jason.Encoder.impl_for(value) != Jason.Encoder.Any -> value
      true -> none(l10n, for)
    end
  end

  defp sent(value, l10n, for) when is_map(value),
    do: Map.new(value, fn {key, value} -> {to_string(key), sent(value, l10n, for)} end)

  defp sent(value, l10n, for) when is_list(value), do: Enum.map(value, &sent(&1, l10n, for))
  defp sent(value, l10n, for) when is_tuple(value), do: none(l10n, for)

  defp sent(value, _l10n, _for) when is_atom(value) and not is_boolean(value) and value != nil,
    do: Atom.to_string(value)

  defp sent(value, _l10n, _for), do: value

  defp none(_l10n, :label), do: nil
  defp none(l10n, _for), do: not_shown(l10n)
end
