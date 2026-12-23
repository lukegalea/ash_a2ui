defmodule AshA2ui.Shell.Records do
  @moduledoc """
  What the launcher says of a lookup (`AshA2ui.Shell.Search`): the rows of the
  records it found, how many there are, and where it could not look.
  `AshA2ui.Shell.Component` draws it.

  What was found, nothing found, and could not be searched are three different
  things. A lookup that failed anywhere never says that nothing was found.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.{L10n, Label}
  alias AshA2ui.Shell
  alias AshA2ui.Shell.Search

  # The most records listed of one surface, unless the host says, and in all.
  @per_surface 5
  @most 8

  # The most surfaces named as not searched.
  @named 4

  @typedoc """
  `rows` are items of the shell. `status` says what came of the lookup, and
  `failed` what could not be searched; either is `""` when there is nothing to
  say.
  """
  @type t :: %{rows: [Shell.item()], status: String.t(), failed: String.t()}

  @doc """
  Looks `text` up in `entries` with the host's `opts`
  (`c:AshA2ui.Shell.Host.search_opts/1`). Reads, so the component calls it
  outside the page's process. One record more than is listed is read of each
  surface, so that what is left out is known.
  """
  @spec find(String.t(), [Search.entry()], keyword()) :: {Search.result(), pos_integer()}
  def find(text, entries, opts) do
    {limit, opts} = Keyword.pop(opts, :limit, @per_surface)
    {Search.find(text, entries, [limit: limit + 1] ++ opts), limit}
  end

  @doc "What there is to say while `find/3` has not answered."
  @spec waiting(L10n.t()) :: t()
  def waiting(l10n),
    do: %{rows: [], status: L10n.t(l10n, msg("Looking for records…")), failed: ""}

  @doc "What there is to say when `find/3` did not answer at all."
  @spec unavailable(L10n.t()) :: t()
  def unavailable(l10n),
    do: %{rows: [], status: "", failed: L10n.t(l10n, msg("Records could not be searched."))}

  @doc """
  What `find/3` found for `text`. `surfaces` are the shell's, which a record is
  opened on and named after.
  """
  @spec found({Search.result(), pos_integer()}, String.t(), [Shell.surface()], L10n.t()) :: t()
  def found({%{hits: hits, failed: failed}, limit}, text, surfaces, l10n) do
    listed =
      hits
      |> Enum.group_by(& &1.key)
      |> then(fn by_key -> hits |> Enum.map(& &1.key) |> Enum.uniq() |> Enum.map(&by_key[&1]) end)
      |> Enum.flat_map(&Enum.take(&1, limit))
      |> Enum.take(@most)

    %{
      rows: Enum.map(listed, &row(&1, text, surfaces, l10n)),
      status: status(length(listed), length(hits), failed, l10n),
      failed: failed(failed, surfaces, l10n)
    }
  end

  defp row(hit, text, surfaces, l10n) do
    surface = surface(hit.entry, surfaces)
    field = L10n.metadata(l10n, Label.humanize(hit.field))

    %{
      label: hit.label || text,
      detail: "#{surface["title"]} · #{L10n.t(l10n, msg("matched on %{field}"), field: field)}",
      group: L10n.t(l10n, msg("Records")),
      section: "records",
      action: {:invoke, {:open_surface, surface, {:record, hit.id}}}
    }
  end

  # The shell's own entry, as the host's `invoke/3` gets it for any surface.
  defp surface(entry, surfaces) do
    id = to_string(entry.key)
    surface = Enum.find(surfaces, %{"id" => id, "title" => Label.humanize(id)}, &(&1["id"] == id))
    if entry[:title], do: %{surface | "title" => entry.title}, else: surface
  end

  defp status(0, _found, [], l10n), do: L10n.t(l10n, msg("No record found."))
  defp status(0, _found, _failed, _l10n), do: ""

  defp status(listed, found, _failed, l10n) when found > listed,
    do: L10n.t(l10n, msg("There are more records. The first %{count} are listed."), count: listed)

  defp status(listed, _found, _failed, l10n),
    do: L10n.tn(l10n, msg_plural("%{count} record found.", "%{count} records found."), listed)

  defp failed([], _surfaces, _l10n), do: ""

  defp failed(failed, _surfaces, l10n) when length(failed) > @named,
    do: L10n.t(l10n, msg("%{count} surfaces could not be searched."), count: length(failed))

  defp failed(failed, surfaces, l10n) do
    L10n.t(l10n, msg("Could not search %{surfaces}."),
      surfaces: Enum.map_join(failed, ", ", &surface(&1, surfaces)["title"])
    )
  end
end
