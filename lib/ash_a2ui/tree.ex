defmodule AshA2ui.Tree do
  @moduledoc """
  The `:tree` component: entries with entries below them, read when they are
  opened (admin catalog 3.56).

      context :part do
        resource MyApp.Parts.Part
        picker false
      end

      component :tree, :parts do
        label "Parts"
        source MyApp.PartsTree
        context :part
      end

  The `source` (`AshA2ui.Tree.Source`) answers with the entries at the top, and
  with those below an entry, as the surface's actor and tenant. Choosing an entry
  selects it in the `context`. The selection is the entry's id, read as any other
  selection is: a record the reader may not see is not chosen.

  ## What a tree never does

  The server decides these, whatever the source says:

    * What is below an entry that could not be read is said to be unread, at that entry. It
      is never drawn as having nothing below it, and it can be tried again.
    * An entry that has not been opened is not known to have anything below it,
      and is drawn as one that can be opened. Only an empty answer makes it an end.
    * An entry that is among those above it ends there: it says so, and is not
      opened. One whose id another entry beside it has cannot be told from it: it
      says so, and is neither opened nor chosen.
    * Something that is not an entry is drawn as one that could not be read.
    * A branch has at most 500 entries, a tree at most 32 levels (6 on the basic
      catalog) and 100 open branches. What is left out is said where it is missing.

  ## The state

  A whole tree is bound at `/tree/<name>`:

    * `status`: `"ok"`, `"empty"` or `"failed"`;
    * `notices`: `[%{"text" => words}]`, what there is to say of it as a whole;
    * `open`: the entries that are open, each as the ids on the way to it;
    * `nodes`: the entries at the top. Each has

      * `key`, unlike that of any other entry, and `path`, the ids on the way to it,
        its own the last;
      * `label`, `badge` (`text`, `tone`), `assurance`, `stale` and `meta`
        (`[%{"label", "text"}]`), in words, empty where there is nothing to say;
      * `state`: `"closed"`, `"open"`, `"leaf"`, `"failed"` (what is below it could
        not be read) or `"shut"` (it cannot be opened);
      * `notes`: why, in words;
      * `toggle`, `select` and `link`: what can be done with it, each a list of one
        or none;
      * `nodes`: the entries below it, while it is open.

  On the basic catalog an entry also has `words`, its badge, assurance and
  staleness in one line, a list of one or none, and its link a `markdown`. What
  could be read as Markdown in the host's words is escaped there.

  ## Opening

  A renderer sends the `tree` event with the `tree`'s name, the `open` list, the
  `path` of an entry and `to`, `"open"` or `"closed"`. The answer is the whole state
  with those open. `AshA2ui.LiveRenderer` keeps what is open when it refreshes the
  page; elsewhere pass `tree_state: %{"<name>" => open}` to
  `AshA2ui.Info.build_data_model/2`.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{Component, L10n, ResolvedView, RowLayout, World, Written}

  require Logger

  @max_entries 500
  @max_levels 32
  @basic_levels 6
  @max_open 100

  @typedoc "A resolved `:tree` component."
  @type resolved :: %{
          name: atom,
          component: Component.t(),
          source: module,
          context: atom,
          path: String.t()
        }

  @doc "The reserved data-model path of a tree's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/tree/#{name}"

  @doc false
  @spec resolve([Component.t()]) :: [resolved]
  def resolve(components) do
    for %{name: :tree} = component <- components do
      name = Component.key(component)

      %{
        name: name,
        component: component,
        source: component.source,
        context: component.context,
        path: data_path(name)
      }
    end
  end

  @doc false
  # How many levels the basic catalog's templates are written out for.
  def basic_levels, do: @basic_levels

  # --- reading ------------------------------------------------------------------

  @doc """
  Reads every tree of the surface for one render: `%{name => state}`, the
  states as they go to `/tree/<name>`. `opts` carries `:actor`, `:tenant`,
  `:as_of`, `:locale` and `:tree_state`, what is open (`%{"<name>" => [path]}`).
  """
  @spec load_all(ResolvedView.t(), keyword) :: %{atom => map}
  def load_all(%ResolvedView{trees: trees} = view, opts) do
    open = with open when not is_map(open) <- opts[:tree_state], do: %{}
    Map.new(trees, &{&1.name, load(view, &1, open[to_string(&1.name)], opts)})
  end

  @doc """
  Answers the `tree` event of a renderer: the tree's state with the entries of
  `"open"` open, and the one of `"path"` opened or closed.
  """
  @spec turn(ResolvedView.t(), resolved, map, keyword) :: map
  def turn(view, tree, context, opts) do
    open = paths(context["open"])

    case {paths([context["path"]]), context["to"]} do
      {[path], "closed"} ->
        load(view, tree, Enum.reject(open, &List.starts_with?(&1, path)), opts)

      {[path], _open} ->
        view |> load(tree, [path | open], opts) |> told(path, view.l10n)

      {[], _nothing} ->
        load(view, tree, open, opts)
    end
  end

  # The entry asked for may be gone since the reader saw it.
  defp told(%{"status" => "ok"} = state, path, l10n) do
    if at(state, path),
      do: state,
      else:
        Map.update!(state, "notices", &[notice(l10n, msg("That entry is no longer here.")) | &1])
  end

  defp told(state, _path, _l10n), do: state

  defp at(state, path) do
    Enum.reduce_while(path, state, fn id, %{"nodes" => nodes} ->
      case Enum.find(nodes, &(List.last(&1["path"]) == id)) do
        nil -> {:halt, nil}
        node -> {:cont, node}
      end
    end)
  end

  @doc false
  # What a tree says when nothing read it (an encoder called without the values a
  # build loads): that it could not be read, never that it is empty.
  @spec unread(L10n.t()) :: map
  def unread(l10n) do
    %{
      "status" => "failed",
      "notices" => [notice(l10n, msg("This tree could not be read."))],
      "open" => [],
      "nodes" => []
    }
  end

  # `open` came from a browser.
  defp load(view, tree, open, opts) do
    l10n = view.l10n

    # Every entry on the way to an open one is open.
    {open, more} =
      open
      |> paths()
      |> Enum.flat_map(fn path -> Enum.map(1..length(path), &Enum.take(path, &1)) end)
      |> Enum.uniq()
      |> Enum.split(@max_open)

    case source_opts(tree, opts) do
      {:ok, source_opts} ->
        written = Written.new(view)

        read = %{
          tree: tree,
          opts: source_opts,
          open: MapSet.new(open),
          l10n: l10n,
          levels: if(written.basic?, do: @basic_levels, else: @max_levels),
          written: written
        }

        state(read, if(more == [], do: [], else: [too_many(l10n)]))

      :error ->
        unread(l10n)
    end
  end

  defp state(read, notices) do
    case entries(read, :roots, [read.opts]) do
      {:ok, entries} ->
        {nodes, cut} = nodes(read, entries, [])

        none =
          if nodes == [], do: [notice(read.l10n, msg("There is nothing here."))], else: []

        %{
          "status" => if(nodes == [], do: "empty", else: "ok"),
          "notices" => notices ++ none ++ cut,
          "open" => opened(nodes),
          "nodes" => nodes
        }

      :error ->
        # What was open is open again when the next read succeeds.
        %{unread(read.l10n) | "open" => MapSet.to_list(read.open)}
    end
  end

  defp opened(nodes) do
    Enum.flat_map(nodes, fn node ->
      if node["state"] in ["open", "failed"],
        do: [node["path"] | opened(node["nodes"])],
        else: []
    end)
  end

  defp paths(open) when is_list(open) do
    open
    |> Enum.filter(fn path ->
      is_list(path) and path != [] and length(path) <= @max_levels and
        Enum.all?(path, &(is_binary(&1) and &1 != ""))
    end)
    |> Enum.uniq()
  end

  defp paths(_malformed), do: []

  defp source_opts(tree, opts) do
    opts = World.for_component(opts, tree)

    case World.source_opt(opts, tree.source) do
      {:ok, world} ->
        {:ok, opts |> Keyword.take([:actor, :tenant, :as_of, :locale]) |> Keyword.merge(world)}

      {:error, reason} ->
        failed(tree, "", reason)
    end
  end

  # Whatever goes wrong with one branch is a branch that could not be read, not
  # a page that fails.
  defp entries(%{tree: tree}, callback, args) do
    case apply(tree.source, callback, args) do
      entries when is_list(entries) -> proper(tree, callback, entries)
      {:error, reason} -> failed(tree, callback, inspect(reason))
      _other -> failed(tree, callback, "it returned something else than a list")
    end
  catch
    kind, reason -> failed(tree, callback, Exception.format(kind, reason, __STACKTRACE__))
  end

  defp proper(tree, callback, entries) do
    if List.improper?(entries),
      do: failed(tree, callback, "it returned an improper list"),
      else: {:ok, entries}
  end

  defp failed(tree, callback, reason) do
    Logger.error("tree #{inspect(tree.name)}: #{inspect(tree.source)}.#{callback}: #{reason}")
    :error
  end

  # --- the entries ---------------------------------------------------------------

  # The entries of one branch as nodes, and what to say when some are left out.
  defp nodes(read, entries, above) do
    {shown, more} = Enum.split(entries, @max_entries)

    {nodes, _ids} =
      shown
      |> Enum.with_index()
      |> Enum.map_reduce(MapSet.new(), fn {entry, index}, ids ->
        node = node(read, entry, above, index, ids)
        {node, MapSet.put(ids, is_map(entry) && Map.get(entry, :id))}
      end)

    cut = msg("Only the first %{shown} of %{count} entries are shown.")

    {nodes,
     if(more == [],
       do: [],
       else: [
         %{"text" => L10n.t(read.l10n, cut, shown: @max_entries, count: length(entries))}
       ]
     )}
  end

  defp node(%{l10n: l10n} = read, entry, above, index, ids) do
    case entry_id(entry) do
      id when is_binary(id) ->
        path = above ++ [id]
        drawn = drawn(read, entry, path)

        cond do
          MapSet.member?(ids, id) ->
            why =
              msg("Another entry here has the same id, so this one cannot be opened or chosen.")

            shut(%{drawn | "select" => []}, why, {index, l10n})

          id in above ->
            shut(
              drawn,
              msg("This entry is also above, so it is not opened again here."),
              {index, l10n}
            )

          length(path) >= read.levels ->
            shut(
              drawn,
              msg("Entries below this one are not shown: there are too many levels."),
              {index, l10n}
            )

          MapSet.member?(read.open, path) ->
            open(read, entry, drawn)

          true ->
            %{drawn | "state" => "closed", "toggle" => toggle("open", msg("Open"), path, l10n)}
        end

      nil ->
        %{label: L10n.t(l10n, msg("An entry that could not be read"))}
        |> then(&drawn(read, &1, above ++ [""]))
        |> shut(nil, {index, l10n})
    end
  end

  # Text, since a browser sends it back.
  defp entry_id(%{id: id}) when is_binary(id) and id != "",
    do: if(String.valid?(id), do: id)

  defp entry_id(_not_an_entry), do: nil

  defp shut(node, why, {index, l10n}) do
    # Its path is not its own.
    %{
      node
      | "state" => "shut",
        "key" => "#{node["key"]}##{index}",
        "notes" => if(why, do: [notice(l10n, why)], else: [])
    }
  end

  defp open(%{l10n: l10n} = read, entry, %{"path" => path} = drawn) do
    with {:ok, entries} <- entries(read, :children, [entry, read.opts]),
         {[_ | _] = nodes, cut} <- nodes(read, entries, path) do
      %{
        drawn
        | "state" => "open",
          "toggle" => toggle("closed", msg("Close"), path, l10n),
          "notes" => cut,
          "nodes" => nodes
      }
    else
      {[], _cut} ->
        %{
          drawn
          | "state" => "leaf",
            "notes" => [notice(l10n, msg("There is nothing below this."))]
        }

      :error ->
        %{
          drawn
          | "state" => "failed",
            "toggle" => toggle("open", msg("Try again"), path, l10n),
            "notes" => [notice(l10n, msg("What is below this could not be read."))]
        }
    end
  end

  @doc false
  # An entry as it goes to the page, for a component that has entries of its own (see
  # `AshA2ui.Graph`).
  @spec entry(map, [String.t()], Written.t()) :: map
  def entry(entry, path, written),
    do: drawn(%{l10n: written.l10n, written: written}, entry, path)

  defp drawn(%{l10n: l10n} = read, entry, path) do
    node = %{
      "key" => Jason.encode!(path),
      "path" => path,
      "label" =>
        Written.words(read.written, Map.get(entry, :label)) ||
          L10n.t(l10n, msg("An entry without a name")),
      "badge" => badge(Map.get(entry, :badge), read.written),
      "assurance" => assurance(Map.get(entry, :assurance), l10n),
      "stale" =>
        if(Map.get(entry, :stale?) == true, do: L10n.t(l10n, msg("Out of date")), else: ""),
      "meta" => meta(Map.get(entry, :meta), read),
      "state" => "closed",
      "notes" => [],
      "toggle" => [],
      "select" => if(Map.get(entry, :selectable) == true, do: [%{"id" => entry.id}], else: []),
      "link" => Written.link(read.written, Map.get(entry, :href)),
      "nodes" => []
    }

    if read.written.basic?, do: basic(node), else: node
  end

  defp basic(node) do
    said = [node["badge"]["text"], node["assurance"], node["stale"]]
    said = said |> Enum.reject(&(&1 == "")) |> Enum.join(", ")

    Map.put(node, "words", if(said == "", do: [], else: [%{"text" => said}]))
  end

  defp toggle(to, label, path, l10n),
    do: [%{"to" => to, "text" => L10n.t(l10n, label), "path" => path}]

  defp badge(%{text: words} = badge, written) do
    tone = Map.get(badge, :tone)
    tone = if tone in RowLayout.tones(), do: tone, else: :neutral
    %{"text" => Written.words(written, words) || "", "tone" => to_string(tone)}
  end

  defp badge(_none, _written), do: %{"text" => "", "tone" => "neutral"}

  defp assurance(nil, _l10n), do: ""

  defp assurance(level, l10n) when level in 0..5,
    do: L10n.t(l10n, msg("Assurance: %{level} of 5"), level: level)

  defp assurance(_other, l10n), do: L10n.t(l10n, msg("Assurance: not known"))

  defp meta(%{} = meta, read) when not is_struct(meta) do
    for {label, value} <- Enum.sort(meta),
        label = Written.words(read.written, if(is_atom(label), do: to_string(label), else: label)),
        do: %{"label" => label, "text" => fact(value, read)}
  end

  defp meta(_none, _read), do: []

  defp fact(number, _read) when is_number(number), do: to_string(number)

  defp fact(value, read),
    do: Written.words(read.written, value) || L10n.t(read.l10n, msg("Not known"))

  defp too_many(l10n) do
    words = msg("Too many entries are open: only %{count} of them are shown open.")
    %{"text" => L10n.t(l10n, words, count: @max_open)}
  end

  defp notice(l10n, message), do: %{"text" => L10n.t(l10n, message)}

  @doc false
  # The words the renderer says itself.
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    %{
      "unavailable" => L10n.t(l10n, msg("This tree could not be read.")),
      "reading" => L10n.t(l10n, msg("Reading"))
    }
  end
end
