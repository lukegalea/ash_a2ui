defmodule AshA2ui.Written do
  @moduledoc false
  # Words of the host as a page draws them: text, whatever is in it. The admin
  # catalog's elements draw text as text. The basic catalog's `Text` reads Markdown, so
  # there what could be markup is escaped, and is drawn as it was written.

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{Experience, L10n, Masked, ResolvedView}

  @type t :: %{l10n: L10n.t(), basic?: boolean}

  @doc "How the host's words are written for the catalog of `view`."
  @spec new(ResolvedView.t()) :: t
  def new(view), do: %{l10n: view.l10n, basic?: not Experience.admin?(view)}

  @doc "`text` as it is written."
  @spec write(t, String.t()) :: String.t()
  def write(%{basic?: true}, text), do: escape(text)
  def write(_admin, text), do: text

  @doc """
  The words in `value`, `nil` when there is nothing to read in it. What the reader may
  not see says so.
  """
  @spec words(t, term) :: String.t() | nil
  def words(written, %Ash.ForbiddenField{}), do: Masked.text(written.l10n)

  def words(written, value) when is_binary(value) do
    value = value |> String.replace_invalid() |> String.trim()
    if value != "", do: write(written, value)
  end

  def words(_written, _other), do: nil

  @doc """
  A list of the one link to `href`, or of none: a page, never a script. On the basic
  catalog it is also written as `markdown`.
  """
  @spec link(t, term) :: [map]
  def link(written, href) when is_binary(href) and href != "" do
    if page?(href) do
      link = %{"href" => href, "text" => L10n.t(written.l10n, msg("Open page"))}
      markdown = if written.basic?, do: %{"markdown" => "[#{link["text"]}](<#{href}>)"}, else: %{}
      [Map.merge(link, markdown)]
    else
      []
    end
  end

  def link(_written, _none), do: []

  @doc """
  A link for the `Text` of the basic catalog, whatever is in its `label`. An address
  that is no page's leaves the label without a link.
  """
  @spec markdown_link(String.t(), String.t()) :: String.t()
  def markdown_link(label, href),
    do: if(page?(href), do: "[#{escape(label)}](<#{href}>)", else: escape(label))

  # `URI.new/1` refuses the characters that could end the address.
  defp page?(href) do
    String.valid?(href) and
      match?(
        {:ok, %URI{scheme: scheme}} when scheme in [nil, "http", "https", "mailto"],
        URI.new(href)
      )
  end

  @doc "One line that says `message`."
  @spec notice(t, String.t(), keyword) :: map
  def notice(written, message, bindings \\ []),
    do: %{"text" => L10n.t(written.l10n, message, bindings)}

  # Also what is markup only where a line starts. The text is one line.
  defp escape(text) do
    text
    |> String.replace(~r/\s*[\r\n]+\s*/, " ")
    |> String.replace(~r/[\\`*_\[\]<>#~|&!]/, "\\\\\\0")
    |> String.replace(~r/^(\s*)([-+=])/, "\\1\\\\\\2")
    |> String.replace(~r/^(\s*\d+)([.)])/, "\\1\\\\\\2")
  end
end
