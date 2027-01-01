defmodule AshA2ui.Graph do
  @moduledoc """
  The `:graph` component: things and what connects them (admin catalog 3.58).

      context :job do
        resource MyApp.Jobs.Job
        picker false
      end

      component :graph, :lineage do
        label "What feeds what"
        source MyApp.JobGraph
        context :job
      end

  The `source` (`AshA2ui.Graph.Source`) answers with nodes and edges, as the surface's
  actor and tenant. Choosing a node selects it in the `context`, like a picker does.

  ## What a graph never does

  The server decides these, whatever the source says:

    * A node that could not be resolved is never hidden. It is drawn in a group of its
      own that says how many there are, and it is the last to be left out of a graph that
      is too large. An edge to an id that no node has is drawn to such a node.
    * A connection that is only declared is never drawn as one that was observed. The
      two lines differ, and the words say which it is.
    * What is drawn is also written. Beside the drawing is an outline with every node,
      what it is, and every connection of it. It is what the keyboard and a screen reader
      use, what is there when nothing can be drawn, and what the basic catalog shows.
    * At most 500 nodes and 1000 connections are drawn, and what is left out is said.

  Past 45 connections the admin catalog also offers a table of which node connects to
  which, since lines that cross are hard to follow.

  ## The state

  A graph is bound whole at `/graph/<name>`:

    * `status`: `"ok"`, `"empty"` or `"failed"`;
    * `notices`: `[%{"text" => words}]`, and `counts`, how many there are, in words;
    * `nodes`: `[%{"key", "label", "said", "tone", "unresolved", "select"}]`. `said` is
      everything else the drawing shows of the node, in words. `select` is
      `[%{"id" => id}]`, or `[]` for a node that cannot be chosen. A node may carry
      `mark`, how far it is settled (one of `AshA2ui.Mark.marks/0`, as text): the
      source's, except that a node that could not be resolved is `"unknown"` whatever
      it says. The mark's word leads `said` and the outline entry's badge, which carries
      the same `mark`;
    * `edges`: `[%{"from", "to", "label", "said", "contains", "observed"}]`, where `from` and
      `to` are keys of nodes and `said` is the label with whether it was observed;
    * `matrix`: `%{"rows", "columns", "notices"}`, keys of nodes, all empty for a graph
      that is small enough to follow;
    * `outline`: the state of a tree (see `AshA2ui.Tree`), every branch of it open. An
      entry's `meta` are its connections.

  On the basic catalog `nodes`, `edges` and the matrix are empty: the outline has it all.
  """

  import AshA2ui.Gettext, only: [msg: 1]

  alias AshA2ui.{Component, L10n, Label, Mark, ResolvedView, RowLayout, Tree, World, Written}

  require Logger

  @max_nodes 500
  @max_edges 1000
  @max_matrix 100
  @max_levels 32
  # Lines are easier to follow than a table up to here.
  @matrix_from 45

  @typedoc "A resolved `:graph` component."
  @type resolved :: %{
          name: atom,
          component: Component.t(),
          source: module,
          context: atom,
          path: String.t()
        }

  @doc "The reserved data-model path of a graph's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/graph/#{name}"

  @doc false
  @spec resolve([Component.t()]) :: [resolved]
  def resolve(components) do
    for %{name: :graph} = component <- components do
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

  @doc """
  Reads every graph of the surface for one render: `%{name => state}`, the states as they
  go to `/graph/<name>`. `selected` is the surface's context selection
  (`AshA2ui.ContextRunner.selected/2`); `opts` carries `:actor`, `:tenant`, `:as_of` and
  `:locale`.
  """
  @spec load_all(ResolvedView.t(), map, keyword) :: %{atom => map}
  def load_all(%ResolvedView{graphs: graphs} = view, selected, opts) do
    Map.new(graphs, &{&1.name, load(&1, view, selected, opts)})
  end

  @doc false
  # What a graph says when nothing read it (an encoder called without the values a build
  # loads): that it could not be read, never that it is empty.
  @spec unread(L10n.t()) :: map
  def unread(l10n), do: blank("failed", L10n.t(l10n, msg("This graph could not be read.")))

  defp blank(status, words) do
    %{
      "status" => status,
      "notices" => [%{"text" => words}],
      "counts" => "",
      "nodes" => [],
      "edges" => [],
      "matrix" => no_matrix(),
      "outline" => outline_state([])
    }
  end

  defp outline_state(nodes),
    do: %{"status" => "ok", "notices" => [], "open" => [], "nodes" => nodes}

  defp no_matrix, do: %{"rows" => [], "columns" => [], "notices" => []}

  # --- reading the source --------------------------------------------------------

  # Whatever goes wrong, while the source answers or while its answer is read, is a
  # graph that could not be read, not a page that fails.
  defp load(graph, view, selected, opts) do
    case answer(graph, view, selected, opts) do
      {:ok, %{nodes: nodes, edges: edges}} when is_list(nodes) and is_list(edges) ->
        state(nodes, edges, Written.new(view))

      {:error, reason} ->
        failed(graph, view, if(is_binary(reason), do: reason, else: inspect(reason)))

      _no_graph ->
        failed(graph, view, "it returned something else than {:ok, %{nodes: [_], edges: [_]}}")
    end
  catch
    kind, reason -> failed(graph, view, Exception.format(kind, reason, __STACKTRACE__))
  end

  defp failed(graph, view, reason) do
    Logger.error("graph #{inspect(graph.name)}: #{inspect(graph.source)}.graph/2: #{reason}")
    unread(view.l10n)
  end

  defp answer(graph, view, selected, opts) do
    opts = World.for_component(opts, graph)

    context = %{
      name: graph.name,
      surface_id: view.surface_id,
      contexts: Map.new(view.context_order, &{&1, get_in(selected, [&1, :value])})
    }

    source_opts = [
      actor: opts[:actor],
      tenant: opts[:tenant],
      as_of: opts[:as_of],
      locale: opts[:locale]
    ]

    with {:ok, world} <- World.source_opt(opts, graph.source),
         do: graph.source.graph(context, Keyword.merge(source_opts, world))
  end

  # --- the state -------------------------------------------------------------------

  defp state([], [], %{l10n: l10n}),
    do: blank("empty", L10n.t(l10n, msg("There is nothing here.")))

  defp state(nodes, edges, %{l10n: l10n} = written) do
    {edges, unreadable} = Enum.split_with(edges, &edge?/1)
    all = described(nodes) ++ undescribed(nodes, edges)
    {nodes, left_out} = shown(all)
    keys = Map.new(nodes, &{&1.id, &1.key})

    {edges, loose} =
      Enum.split_with(edges, &(is_map_key(keys, &1.from) and is_map_key(keys, &1.to)))

    {edges, more} = Enum.split(edges, @max_edges)
    edges = Enum.map(edges, &edge(&1, keys, written))
    nodes = Enum.map(nodes, &Map.put(&1, :entry, entry(&1, written)))
    unresolved = Enum.count(all, & &1.unresolved)

    notices = [
      left_out > 0 &&
        Written.notice(written, msg("Only %{shown} of %{count} nodes are shown."),
          shown: length(nodes),
          count: length(all)
        ),
      loose != [] &&
        Written.notice(
          written,
          msg("Connections left out because a node of theirs is not shown: %{count}"),
          count: length(loose)
        ),
      more != [] &&
        Written.notice(
          written,
          msg("Only the first %{shown} of %{count} connections are shown."),
          shown: @max_edges,
          count: @max_edges + length(more)
        ),
      unreadable != [] &&
        Written.notice(written, msg("Connections that could not be read: %{count}"),
          count: length(unreadable)
        )
    ]

    Map.merge(
      %{
        "status" => "ok",
        "notices" => Enum.filter(notices, & &1),
        "counts" =>
          L10n.t(
            l10n,
            msg("Nodes: %{nodes}, connections: %{edges}, not resolved: %{unresolved}"),
            nodes: length(all),
            edges: length(edges) + length(more) + length(loose) + length(unreadable),
            unresolved: unresolved
          ),
        "outline" => outline_state(outline(nodes, edges, written))
      },
      drawing(nodes, edges, written)
    )
  end

  # The basic catalog draws the outline only.
  defp drawing(_nodes, _edges, %{basic?: true}),
    do: %{"nodes" => [], "edges" => [], "matrix" => no_matrix()}

  defp drawing(nodes, edges, written) do
    %{
      "nodes" =>
        for %{entry: entry} = node <- nodes do
          said =
            [entry["badge"]["text"], entry["assurance"]] ++ Enum.map(entry["notes"], & &1["text"])

          %{
            "key" => node.key,
            "label" => entry["label"],
            "said" => said |> Enum.reject(&(&1 == "")) |> Enum.join(", "),
            "tone" => entry["badge"]["tone"],
            "unresolved" => node.unresolved,
            "select" => entry["select"]
          }
          |> put_mark(entry["mark"])
        end,
      "edges" =>
        for edge <- edges do
          %{
            "from" => edge.from,
            "to" => edge.to,
            "label" => edge.label,
            "said" => "#{edge.label} (#{edge.how})",
            "contains" => edge.contains?,
            "observed" => edge.observed?
          }
        end,
      "matrix" => matrix(nodes, edges, written)
    }
  end

  defp matrix(_nodes, edges, _written) when length(edges) <= @matrix_from, do: no_matrix()

  defp matrix(nodes, edges, written) do
    [rows, columns] =
      for ends <- [:from, :to] do
        used = MapSet.new(edges, &Map.fetch!(&1, ends))
        for %{key: key} <- nodes, key in used, do: key
      end

    words = msg("The table has the first %{count} rows and columns. The outline has everything.")

    %{
      "rows" => Enum.take(rows, @max_matrix),
      "columns" => Enum.take(columns, @max_matrix),
      "notices" =>
        if(max(length(rows), length(columns)) > @max_matrix,
          do: [Written.notice(written, words, count: @max_matrix)],
          else: []
        )
    }
  end

  # --- the nodes -------------------------------------------------------------------

  # The nodes as the source gave them. One whose id another has is drawn, and no edge is
  # its own.
  defp described(nodes) do
    {nodes, _ids} =
      nodes
      |> Enum.with_index()
      |> Enum.map_reduce(MapSet.new(), fn {node, index}, ids ->
        node = if is_map(node), do: node, else: %{}
        id = id(Map.get(node, :id))
        own? = id != nil and not MapSet.member?(ids, id)

        {%{
           node: node,
           id: if(own?, do: id),
           key: if(own?, do: key([id]), else: key([id, index])),
           unresolved: id == nil or Map.get(node, :unresolved) == true,
           twice?: id != nil and not own?
         }, MapSet.put(ids, id)}
      end)

    nodes
  end

  # The ends of edges that no node describes.
  defp undescribed(nodes, edges) do
    known = for %{id: id} <- nodes, into: MapSet.new(), do: id

    for id <- edges |> Enum.flat_map(&[&1.from, &1.to]) |> Enum.uniq(), id not in known do
      %{node: %{id: id, label: id}, id: id, key: key([id]), unresolved: true, twice?: false}
    end
  end

  defp key(parts), do: Jason.encode!(parts)

  # Text, since a browser sends it back.
  defp id(id) when is_binary(id) and id != "", do: if(String.valid?(id), do: id)
  defp id(_no_id), do: nil

  # What is not resolved is the last to be left out.
  defp shown(nodes) when length(nodes) <= @max_nodes, do: {nodes, 0}

  defp shown(nodes) do
    {unresolved, resolved} = Enum.split_with(nodes, & &1.unresolved)
    keys = (unresolved ++ resolved) |> Enum.take(@max_nodes) |> MapSet.new(& &1.key)
    {Enum.filter(nodes, &(&1.key in keys)), length(nodes) - @max_nodes}
  end

  # The node as an entry of the outline (see `AshA2ui.Tree`). What the drawing says of it
  # is taken from here, so the two cannot differ.
  defp entry(%{node: node} = read, %{l10n: l10n} = written) do
    tone = Map.get(node, :tone)
    tone = if tone in RowLayout.tones(), do: tone, else: :neutral
    mark = mark(read, node)

    said = [
      mark && Mark.label(mark, l10n),
      words_of(Map.get(node, :kind), l10n),
      tone_words(tone, l10n)
    ]

    %{
      id: read.id,
      label: if(read.id || read.twice?, do: Map.get(node, :label), else: nil),
      badge: %{text: said |> Enum.reject(&is_nil/1) |> Enum.join(", "), tone: tone},
      assurance: Map.get(node, :assurance),
      href: Map.get(node, :href),
      selectable: read.id != nil and not read.unresolved
    }
    |> Tree.entry([read.key], written)
    |> Map.merge(%{"state" => "leaf", "notes" => notes(read, written)})
    |> put_mark(mark && Atom.to_string(mark))
    |> name(read, l10n)
  end

  # How far a node is settled: one that could not be resolved is unknown, whatever its
  # source says; any other is the source's mark when it is one.
  defp mark(%{unresolved: true}, _node), do: :unknown

  defp mark(_read, node) do
    mark = Map.get(node, :mark)
    if Mark.valid?(mark), do: mark
  end

  defp put_mark(map, nil), do: map
  defp put_mark(map, mark), do: Map.put(map, "mark", mark)

  defp name(entry, %{id: nil, twice?: false}, l10n),
    do: %{entry | "label" => L10n.t(l10n, msg("A node that could not be read"))}

  defp name(entry, _read, _l10n), do: entry

  defp notes(%{twice?: true}, written) do
    [Written.notice(written, msg("Another node has the same id, so this one cannot be chosen."))]
  end

  defp notes(%{unresolved: true}, written), do: [Written.notice(written, msg("Not resolved"))]
  defp notes(_node, _written), do: []

  defp words_of(name, l10n) when is_atom(name) and not is_nil(name),
    do: Label.resolve(l10n, nil, name)

  defp words_of(name, l10n) when is_binary(name) do
    name = name |> String.replace_invalid() |> String.trim()
    if name != "", do: Label.resolve(l10n, nil, name)
  end

  defp words_of(_none, _l10n), do: nil

  # A colour says nothing to who does not see it.
  defp tone_words(:info, l10n), do: L10n.t(l10n, msg("To note"))
  defp tone_words(:success, l10n), do: L10n.t(l10n, msg("In order"))
  defp tone_words(:warning, l10n), do: L10n.t(l10n, msg("Needs attention"))
  defp tone_words(:danger, l10n), do: L10n.t(l10n, msg("Problem"))
  defp tone_words(:accent, l10n), do: L10n.t(l10n, msg("Highlighted"))
  defp tone_words(_neutral, _l10n), do: nil

  # --- the edges -------------------------------------------------------------------

  defp edge?(%{from: from, to: to}), do: id(from) != nil and id(to) != nil
  defp edge?(_not_an_edge), do: false

  defp edge(edge, keys, %{l10n: l10n} = written) do
    kind = Map.get(edge, :kind)
    observed = Map.get(edge, :observed)

    label =
      Written.words(written, Map.get(edge, :label)) ||
        Written.words(written, words_of(kind, l10n)) || L10n.t(l10n, msg("Connected"))

    %{
      from: keys[edge.from],
      to: keys[edge.to],
      label: label,
      how: how(observed, l10n),
      contains?: kind in [:contains, "contains"],
      observed?: observed == true
    }
  end

  defp how(true, l10n), do: L10n.t(l10n, msg("observed"))
  defp how(false, l10n), do: L10n.t(l10n, msg("declared, not observed"))
  defp how(_not_said, l10n), do: L10n.t(l10n, msg("not known whether it was observed"))

  # --- the outline ------------------------------------------------------------------

  # Every node once, below what contains it. A node whose container is itself below it, or
  # that would be too deep, stands at the top: where it belongs is then said with its
  # connections, as all of them are.
  defp outline(nodes, edges, %{l10n: l10n} = written) do
    of = Map.new(nodes, &{&1.key, &1})
    {group, placed} = Enum.split_with(nodes, & &1.unresolved)

    inside =
      edges
      |> Enum.filter(&(&1.contains? and not of[&1.from].unresolved and not of[&1.to].unresolved))
      |> Enum.uniq_by(& &1.to)

    below = Enum.group_by(inside, & &1.from, & &1.to)
    contained = MapSet.new(inside, & &1.to)
    {first, rest} = Enum.split_with(placed, &(&1.key not in contained))
    levels = if written.basic?, do: Tree.basic_levels(), else: @max_levels

    {trees, _seen} =
      Enum.flat_map_reduce(first ++ rest, MapSet.new(), fn node, seen ->
        walk(node.key, below, levels, seen)
      end)

    nested = trees |> pairs() |> MapSet.new()
    facts = facts(edges, of, nested, l10n)

    Enum.map(trees, &placed(&1, of, facts, [])) ++ unresolved(group, of, facts, l10n)
  end

  # `{key, [tree]}`, with those that were placed before left out.
  defp walk(key, below, levels, seen) do
    if MapSet.member?(seen, key) do
      {[], seen}
    else
      seen = MapSet.put(seen, key)
      keys = if levels > 1, do: Map.get(below, key, []), else: []
      {children, seen} = Enum.flat_map_reduce(keys, seen, &walk(&1, below, levels - 1, &2))
      {[{key, children}], seen}
    end
  end

  defp pairs(trees) do
    Enum.flat_map(trees, fn {key, children} ->
      for({child, _below} <- children, do: {key, child}) ++ pairs(children)
    end)
  end

  # What connects each node, both ways. What a node contains is below it, and said there.
  defp facts(edges, of, nested, l10n) do
    edges
    |> Enum.flat_map(fn edge ->
      from = %{
        "label" => L10n.t(l10n, msg("%{connection}, from"), connection: edge.label),
        "text" => "#{of[edge.from].entry["label"]} (#{edge.how})"
      }

      to = %{"label" => edge.label, "text" => "#{of[edge.to].entry["label"]} (#{edge.how})"}

      if edge.contains? and MapSet.member?(nested, {edge.from, edge.to}),
        do: [{edge.to, from}],
        else: [{edge.from, to}, {edge.to, from}]
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp placed({key, children}, of, facts, above) do
    path = above ++ [key]

    entry =
      Map.merge(of[key].entry, %{
        "key" => key,
        "path" => path,
        "meta" => Map.get(facts, key, [])
      })

    case Enum.map(children, &placed(&1, of, facts, path)) do
      [] -> entry
      nodes -> %{entry | "state" => "open", "nodes" => nodes}
    end
  end

  defp unresolved([], _of, _facts, _l10n), do: []

  defp unresolved(group, of, facts, l10n) do
    label = L10n.t(l10n, msg("Not resolved: %{count}"), count: length(group))
    path = ["unresolved"]
    entry = Tree.entry(%{label: label}, path, %{l10n: l10n, basic?: false})
    nodes = Enum.map(group, &placed({&1.key, []}, of, facts, path))
    [Map.merge(entry, %{"state" => "open", "nodes" => nodes, "words" => []})]
  end

  @doc false
  # The words the renderer says itself.
  @spec strings(L10n.t()) :: %{String.t() => String.t()}
  def strings(l10n) do
    %{
      "unavailable" => L10n.t(l10n, msg("This graph could not be read.")),
      "unresolved" => L10n.t(l10n, msg("Not resolved")),
      "observed" => L10n.t(l10n, msg("Observed")),
      "declared" => L10n.t(l10n, msg("Declared, not observed")),
      "contains" => L10n.t(l10n, msg("Contains")),
      "layout" => L10n.t(l10n, msg("How it is drawn")),
      "drawing" => L10n.t(l10n, msg("Drawing")),
      "matrix" => L10n.t(l10n, msg("Table")),
      "from" => L10n.t(l10n, msg("From")),
      "to" => L10n.t(l10n, msg("To")),
      "zoomIn" => L10n.t(l10n, msg("Zoom in")),
      "zoomOut" => L10n.t(l10n, msg("Zoom out")),
      "fit" => L10n.t(l10n, msg("Show all of it"))
    }
  end
end
