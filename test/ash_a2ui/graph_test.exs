defmodule AshA2ui.GraphTest do
  @moduledoc """
  The `:graph` component (admin catalog 3.58): what its source's answers become on the
  wire in both catalogs, that the drawing and the outline say the same, what is never
  hidden, what is left out of a large one, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case, async: false

  import AshA2ui.Test.JobGraph, only: [edge: 2, edge: 3, jobs: 0, node: 1, node: 2]
  import ExUnit.CaptureIO
  import ExUnit.CaptureLog
  import Kernel, except: [node: 1]

  alias AshA2ui.{Graph, Info}
  alias AshA2ui.Test.{JobGraphLayoutUI, JobGraphUI, SchemaHelper, Surface}

  defp build(answer, opts \\ [], ui \\ JobGraphUI) do
    graph = if is_function(answer, 2), do: answer, else: fn _context, _opts -> answer end

    opts =
      Keyword.merge([authorize?: false, actor: %{graph: graph}, catalog: :admin_v1], opts)

    [message] = Info.build_surface(ui, opts)
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp state(answer, opts \\ []),
    do: Surface.data_model(build(answer, opts))["graph"]["lineage"]

  defp state_of(nodes, edges), do: state({:ok, %{nodes: nodes, edges: edges}})

  defp words(%{"notices" => notices}), do: Enum.map(notices, & &1["text"])

  # The outline as `{label, [facts], [below]}`.
  defp outline(%{"outline" => %{"nodes" => nodes}}), do: entries(nodes)

  defp entries(nodes) do
    for node <- nodes do
      facts = for fact <- node["meta"], do: "#{fact["label"]}: #{fact["text"]}"
      {node["label"], facts, entries(node["nodes"])}
    end
  end

  defp labels(entries),
    do: Enum.map(entries, fn {label, _facts, below} -> {label, labels(below)} end)

  defp flat(entries), do: Enum.flat_map(entries, fn {l, f, below} -> [{l, f} | flat(below)] end)

  describe "what could not be read" do
    test "is never an empty graph, whatever the source does, and the reason stays here" do
      answers = [
        fn _context, _opts -> raise "secret reason" end,
        fn _context, _opts -> exit("secret reason") end,
        fn _context, _opts -> throw("secret reason") end,
        nil,
        {:ok, nil},
        {:ok, %{nodes: []}},
        {:ok, %{nodes: nil, edges: []}},
        {:ok, %{nodes: [node("a") | node("b")], edges: []}},
        {:error, "secret reason"},
        jobs()
      ]

      for answer <- answers do
        log =
          capture_log(fn ->
            state = state(answer)
            assert %{"status" => "failed", "nodes" => [], "outline" => %{"nodes" => []}} = state
            assert words(state) == ["This graph could not be read."]
            refute inspect(state) =~ "secret"
          end)

        assert log =~ "graph :lineage: AshA2ui.Test.JobGraph.graph/2"
      end

      assert %{"status" => "failed"} = Graph.unread(nil)
    end

    test "an empty one is another thing" do
      state = state_of([], [])
      assert state["status"] == "empty"
      assert words(state) == ["There is nothing here."]
    end

    test "a node or an edge that is none is drawn or counted, not dropped" do
      state =
        state_of([node("a"), nil, %{label: "no id"}, %{id: 7}], [
          edge("a", "a"),
          nil,
          %{from: "a"}
        ])

      assert Enum.map(state["nodes"], &{&1["label"], &1["unresolved"], &1["select"]}) == [
               {"A", false, [%{"id" => "a"}]},
               {"A node that could not be read", true, []},
               {"A node that could not be read", true, []},
               {"A node that could not be read", true, []}
             ]

      assert words(state) == ["Connections that could not be read: 2"]
      assert state["counts"] == "Nodes: 4, connections: 3, not resolved: 3"
    end
  end

  describe "the drawing and the outline" do
    test "say the same of every node and every edge" do
      state = state({:ok, jobs()})
      said = state |> outline() |> flat() |> Map.new()

      entries =
        Enum.flat_map(state["outline"]["nodes"], fn entry -> [entry | all_below(entry)] end)

      for node <- state["nodes"] do
        entry = Enum.find(entries, &(&1["key"] == node["key"]))
        assert entry["label"] == node["label"]
        assert entry["select"] == node["select"]
        assert entry["badge"]["tone"] == node["tone"]

        for words <- String.split(node["said"], ", "),
            do: assert(inspect(entry) =~ words)
      end

      names = Map.new(state["nodes"], &{&1["key"], &1["label"]})

      for edge <- state["edges"] do
        how = edge["said"] |> String.replace_prefix(edge["label"] <> " ", "")
        from = "#{edge["label"]}, from: #{names[edge["from"]]} #{how}"
        assert from in said[names[edge["to"]]]

        unless edge["contains"],
          do: assert("#{edge["label"]}: #{names[edge["to"]]} #{how}" in said[names[edge["from"]]])
      end
    end

    defp all_below(entry), do: Enum.flat_map(entry["nodes"], &[&1 | all_below(&1)])

    test "a node stands in what contains it, and what is not resolved in its own group" do
      state = state({:ok, jobs()})

      assert outline(state) == [
               {"Billing", [],
                [
                  {"Load",
                   [
                     "Contains, from: Billing (declared, not observed)",
                     "Feeds: Report (observed)",
                     "Writes to: Ledger (declared, not observed)"
                   ], []},
                  {"Report",
                   [
                     "Contains, from: Billing (declared, not observed)",
                     "Feeds, from: Load (observed)",
                     "Feeds, from: archive (declared, not observed)"
                   ], []}
                ]},
               {"Not resolved: 2", [],
                [
                  {"Ledger", ["Writes to, from: Load (declared, not observed)"], []},
                  {"archive", ["Feeds: Report (declared, not observed)"], []}
                ]}
             ]

      assert state["counts"] == "Nodes: 5, connections: 5, not resolved: 2"

      assert Enum.map(state["nodes"], &{&1["label"], &1["said"], &1["tone"], &1["select"]}) == [
               {"Billing", "System", "neutral", [%{"id" => "billing"}]},
               {"Load", "Job, In order, Assurance: 4 of 5", "success", [%{"id" => "load"}]},
               {"Report", "Job, Problem", "danger", [%{"id" => "report"}]},
               {"Ledger", "Unknown, Table, Not resolved", "neutral", []},
               {"archive", "Unknown, Not resolved", "neutral", []}
             ]

      assert [%{"observed" => false, "contains" => true} | _rest] = state["edges"]
      assert Enum.map(state["edges"], & &1["observed"]) == [false, false, true, false, false]
    end

    test "whether it was observed is said to be unknown when the source does not say" do
      assert [%{"observed" => false, "said" => "Connected (not known whether it was observed)"}] =
               state_of([node("a")], [%{from: "a", to: "a"}])["edges"]
    end

    test "containment that goes round, twice or too deep loses no node and no edge" do
      inside = &edge(&1, &2, %{kind: :contains})
      nodes = for id <- ~w(a b c d), do: node(id)

      state =
        state_of(nodes, [
          inside.("a", "b"),
          inside.("b", "a"),
          inside.("c", "d"),
          inside.("a", "d"),
          inside.("c", "c")
        ])

      assert labels(outline(state)) == [{"C", [{"D", []}]}, {"A", [{"B", []}]}] or
               labels(outline(state)) == [{"A", [{"B", []}]}, {"C", [{"D", []}]}]

      facts = state |> outline() |> flat() |> Map.new()
      assert "Contains, from: B (observed)" in facts["A"]
      assert "Contains: A (observed)" in facts["B"]
      assert facts["D"] == ["Contains, from: C (observed)", "Contains, from: A (observed)"]
      assert "Contains: D (observed)" in facts["A"]

      chain = for n <- 1..40, do: node("n#{n}")
      edges = for n <- 1..39, do: inside.("n#{n}", "n#{n + 1}")
      state = state_of(chain, edges)
      assert state |> outline() |> flat() |> length() == 40

      basic = state({:ok, %{nodes: chain, edges: edges}}, catalog: :basic)
      assert basic |> outline() |> flat() |> length() == 40
      assert depth(outline(basic)) <= AshA2ui.Tree.basic_levels()
    end

    defp depth([]), do: 0
    defp depth(entries), do: 1 + (entries |> Enum.map(&depth(elem(&1, 2))) |> Enum.max())

    test "a second node with an id is drawn, says so, and no edge is its own" do
      state = state_of([node("a"), node("a", %{label: "Other"}), node("b")], [edge("a", "b")])
      assert [first, second, _b] = state["nodes"]
      assert first["key"] != second["key"]
      assert second["select"] == []
      assert second["said"] == "Another node has the same id, so this one cannot be chosen."
      assert [%{"from" => from}] = state["edges"]
      assert from == first["key"]
    end

    test "the host's words are text, what is hidden says so, and no link runs a script" do
      hidden = %Ash.ForbiddenField{field: :name, type: :attribute}
      nasty = node("a", %{label: "<b>*x*</b>", href: "javascript:x", kind: "  ", tone: :loud})
      state = state_of([nasty, node("b", %{label: hidden}), node("c", %{label: 7})], [])

      assert Enum.map(state["nodes"], & &1["label"]) == [
               "<b>*x*</b>",
               "Hidden",
               "An entry without a name"
             ]

      assert [%{"link" => [], "badge" => %{"text" => "", "tone" => "neutral"}} | _rest] =
               state["outline"]["nodes"]

      refute inspect(state) =~ "javascript"
    end
  end

  describe "a mark" do
    defp marked(state), do: Enum.map(state["nodes"], &{&1["label"], &1["mark"], &1["said"]})

    test "is unknown on a node that could not be resolved, whatever the source says" do
      state =
        state_of([node("a", %{kind: :job, unresolved: true, mark: :admitted})], [
          edge("a", "gone")
        ])

      assert marked(state) == [
               {"A", "unknown", "Unknown, Job, Not resolved"},
               {"gone", "unknown", "Unknown, Not resolved"}
             ]
    end

    test "is the source's, drawn with its word first, in the drawing and the outline" do
      state =
        state_of(
          [
            node("a", %{kind: :job, mark: :proposed}),
            node("b", %{kind: :job, mark: :conflicting})
          ],
          []
        )

      assert marked(state) == [
               {"A", "proposed", "Proposed, Job"},
               {"B", "conflicting", "Conflicting, Job"}
             ]

      assert [
               %{"mark" => "proposed", "badge" => %{"text" => "Proposed, Job"}},
               %{"mark" => "conflicting", "badge" => %{"text" => "Conflicting, Job"}}
             ] = state["outline"]["nodes"]
    end

    test "that is not one is none" do
      for mark <- [:nonsense, "proposed", 3, nil] do
        [node] = state_of([node("a", %{kind: :job, mark: mark})], [])["nodes"]
        refute Map.has_key?(node, "mark"), inspect(mark)
        assert node["said"] == "Job"
      end
    end

    test "a graph without marks is what it was" do
      unmarked = state_of([node("a"), node("b")], [edge("a", "b")])
      nones = state_of([node("a", %{mark: nil}), node("b", %{mark: :nonsense})], [edge("a", "b")])
      assert unmarked == nones

      refute Enum.any?(
               unmarked["nodes"] ++ unmarked["outline"]["nodes"],
               &Map.has_key?(&1, "mark")
             )
    end

    test "is written in the basic catalog's outline" do
      state =
        state({:ok, %{nodes: [node("a", %{kind: :job, mark: :stale})], edges: []}},
          catalog: :basic
        )

      assert [%{"words" => [%{"text" => "Stale, Job"}], "mark" => "stale"}] =
               state["outline"]["nodes"]
    end
  end

  describe "a large one" do
    test "keeps what is not resolved, and says what is left out" do
      nodes = for n <- 1..600, do: node("n#{n}")

      state =
        state_of(nodes ++ [node("lost", %{unresolved: true})], [
          edge("n1", "n2"),
          edge("n1", "n600"),
          edge("n1", "gone")
        ])

      assert length(state["nodes"]) == 500

      assert ["Lost", "gone"] ==
               for(%{"unresolved" => true, "label" => label} <- state["nodes"], do: label)

      assert words(state) == [
               "Only 500 of 602 nodes are shown.",
               "Connections left out because a node of theirs is not shown: 1"
             ]

      assert state["counts"] == "Nodes: 602, connections: 3, not resolved: 2"

      edges = for n <- 1..1003, do: edge("a", "b", %{label: "e#{n}"})
      state = state_of([node("a"), node("b")], edges)
      assert length(state["edges"]) == 1000
      assert words(state) == ["Only the first 1000 of 1003 connections are shown."]
      assert state["counts"] == "Nodes: 2, connections: 1003, not resolved: 0"
    end

    test "offers a table past 45 connections" do
      star = fn count -> for n <- 1..count, do: edge("hub", "n#{n}") end
      nodes = fn count -> [node("hub") | for(n <- 1..count, do: node("n#{n}"))] end
      none = %{"rows" => [], "columns" => [], "notices" => []}
      assert state_of(nodes.(45), star.(45))["matrix"] == none

      matrix = state_of(nodes.(46), star.(46))["matrix"]
      assert {1, 46, []} = {length(matrix["rows"]), length(matrix["columns"]), matrix["notices"]}

      matrix = state_of(nodes.(101), star.(101))["matrix"]
      assert length(matrix["columns"]) == 100
      assert [%{"text" => "The table has the first 100 rows" <> _more}] = matrix["notices"]
    end
  end

  test "the source is asked as the reader, with what is selected" do
    test = self()
    at = ~U[2026-10-01 00:00:00Z]

    graph = fn context, opts ->
      send(test, {:graph, context, opts})
      {:ok, jobs()}
    end

    selected = %{"job" => %{"value" => "load", "label" => "Load"}}
    state(graph, tenant: "acme", as_of: at, locale: "fr", context_state: selected)
    assert_received {:graph, context, opts}
    assert context == %{name: :lineage, surface_id: "job_graph", contexts: %{job: "load"}}
    assert [actor: %{graph: ^graph}, as_of: ^at, locale: "fr", tenant: "acme"] = Enum.sort(opts)

    state(graph)
    assert_received {:graph, %{contexts: %{job: nil}}, _opts}
  end

  describe "the admin catalog" do
    test "draws a graphView with the outline as its child" do
      components = Surface.components_by_id(build({:ok, jobs()}))

      assert %{
               "component" => "graphView",
               "label" => "What feeds what",
               "graph" => %{"@path" => "/graph/lineage"},
               "selected" => %{"@path" => "/context/job/value"},
               "selectAction" => %{
                 "action" => "context_select",
                 "context" => %{"context" => "job"}
               },
               "child" => "graph_lineage_outline"
             } = components["graph_lineage"]

      assert %{
               "component" => "treeView",
               "tree" => %{"@path" => "/graph/lineage/outline"},
               "selected" => %{"@path" => "/context/job/value"},
               "selectAction" => %{"action" => "context_select"}
             } = outline = components["graph_lineage_outline"]

      refute outline["openAction"]
    end

    test "in a layout's column" do
      components = Surface.components_by_id(build({:ok, jobs()}, [], JobGraphLayoutUI))
      split = Enum.find(Map.values(components), &(&1["component"] == "splitView"))
      assert inspect(split) =~ "graph_lineage"
    end
  end

  describe "the basic catalog" do
    test "draws the outline, and is sent nothing it does not draw" do
      message = build({:ok, jobs()}, catalog: :basic)
      components = Surface.components_by_id(message)
      refute Enum.any?(Map.values(components), &(&1["component"] in ["graphView", "treeView"]))
      state = Surface.data_model(message)["graph"]["lineage"]
      assert %{"nodes" => [], "edges" => [], "matrix" => %{"rows" => []}} = state
      assert [billing, %{"label" => "Not resolved: 2"}] = state["outline"]["nodes"]

      assert [%{"words" => [%{"text" => "Job, In order, Assurance: 4 of 5"}]}, _report] =
               billing["nodes"]

      assert components["graph_lineage_outline"]["children"]["path"] ==
               "/graph/lineage/outline/nodes"

      button =
        Enum.find(components, fn {id, _} -> id == "graph_lineage_outline_1_select_button" end)

      assert %{"name" => "context_select"} = Surface.event(elem(button, 1)["action"])
    end

    test "no text of the host is read as Markdown" do
      state =
        state(
          {:ok,
           %{nodes: [node("a", %{label: "# *x*"})], edges: [edge("a", "a", %{label: "<b>"})]}},
          catalog: :basic
        )

      assert [{"\\# \\*x\\*", ["\\<b\\>: \\# \\*x\\* (observed)" | _from], []}] = outline(state)
    end
  end

  describe "in another world" do
    setup do
      Application.put_env(:ash_a2ui, :world_provider, AshA2ui.Test.Worlds)
      on_exit(fn -> Application.delete_env(:ash_a2ui, :world_provider) end)
    end

    test "the source is told of it, and one that is not a world's source is not asked" do
      test = self()

      graph = fn _context, opts ->
        send(test, {:world, opts[:world]})
        {:ok, jobs()}
      end

      log =
        capture_log(fn ->
          message = build(graph, [world: AshA2ui.World.open("sim:a")], JobGraphLayoutUI)
          graphs = Surface.data_model(message)["graph"]
          assert %{"status" => "ok"} = graphs["lineage"]
          assert %{"status" => "failed"} = graphs["untold"]
        end)

      assert_received {:world, {:sim, "a"}}
      assert log =~ "UntoldGraph"
    end
  end

  describe "what does not compile" do
    defp compile_component(body, kind \\ ":graph, :lineage") do
      name = "AshA2ui.GraphTest.Compiled#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{name} do
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Part

            context :job do
              resource AshA2ui.Test.Part
              option_label :name
              picker false
            end

            component #{kind} do
              #{body}
            end
          end
        end
        """)
      end)
    end

    test "a graph that is not sound" do
      sound = "source AshA2ui.Test.JobGraph\ncontext :job"

      for {body, words} <- [
            {"context :job", "must declare a `source`"},
            {"source AshA2ui.Test.JobGraph", "must declare the `context`"},
            {"source AshA2ui.Test.JobGraph\ncontext :other", "context :other is not a declared"},
            {"source String\ncontext :job", "does not export graph/2"},
            {sound <> "\nfields [:name]", "`fields` is not an option of a :graph"}
          ] do
        assert compile_component(body) =~ words, body
      end

      assert compile_component(sound, ":graph, :\"My graph\"") =~ "lowercase identifier"
      assert compile_component(sound) == ""
    end
  end
end
