defmodule AshA2ui.ActionConfirmation do
  @moduledoc """
  An action's words that name the record it runs on (admin catalog 3.104):
  the question its row button, or its field action's button, asks first
  (the `action`'s `confirmation`) and what the surface says once it has run
  (`success_message`).

      action :send_reminder do
        label "Send reminder now"
        style :link
        success_message "Reminder sent to %{name}."

        confirmation do
          title "Send a reminder to %{name} now?"
          body "%{name} (%{company}) will get a reminder email now."
          confirm_label "Send reminder"
        end
      end

  `%{field}` names a public attribute, calculation or aggregate of the
  record the action runs on. The server fills it in, so a dialog can name a
  field the table does not draw, and the words are translated before they
  are filled, with the placeholders kept for the translator:

    * each record that offers the action carries its question at the
      reserved `_ask_<action>` key, `%{"title" => _, "body" => _}`, filled
      from that record (a table's row, a `:detail` card's record). The
      button's entry names it (`ask`), and the admin catalog opens its
      confirm dialog with those words, then sends the call the button would
      have sent;
    * the success message is filled from the record as it was read again
      before the action ran: the record the person confirmed.

  A value is put in as text, as it is (`text_value/1`): a date is ISO 8601,
  so a host formats one with a calculation. A value that is `nil` or that
  the reader may not see is put in as nothing.

  The basic catalog asks nothing and invokes on click, as it does for
  `confirm :destructive`; the success message is the server's, so it is
  said in every catalog.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.{FormSubmit, L10n, ResolvedView}

  @placeholder ~r/%\{(\w+)\}/

  @doc "The reserved record key of `action`'s question."
  @spec key(atom) :: String.t()
  def key(action), do: "_ask_#{action}"

  @doc "Whether `setting` (an `AshA2ui.Action`, or `nil`) names its record anywhere."
  @spec record_words?(AshA2ui.Action.t() | nil) :: boolean
  def record_words?(%AshA2ui.Action{confirmation: nil, success_message: nil}), do: false
  def record_words?(%AshA2ui.Action{}), do: true
  def record_words?(_none), do: false

  @doc """
  The texts of `setting` that may name its record's fields, as
  `{option, text}`: the confirmation's title and body and the success
  message.
  """
  @spec texts(AshA2ui.Action.t()) :: [{atom, String.t()}]
  def texts(%AshA2ui.Action{} = setting) do
    confirmation = setting.confirmation

    [
      {:title, confirmation && confirmation.title},
      {:body, confirmation && confirmation.body},
      {:success_message, setting.success_message}
    ]
    |> Enum.filter(fn {_option, text} -> is_binary(text) end)
  end

  @doc "The record fields `setting`'s texts name, each once."
  @spec fields(AshA2ui.Action.t() | nil) :: [atom]
  def fields(%AshA2ui.Action{} = setting) do
    setting
    |> texts()
    |> Enum.flat_map(fn {_option, text} -> FormSubmit.placeholders(text) end)
    |> Enum.uniq()
    |> Enum.map(&field_name/1)
  end

  def fields(_none), do: []

  @doc """
  What a read of `resource` must load for the texts of `actions` (a map of
  `AshA2ui.Action`s) named in `names`: the calculations and aggregates they
  name.
  """
  @spec loads(module, %{atom => AshA2ui.Action.t()}, [atom]) :: [atom]
  def loads(resource, actions, names) do
    names
    |> Enum.flat_map(&fields(Map.get(actions, &1)))
    |> Enum.uniq()
    |> Enum.filter(&ResolvedView.calculation_or_aggregate?(resource, &1))
  end

  @doc """
  The actions a record drawn with `field_names` (by a table with
  `row_actions`, or a `:detail` card) runs: its row actions and the field
  actions of its fields that are buttons (a switch asks nothing). `fields`
  is the surface's field declarations by name.
  """
  @spec record_actions(%{atom => AshA2ui.Field.t()}, [atom], [atom]) :: [atom]
  def record_actions(fields, row_actions, field_names) do
    field_actions =
      for name <- field_names,
          %{field_action: action} = field <- [fields[name]],
          action,
          not AshA2ui.Switch.toggle?(field),
          do: action

    Enum.uniq(row_actions ++ field_actions)
  end

  @doc """
  The questions `record` carries, `%{"_ask_<action>" => %{"title", "body"}}`,
  for each of `actions` that declares a `confirmation`. `%{}` when none does.
  """
  @spec data(ResolvedView.t(), struct, [atom]) :: %{String.t() => map}
  def data(%ResolvedView{} = view, record, actions) do
    for action <- actions,
        %AshA2ui.Action{confirmation: %{} = confirmation} <- [Map.get(view.actions, action)],
        into: %{} do
      {key(action),
       %{"title" => fill(view.l10n, confirmation.title, record)}
       |> put_text("body", fill(view.l10n, confirmation.body, record))}
    end
  end

  defp put_text(map, _key, nil), do: map
  defp put_text(map, key, text), do: Map.put(map, key, text)

  @doc """
  The button's entry `ask`: where the record's question is (`path`, relative
  to the record), and the dialog's choices, translated. `nil` without a
  `confirmation`.
  """
  @spec wire(ResolvedView.t(), atom) :: map | nil
  def wire(%ResolvedView{} = view, action) do
    case Map.get(view.actions, action) do
      %AshA2ui.Action{confirmation: %{} = confirmation} ->
        %{
          "path" => key(action),
          "confirmLabel" =>
            translate(view.l10n, confirmation.confirm_label) ||
              ResolvedView.action_label(view, action),
          "cancelLabel" =>
            translate(view.l10n, confirmation.cancel_label) ||
              L10n.t(view.l10n, msg("Cancel"))
        }

      _none ->
        nil
    end
  end

  @doc """
  The success message of `action` run on `record`, filled from it, or `nil`
  when the action declares none (the library's own words then).
  """
  @spec success_text(ResolvedView.t(), atom, struct | nil) :: String.t() | nil
  def success_text(%ResolvedView{} = view, action, record) do
    case Map.get(view.actions, action) do
      %AshA2ui.Action{success_message: text} when is_binary(text) ->
        fill(view.l10n, text, record || %{})

      _none ->
        nil
    end
  end

  # A placeholder of a text the DSL declares: the verifier checked that it
  # names a field of the record, so its atom exists. One it could not check
  # stays a string, which no record has.
  @doc false
  @spec field_name(String.t()) :: atom | String.t()
  def field_name(name) do
    String.to_existing_atom(name)
  rescue
    ArgumentError -> name
  end

  @doc """
  `text` translated in the metadata domain, its placeholders kept, then each
  `%{field}` filled with `record`'s value as text. `nil` stays `nil`.
  """
  @spec fill(L10n.t() | nil, String.t() | nil, map) :: String.t() | nil
  def fill(_l10n, nil, _record), do: nil

  def fill(l10n, text, record) when is_binary(text) do
    written = FormSubmit.placeholders(text)
    names = Enum.map(written, &field_name/1)

    l10n
    |> L10n.kept(text, names)
    |> then(
      &Regex.replace(@placeholder, &1, fn whole, name ->
        if name in written,
          do: text_value(Map.get(record, field_name(name))) || "",
          else: whole
      end)
    )
  end

  @doc """
  A value as text, as it is: a string unchanged, an atom, number, date or
  time through `to_string/1`, and `nil` for `nil`, `""`, a value the reader
  may not see or one not loaded.

      iex> AshA2ui.ActionConfirmation.text_value("Ada")
      "Ada"

      iex> AshA2ui.ActionConfirmation.text_value(~D[2026-12-24])
      "2026-12-24"

      iex> AshA2ui.ActionConfirmation.text_value(nil)
      nil
  """
  @spec text_value(term) :: String.t() | nil
  def text_value(nil), do: nil
  def text_value(""), do: nil
  def text_value(%Ash.ForbiddenField{}), do: nil
  def text_value(%Ash.NotLoaded{}), do: nil
  def text_value(value) when is_binary(value), do: value
  def text_value(%Ash.CiString{} = value), do: to_string(value)
  def text_value(%Decimal{} = value), do: Decimal.to_string(value, :normal)

  def text_value(value) when is_atom(value) or is_number(value), do: to_string(value)

  def text_value(%module{} = value) when module in [Date, Time, DateTime, NaiveDateTime],
    do: to_string(value)

  def text_value(_other), do: nil

  defp translate(_l10n, nil), do: nil
  defp translate(l10n, text), do: AshA2ui.Label.translate(l10n, text)

  @doc false
  # The names of `resource`'s public attributes, calculations and aggregates. A verifier
  # passes the surface's own DSL state when the surface is the resource.
  @spec public_fields(module | map) :: [atom]
  def public_fields(resource) do
    Enum.map(
      ResourceInfo.public_attributes(resource) ++
        ResourceInfo.public_calculations(resource) ++ ResourceInfo.public_aggregates(resource),
      & &1.name
    )
  end

  # Whether `name` is a public attribute, calculation or aggregate of `resource`.
  @spec field?(module | map, atom) :: boolean
  def field?(resource, name) do
    match?(%{public?: true}, ResourceInfo.attribute(resource, name)) or
      match?(%{public?: true}, ResourceInfo.calculation(resource, name)) or
      match?(%{public?: true}, ResourceInfo.aggregate(resource, name))
  end
end
