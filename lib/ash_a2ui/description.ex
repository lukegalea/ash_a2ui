defmodule AshA2ui.Description do
  @moduledoc """
  A surface's description (`description`, admin catalog 3.33): one short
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

  The entityPage's `description`: the text as it is when nothing is bound,
  else a basic-catalog `formatString` call whose value puts each
  placeholder's path in its place:

      "description" => %{
        "@call" => "formatString",
        "args" => %{"value" => "Only records in ${/page/group}'s library."}
      }

  A literal `${` in the text is escaped (`\\${`), so it is drawn as typed.
  """

  defstruct [:text, bind: [], __spark_metadata__: nil]

  @type source :: {:page, atom} | {:context, atom, atom}

  @type t :: %__MODULE__{text: String.t(), bind: [{atom, source}]}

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
  def page?(%__MODULE__{bind: bind}), do: Enum.any?(bind, &match?({_name, {:page, _key}}, &1))

  @doc """
  The entityPage's `description` for `description`, whose text is already
  translated: the text itself when nothing is bound, else a `formatString`
  call.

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
