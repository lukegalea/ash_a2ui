defmodule AshA2ui.Alert do
  @moduledoc """
  Target struct for the `alert` DSL entity: a `:detail` component drawn as
  an alert (admin catalog 3.5's `alertBanner`) — a title, a message and an
  optional link, toned by `variant`.

  The message is a field of the context's record (`message :note`), or
  (admin catalog 3.42) the text itself, translated in the metadata domain
  (`message "Filled in from the %{link} request."`). A text's `%{link}`
  placeholder is its `message_link` (`AshA2ui.Alert.MessageLink`): a link
  inside the sentence whose words and address come from the record.
  """

  alias AshA2ui.Alert.MessageLink
  alias AshA2ui.L10n

  defstruct [
    :title,
    :message,
    :link_href,
    :link_label,
    :message_link,
    variant: :info,
    layout: :inline,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          title: String.t() | nil,
          message: atom | String.t() | nil,
          link_href: atom | nil,
          link_label: atom | nil,
          message_link: MessageLink.t() | nil,
          variant: :info | :success | :warning | :danger | :neutral | :ai,
          layout: :inline | :section
        }

  @doc "The record fields an alert reads."
  @spec fields(t() | nil) :: [atom]
  def fields(nil), do: []

  def fields(%__MODULE__{} = alert) do
    link = alert.message_link

    Enum.filter(
      [
        alert.message,
        alert.link_href,
        alert.link_label,
        link && link.label,
        link && link.href
      ],
      &(is_atom(&1) and not is_nil(&1))
    )
    |> Enum.uniq()
  end

  @doc "Those of `fields/1` that the alert reads and does not show: its links' addresses."
  @spec stored_fields(t() | nil) :: [atom]
  def stored_fields(nil), do: []

  def stored_fields(%__MODULE__{link_href: href, message_link: link}),
    do: Enum.reject([href, link && link.href], &is_nil/1)

  @doc """
  An alert's declared message text, translated with `l10n` in the metadata
  domain, its `%{link}` placeholder kept (`AshA2ui.L10n.kept/3`) so the
  translation places the link. `nil` when the message is a record field or
  absent.
  """
  @spec text(t(), L10n.t() | nil) :: String.t() | nil
  def text(%__MODULE__{message: message}, l10n) when is_binary(message),
    do: L10n.kept(l10n, message, [:link])

  def text(%__MODULE__{}, _l10n), do: nil

  @doc """
  Splits a translated message text at its `%{link}` placeholder: the words
  before the link and the words after it. A text whose translation lost
  the placeholder keeps all its words before the link.

      iex> AshA2ui.Alert.split("Filled in from the %{link} request.")
      {"Filled in from the ", " request."}

      iex> AshA2ui.Alert.split("Filled in from a request.")
      {"Filled in from a request.", ""}
  """
  @spec split(String.t()) :: {String.t(), String.t()}
  def split(text) when is_binary(text) do
    case String.split(text, MessageLink.placeholder(), parts: 2) do
      [before, rest] -> {before, rest}
      [all] -> {all, ""}
    end
  end
end
