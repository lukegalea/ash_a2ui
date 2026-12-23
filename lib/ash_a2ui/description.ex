defmodule AshA2ui.Description do
  @moduledoc """
  A surface's description (`description`, admin catalog 3.34): one short
  line under the page's title, and under the "Step N of M" eyebrow when the
  surface declares one. The plain heading and a declared `page_header` draw
  it alike.

  The text is translated in the metadata domain. Its `%{name}` placeholders
  are kept through translation and filled on the client from the data
  model, each from the source `bind` names:

    * `{:page, key}`: a host page value, `/page/<key>` (the `:page` build
      option or `page_fn` on `AshA2ui.LiveRenderer`);
    * `{:context, context, field}`: a field of the record selected into a
      declared context, read with it into `/detail/<context>/<field>`.

  ## Wire

  The entityPage's `description`: the text as it is when it has no placeholder,
  else a basic-catalog `formatString` call whose value puts each
  placeholder's path in its place:

      "description" => %{
        "@call" => "formatString",
        "args" => %{"value" => "Only records in ${/page/group}'s library."}
      }

  A literal `${` in the text is escaped (`\\${`), so it is drawn as typed.

  ## A text per page value

  `text_page` names a host page value and `texts` gives a text per value of
  it (admin catalog 3.45), as an editable document's `secondary_action`
  picks its words with `label_page` and `labels`. The declared `text` is
  the one for a missing value, or one without an entry. Every text is
  translated alike and may use any of `bind`'s placeholders. On the wire,
  the entityPage's `descriptionPagePath` (`/page/<key>`) and
  `descriptions`, one `{value, text}` per entry, `text` shaped like
  `description`:

      "descriptionPagePath" => "/page/start",
      "descriptions" => [%{"value" => "blank", "text" => "Fill in the details yourself."}]

  The client picks the entry and follows the page value as it changes.
  """

  defstruct [:text, :text_page, bind: [], texts: [], __spark_metadata__: nil]

  @type source :: {:page, atom} | {:context, atom, atom}

  @type t :: %__MODULE__{
          text: String.t(),
          bind: [{atom, source}],
          text_page: atom | nil,
          texts: keyword(String.t())
        }

  @placeholder ~r/%\{(\w+)\}/

  @doc """
  The placeholder names in `text`, in order, without duplicates.

      iex> AshA2ui.Description.placeholders("%{a} and %{b}, then %{a}")
      ["a", "b"]
  """
  @spec placeholders(String.t()) :: [String.t()]
  def placeholders(text) when is_binary(text) do
    @placeholder
    |> Regex.scan(text, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
  end

  @doc "The data-model path a bound source is read from."
  @spec path(source) :: String.t()
  def path({:page, key}), do: "/page/" <> pointer(key)
  def path({:context, context, field}), do: "/detail/#{pointer(context)}/#{pointer(field)}"

  @doc """
  The fields `description` reads from each context's record, as
  `%{context => [field]}`.
  """
  @spec context_reads(t() | nil) :: %{atom => [atom]}
  def context_reads(nil), do: %{}

  def context_reads(%__MODULE__{bind: bind}) do
    bind
    |> Enum.flat_map(fn
      {_name, {:context, context, field}} -> [{context, field}]
      _other -> []
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {context, fields} -> {context, Enum.uniq(fields)} end)
  end

  @doc "Whether `description` reads a host page value (so `/page` must be on the wire)."
  @spec page?(t() | nil) :: boolean
  def page?(nil), do: false
  def page?(%__MODULE__{text_page: key}) when not is_nil(key), do: true
  def page?(%__MODULE__{bind: bind}), do: Enum.any?(bind, &match?({_name, {:page, _key}}, &1))

  @doc "Every text of `description`: the declared one, then each of `texts`."
  @spec all_texts(t()) :: [String.t()]
  def all_texts(%__MODULE__{text: text, texts: texts}), do: [text | Keyword.values(texts)]

  @doc """
  The entityPage's `descriptionPagePath`: the page value that picks one of
  `texts`, or `nil` without one.
  """
  @spec page_path(t() | nil) :: String.t() | nil
  def page_path(%__MODULE__{text_page: key, texts: [_ | _]}) when not is_nil(key),
    do: path({:page, key})

  def page_path(_description), do: nil

  @doc """
  The entityPage's `descriptions`, whose texts are already translated: one
  `{value, text}` per `texts` entry, `text` shaped like `wire/1`'s. `nil`
  without a `text_page`.

      iex> AshA2ui.Description.variants(%AshA2ui.Description{
      ...>   text: "Check the details.",
      ...>   text_page: :start,
      ...>   texts: [blank: "Fill in the details."]
      ...> })
      [%{"value" => "blank", "text" => "Fill in the details."}]
  """
  @spec variants(t() | nil) :: [map] | nil
  def variants(%__MODULE__{text_page: key, texts: [_ | _] = texts} = description)
      when not is_nil(key) do
    for {value, text} <- texts,
        do: %{"value" => Atom.to_string(value), "text" => wire(%{description | text: text})}
  end

  def variants(_description), do: nil

  @doc """
  The entityPage's `description` for `description`, whose text is already
  translated: the text itself when it has no placeholder, else a
  `formatString` call.

      iex> AshA2ui.Description.wire(%AshA2ui.Description{text: "All records."})
      "All records."

      iex> AshA2ui.Description.wire(%AshA2ui.Description{
      ...>   text: "Records of %{owner}.",
      ...>   bind: [owner: {:context, :account, :name}]
      ...> })
      %{"@call" => "formatString", "args" => %{"value" => "Records of ${/detail/account/name}."}}
  """
  @spec wire(t() | nil) :: String.t() | map | nil
  def wire(nil), do: nil
  def wire(%__MODULE__{text: text, bind: []}), do: text

  def wire(%__MODULE__{text: text, bind: bind}) do
    if placeholders(text) == [], do: text, else: format(text, bind)
  end

  defp format(text, bind) do
    paths = Map.new(bind, fn {name, source} -> {Atom.to_string(name), path(source)} end)

    value =
      text
      |> String.split(@placeholder, include_captures: true)
      |> Enum.map_join(fn part ->
        case Regex.run(@placeholder, part, capture: :all_but_first) do
          [name] when is_map_key(paths, name) -> "${" <> paths[name] <> "}"
          _literal -> String.replace(part, "${", "\\${")
        end
      end)

    %{"@call" => "formatString", "args" => %{"value" => value}}
  end

  # A JSON Pointer reference token (RFC 6901).
  defp pointer(name),
    do: name |> to_string() |> String.replace("~", "~0") |> String.replace("/", "~1")
end
