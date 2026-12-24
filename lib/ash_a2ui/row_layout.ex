defmodule AshA2ui.RowLayout do
  @moduledoc """
  Target struct for the `row_layout` DSL entity — the card-style record
  layout of a `:table` component: a header row (title + optional badge,
  alongside the row's actions) above an N-column grid of caption-labeled
  metadata values.
  """

  defstruct [
    :title,
    :badge,
    :meta,
    :leading,
    :expand_label,
    :group_by,
    :group_subtitle,
    :group_icon,
    :receipt,
    :mark,
    :evidence,
    :assurance,
    :disagreement,
    gauges: :title,
    mark_place: :round,
    badge_text: [],
    badge_tones: [],
    badge_help: [],
    badge_help_values: [],
    trailing: [],
    expand: [],
    columns: 2,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          title: atom,
          badge: atom | nil,
          meta: [atom] | nil,
          trailing: [atom],
          expand: [atom],
          leading: atom | nil,
          expand_label: String.t() | nil,
          group_by: atom | nil,
          group_subtitle: atom | nil,
          group_icon: String.t() | nil,
          receipt: true | {:calc, atom} | nil,
          mark: AshA2ui.Mark.declared() | nil,
          evidence: {:calc, atom} | nil,
          assurance: {:calc, atom} | nil,
          disagreement: {:calc, atom} | nil,
          gauges: :title | :foot,
          mark_place: :round | :beside,
          badge_text: keyword(String.t()),
          badge_tones: keyword(atom),
          badge_help: keyword(String.t()),
          badge_help_values: keyword(atom),
          columns: pos_integer
        }

  @doc """
  The computed badge row data a serialized record carries when its table
  declares a `row_layout` with a `badge`: `%{"_badge_<field>" => text}`,
  where the text is the `badge_text` entry matching the record's value
  (atom/boolean values only — keyword keys), a string that is already words
  (it has a space or a capital) as written, the humanized value otherwise,
  and `""` for `nil`. Layouts declaring `badge_tones` add
  `"_badge_tone_<field>"`: the matching tone (`"neutral"` when unmatched).
  Layouts declaring `badge_help` add `"_badge_help_<field>"`: the matching
  explanation, translated (`""` when unmatched), each `{name}` of
  `badge_help_values` filled with the record's value as text (`""` when one
  of them has none, see `fill_values/3`).
  Empty for layout-less tables and badge-less layouts.

  Shared by the encoder and `AshA2ui.ActionHandler` so initial renders and
  query/action refreshes serialize rows identically.
  """
  @spec badge_data(t() | nil, Ash.Resource.record(), AshA2ui.L10n.t()) ::
          %{String.t() => String.t()}
  def badge_data(layout, record, l10n \\ nil)

  def badge_data(nil, _record, _l10n), do: %{}
  def badge_data(%__MODULE__{badge: nil}, _record, _l10n), do: %{}

  def badge_data(%__MODULE__{badge: badge} = layout, record, l10n) do
    value = Map.get(record, badge)

    data = %{"_badge_#{badge}" => badge_text(layout, record, l10n)}

    data =
      if layout.badge_tones == [],
        do: data,
        else: Map.put(data, "_badge_tone_#{badge}", badge_tone(layout, value))

    if layout.badge_help == [],
      do: data,
      else: Map.put(data, "_badge_help_#{badge}", badge_help(layout, record, value, l10n))
  end

  @doc """
  What a read of `resource` loads for `layout`'s `badge_help_values`: the
  calculations and aggregates they name (catalog 3.104), whether or not
  they are table fields.
  """
  @spec loads(module, t() | nil) :: [atom]
  def loads(_resource, nil), do: []

  def loads(resource, %__MODULE__{badge_help_values: values}) do
    for {_name, field} <- values,
        AshA2ui.ResolvedView.calculation_or_aggregate?(resource, field),
        uniq: true,
        do: field
  end

  def loads(_resource, _beside), do: []

  @tones ~w(neutral info success warning danger accent pending gray)a

  @doc "The badge tone vocabulary `badge_tones` values are drawn from."
  @spec tones() :: [atom]
  def tones, do: @tones

  defp badge_help(_layout, _record, nil, _l10n), do: ""

  defp badge_help(layout, record, value, l10n) do
    case is_atom(value) && Keyword.get(layout.badge_help, value) do
      text when is_binary(text) ->
        l10n
        |> AshA2ui.Label.translate(text)
        |> fill_values(layout.badge_help_values, record)

      _unmatched ->
        ""
    end
  end

  @placeholder ~r/\{(\w+)\}/

  @doc """
  `text` with each `{name}` of `values` (`name: field`) replaced by the
  record's `field` as text (admin catalog 3.104's `badge_help_values`).
  A text that names a value the record has none of (`nil`, `""`, or one the
  reader may not see) is `""`: a help with a hole in it says less than no
  help. A `{name}` that is not one of `values` stays as written.

      iex> AshA2ui.RowLayout.fill_values("By {who}", [who: :owner], %{owner: "Ada"})
      "By Ada"

      iex> AshA2ui.RowLayout.fill_values("By {who}", [who: :owner], %{owner: nil})
      ""
  """
  @spec fill_values(String.t(), keyword(atom), map) :: String.t()
  def fill_values(text, [], _record), do: text

  def fill_values(text, values, record) do
    filled =
      @placeholder
      |> Regex.split(text, include_captures: true, trim: false)
      |> Enum.map(&fill_part(&1, values, record))

    if Enum.any?(filled, &is_nil/1), do: "", else: Enum.join(filled)
  end

  defp fill_part(part, values, record) do
    with [_, name] <- Regex.run(@placeholder, part),
         {_name, field} <- Enum.find(values, fn {key, _} -> Atom.to_string(key) == name end) do
      AshA2ui.ActionConfirmation.text_value(Map.get(record, field))
    else
      _not_a_value -> part
    end
  end

  @doc "The names in `text`'s `{name}` placeholders, in order, each once."
  @spec value_names(String.t()) :: [String.t()]
  def value_names(text) do
    @placeholder |> Regex.scan(text, capture: :all_but_first) |> List.flatten() |> Enum.uniq()
  end

  defp badge_tone(_layout, nil), do: "neutral"

  defp badge_tone(layout, value) do
    tone = is_atom(value) && Keyword.get(layout.badge_tones, value)
    to_string(tone || :neutral)
  end

  defp badge_text(layout, record, l10n) do
    value = Map.get(record, layout.badge)

    # A forbidden field draws the masked word (the tone stays neutral: the
    # struct carries no enum value to tone by).
    if AshA2ui.Masked.masked?(value),
      do: AshA2ui.Masked.text(l10n),
      else: badge_text(layout, record, value, l10n)
  end

  defp badge_text(_layout, _record, nil, _l10n), do: ""

  # Display metadata is translated; a record's own value is not. A declared
  # text, the label of an enumerated value (under its msgctxt, as the pickers
  # and lane headings label it) and an atom value such as a boolean are
  # metadata. Any other value is record data and is only humanized.
  defp badge_text(layout, record, value, l10n) do
    declared = is_atom(value) && Keyword.get(layout.badge_text, value)

    cond do
      declared ->
        AshA2ui.Label.translate(l10n, declared)

      context = choice_context(record, layout.badge) ->
        AshA2ui.Label.translate(l10n, AshA2ui.Label.humanize(value), context)

      is_atom(value) ->
        AshA2ui.Label.translate(l10n, AshA2ui.Label.humanize(value))

      written_text?(value) ->
        value

      true ->
        AshA2ui.Label.humanize(value)
    end
  end

  # A string that is already words (a space or a capital: "Sent 3 days ago",
  # a calculation's display text) is shown as written; an identifier-like one
  # (`in_review`) is humanized.
  defp written_text?(value) when is_binary(value), do: value =~ ~r/[\s\p{Lu}]/u
  defp written_text?(_value), do: false

  defp choice_context(%{__struct__: resource}, badge),
    do: AshA2ui.TypeMapper.choice_context(resource, badge)

  defp choice_context(_plain_map, _badge), do: nil
end
