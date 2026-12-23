defmodule AshA2ui.TreeTest do
  @moduledoc """
  The `:tree` component (admin catalog 3.56): what its source's answers become on
  the wire in both catalogs, what is said of what could not be read, what a
  cycle or an id used twice does, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case, async: false

  import AshA2ui.Test.PartsTree, only: [entry: 1, entry: 2]
  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, Info, Tree}

  alias AshA2ui.Test.{
    Messages,
    Part,
    PartsTreeLayoutUI,
    PartsTreeUI,
    SchemaHelper,
    Surface
  }

  # A source of entries: what is below each id, `nil` for the top.
  defp below(entries) do
    %{
      roots: fn _opts -> entries[nil] || [] end,
      children: fn node, _opts -> Map.get(entries, node.id, []) end
    }
  end

  defp told(pid, message, answer) do
    send(pid, message)
    answer
  end

  defp build(actor, opts, ui \\ PartsTreeUI) do
    [message] = Info.build_surface(ui, Keyword.merge([authorize?: false, actor: actor], opts))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp tree(actor, open \\ [], opts \\ []) do
    actor
    |> build(Keyword.merge([catalog: :admin_v1, tree_state: %{"parts" => open}], opts))
    |> Surface.data_model()
    |> get_in(["tree", "parts"])
  end

  defp at(%{"nodes" => nodes}, [id]), do: Enum.find(nodes, &(List.last(&1["path"]) == id))
  defp at(node, [id | rest]), do: node |> at([id]) |> at(rest)
  defp words(%{"notes" => notes}), do: Enum.map(notes, & &1["text"])
  defp words(%{"notices" => notices}), do: Enum.map(notices, & &1["text"])
  defp labels(%{"nodes" => nodes}), do: Enum.map(nodes, & &1["label"])

  defp failing(reason) do
    [
      fn -> {:error, reason} end,
      fn -> raise reason end,
      fn -> exit(reason) end,
      fn -> throw(reason) end,
      fn -> nil end,
      fn -> {:ok, [entry("x")]} end,
      fn -> %{id: "x", label: "X"} end,
      fn -> [entry("x") | entry("y")] end
    ]
  end

  describe "what could not be read" do
    test "below an entry is said at that entry, which is no leaf and can be tried again" do
      for answer <- failing("secret reason") do
        actor = %{
          roots: fn _opts -> [entry("engine"), entry("hull")] end,
          children: fn _node, _opts -> answer.() end
        }

        log =
          capture_log(fn ->
            state = tree(actor, [["engine"]])
            assert %{"status" => "ok", "notices" => [], "open" => [["engine"]]} = state
            engine = at(state, ["engine"])
            assert %{"state" => "failed", "nodes" => []} = engine
            assert words(engine) == ["What is below this could not be read."]

            assert engine["toggle"] == [
                     %{"to" => "open", "text" => "Try again", "path" => ["engine"]}
                   ]

            assert at(state, ["hull"])["state"] == "closed"
            refute inspect(state) =~ "secret"
          end)

        assert log =~ "tree :parts: AshA2ui.Test.PartsTree.children"
      end
    end

    test "at the top is a tree that could not be read, not one with nothing in it" do
      for answer <- failing("secret reason") do
        capture_log(fn ->
          state = tree(%{roots: fn _opts -> answer.() end})
          assert %{"status" => "failed", "nodes" => [], "open" => []} = state
          assert words(state) == ["This tree could not be read."]
          refute inspect(state) =~ "secret"
        end)
      end

      state = tree(below(%{}))
      assert %{"status" => "empty", "nodes" => []} = state
      assert words(state) == ["There is nothing here."]
    end

    test "keeps what was open for the next read" do
      capture_log(fn ->
        failed = tree(%{roots: fn _opts -> nil end}, [["a"], ["a", "b"]])
        assert Enum.sort(failed["open"]) == [["a"], ["a", "b"]]
      end)
    end

    test "nor is one that an encoder was given nothing for empty" do
      assert %{"status" => "failed"} = Tree.unread(AshA2ui.ResolvedView.resolve(PartsTreeUI).l10n)
    end

    test "something that is no entry is drawn as one that could not be read" do
      bad = [nil, "x", %{label: "No id"}, %{id: 7, label: "Seven"}, %{id: ""}, %{id: <<255>>}]
      state = tree(below(%{nil => bad ++ [entry("ok")]}))
      assert length(state["nodes"]) == 7

      for node <- Enum.take(state["nodes"], 6) do
        assert %{"state" => "shut", "toggle" => [], "select" => []} = node
        assert node["label"] == "An entry that could not be read"
      end

      assert state["nodes"] |> Enum.uniq_by(& &1["key"]) |> length() == 7
    end
  end

  describe "opening" do
    test "only asks for what is open, and an entry nobody opened is not a leaf" do
      test = self()

      actor = %{
        roots: fn _opts -> [entry("engine"), entry("hull")] end,
        children: fn node, _opts ->
          send(test, {:children, node.id})
          if node.id == "engine", do: [entry("pump")], else: []
        end
      }

      state = tree(actor)
      refute_received {:children, _id}
      assert Enum.map(state["nodes"], & &1["state"]) == ["closed", "closed"]

      state = tree(actor, [["engine"]])
      assert_received {:children, "engine"}
      refute_received {:children, _id}
      assert %{"state" => "open", "notes" => []} = at(state, ["engine"])
      assert at(state, ["engine", "pump"])["state"] == "closed"

      # An empty answer makes a leaf, in words too.
      state = tree(actor, [["engine"], ["engine", "pump"]])
      assert %{"state" => "leaf", "toggle" => []} = pump = at(state, ["engine", "pump"])
      assert words(pump) == ["There is nothing below this."]
      assert state["open"] == [["engine"]]
    end

    test "an event opens and closes, and everything above what is open is open" do
      actor = below(%{nil => [entry("a")], "a" => [entry("b")], "b" => [entry("c")]})

      turn = fn context ->
        message = Messages.call("tree", "parts_tree", Map.put(context, "tree", "parts"))
        opts = [actor: actor, authorize?: false, catalog: :admin_v1]
        {outcome, messages} = ActionHandler.handle(PartsTreeUI, message, opts)

        {outcome,
         Enum.filter(messages, &match?(%{"updateDataModel" => %{"path" => "/tree/" <> _}}, &1))}
      end

      assert {:ok, [%{"updateDataModel" => update}]} =
               turn.(%{"open" => [], "path" => ["a", "b"], "to" => "open"})

      assert %{"path" => "/tree/parts", "value" => state} = update
      assert state["open"] == [["a"], ["a", "b"]]
      assert at(state, ["a", "b", "c"])

      assert {:ok, [%{"updateDataModel" => %{"value" => state}}]} =
               turn.(%{"open" => state["open"], "path" => ["a"], "to" => "closed"})

      assert state["open"] == []

      # Gone since the reader saw it.
      assert {:ok, [%{"updateDataModel" => %{"value" => state}}]} =
               turn.(%{"open" => [], "path" => ["a", "gone"], "to" => "open"})

      assert words(state) == ["That entry is no longer here."]

      for junk <- [%{}, %{"open" => 7, "path" => %{}}, %{"open" => [[1]], "path" => [nil]}] do
        assert {:ok, [%{"updateDataModel" => %{"value" => %{"open" => []}}}]} = turn.(junk)
      end
    end

    test "a tree of another name is refused" do
      message = Messages.call("tree", "parts_tree", %{"tree" => "other"})
      assert {:error, messages} = ActionHandler.handle(PartsTreeUI, message, authorize?: false)
      assert inspect(messages) =~ "Unknown tree component"
    end

    test "an entry the source does not answer with cannot be opened" do
      test = self()

      actor = %{
        roots: fn _opts -> [entry("mine")] end,
        children: fn node, _opts -> told(test, {:children, node.id}, []) end
      }

      assert labels(tree(actor, [["theirs"], ["mine", "theirs"]])) == ["Mine"]
      assert_received {:children, "mine"}
      refute_received {:children, "theirs"}
    end

    test "the source is told of the reader, the tenant, the instant and the language" do
      test = self()
      at = ~U[2026-10-01 00:00:00Z]

      roots = fn opts -> told(test, {:roots, opts}, [entry("a")]) end
      children = fn _node, opts -> told(test, {:children, opts}, []) end
      actor = %{roots: roots, children: children}

      tree(actor, [["a"]], tenant: "acme", as_of: at, locale: "fr")

      for callback <- [:roots, :children] do
        assert_received {^callback, opts}

        assert Enum.sort(opts) ==
                 Enum.sort(actor: actor, tenant: "acme", as_of: at, locale: "fr")
      end
    end
  end

  describe "a tree that is not one" do
    test "an entry below itself ends there and says so" do
      cycle = below(%{nil => [entry("a")], "a" => [entry("b")], "b" => [entry("a"), entry("c")]})
      open = [["a"], ["a", "b"], ["a", "b", "a"], ["a", "b", "a", "b"]]
      state = tree(cycle, open)

      again = at(state, ["a", "b", "a"])
      assert %{"state" => "shut", "toggle" => [], "nodes" => []} = again
      assert words(again) == ["This entry is also above, so it is not opened again here."]
      assert at(state, ["a", "b", "c"])["state"] == "closed"
      assert state["open"] == [["a"], ["a", "b"]]
    end

    test "an id used twice by neighbours: the second is drawn, and neither opened nor chosen" do
      state =
        tree(below(%{nil => [entry("a"), entry("a", %{label: "Other"})], "a" => [entry("b")]}), [
          ["a"]
        ])

      assert [first, second] = state["nodes"]
      assert first["state"] == "open"
      assert %{"label" => "Other", "state" => "shut", "toggle" => [], "select" => []} = second

      assert words(second) == [
               "Another entry here has the same id, so this one cannot be opened or chosen."
             ]

      assert first["key"] != second["key"]
    end

    test "the same entry in two places is two, each opened for itself" do
      shared = below(%{nil => [entry("a"), entry("b")], "a" => [entry("x")], "b" => [entry("x")]})
      state = tree(shared, [["a"], ["b"], ["a", "x"]])
      assert at(state, ["a", "x"])["state"] == "leaf"
      assert at(state, ["b", "x"])["state"] == "closed"
      assert at(state, ["a", "x"])["key"] != at(state, ["b", "x"])["key"]
    end

    test "what has no end is bounded, and says so" do
      # Wide.
      many = for n <- 1..501, do: entry("n#{n}")
      state = tree(below(%{nil => many}))
      assert length(state["nodes"]) == 500
      assert words(state) == ["Only the first 500 of 501 entries are shown."]

      state = tree(below(%{nil => [entry("a")], "a" => many}), [["a"]])
      assert words(at(state, ["a"])) == ["Only the first 500 of 501 entries are shown."]

      # Deep.
      deep = %{
        roots: fn _opts -> [entry("1")] end,
        children: fn node, _opts -> [entry(to_string(String.to_integer(node.id) + 1))] end
      }

      path = Enum.map(1..32, &to_string/1)
      last = at(tree(deep, [path]), path)
      assert %{"state" => "shut"} = last
      assert words(last) == ["Entries below this one are not shown: there are too many levels."]

      # Many open ones.
      wide = %{roots: fn _opts -> many end, children: fn _node, _opts -> [entry("x")] end}
      state = tree(wide, for(n <- 1..101, do: ["n#{n}"]))
      assert length(state["open"]) == 100
      assert "Too many entries are open: only 100 of them are shown open." in words(state)
    end
  end

  describe "an entry" do
    test "says everything in words" do
      state =
        tree(
          below(%{
            nil => [
              entry("a", %{
                assurance: 3,
                badge: %{text: "Late", tone: :warning},
                meta: %{"Owner" => "Ana", "Size" => 4, "Where" => nil},
                stale?: true,
                href: "/parts/a"
              }),
              %{id: "b", label: "Bare"},
              %{
                id: "c",
                label: " ",
                assurance: 9,
                badge: %{text: "x", tone: :loud},
                href: "javascript:alert(1)"
              },
              %{
                id: "d",
                label: %Ash.ForbiddenField{field: :name, type: :attribute},
                selectable: "yes"
              }
            ]
          })
        )

      assert [a, b, c, d] = state["nodes"]

      assert %{
               "label" => "A",
               "assurance" => "Assurance: 3 of 5",
               "badge" => %{"text" => "Late", "tone" => "warning"},
               "stale" => "Out of date",
               "select" => [%{"id" => "a"}],
               "link" => [%{"href" => "/parts/a", "text" => "Open page"}],
               "meta" => [
                 %{"label" => "Owner", "text" => "Ana"},
                 %{"label" => "Size", "text" => "4"},
                 %{"label" => "Where", "text" => "Not known"}
               ]
             } = a

      assert %{"assurance" => "", "stale" => "", "select" => [], "link" => [], "meta" => []} = b
      assert %{"label" => "An entry without a name", "assurance" => "Assurance: not known"} = c
      assert %{"badge" => %{"tone" => "neutral"}, "link" => []} = c
      assert %{"label" => "Hidden", "select" => []} = d
    end
  end

  describe "the admin catalog" do
    test "draws a treeView bound to the whole state, and selecting sets the context" do
      component = Surface.components_by_id(build(nil, catalog: :admin_v1))["tree_parts"]

      assert %{
               "component" => "treeView",
               "label" => "Parts",
               "tree" => %{"@path" => "/tree/parts"},
               "selected" => %{"@path" => "/context/part/value"},
               "openAction" => %{"action" => "tree", "context" => %{"tree" => "parts"}},
               "selectAction" => %{
                 "action" => "context_select",
                 "context" => %{"context" => "part"}
               }
             } = component
    end

    test "in a layout's column" do
      components =
        Surface.components_by_id(build(nil, [catalog: :admin_v1], PartsTreeLayoutUI))

      split = Enum.find(Map.values(components), &(&1["component"] == "splitView"))
      assert inspect(split) =~ "tree_parts"
    end
  end

  describe "the basic catalog" do
    test "writes the levels out, and opens no deeper than they go" do
      deep = %{
        roots: fn _opts -> [entry("1")] end,
        children: fn node, _opts -> [entry(to_string(String.to_integer(node.id) + 1))] end
      }

      path = Enum.map(1..6, &to_string/1)
      message = build(deep, catalog: :basic, tree_state: %{"parts" => [path]})
      components = Surface.components_by_id(message)
      refute Enum.any?(Map.values(components), &(&1["component"] == "treeView"))

      assert components["tree_parts_6_row"]
      refute components["tree_parts_6_below"]
      refute components["tree_parts_7"]

      last = at(Surface.data_model(message)["tree"]["parts"], path)
      assert %{"state" => "shut", "nodes" => []} = last
      assert words(last) == ["Entries below this one are not shown: there are too many levels."]

      button = Surface.event(components["tree_parts_1_toggle_button"]["action"])

      assert %{
               "name" => "tree",
               "context" => %{
                 "tree" => "parts",
                 "open" => %{"@path" => "/tree/parts/open"},
                 "path" => %{"@path" => "path"},
                 "to" => %{"@path" => "to"}
               }
             } = button
    end

    test "no text of the host is read as Markdown" do
      nasty = "# <img src=x> [a](b) `c` *d*"

      node =
        below(%{
          nil => [
            entry("a", %{
              label: nasty,
              badge: %{text: nasty},
              meta: %{nasty => nasty},
              href: "/a?x=(1)"
            })
          ]
        })
        |> build(catalog: :basic)
        |> Surface.data_model()
        |> get_in(["tree", "parts", "nodes", Access.at(0)])

      escaped = "\\# \\<img src=x\\> \\[a\\](b) \\`c\\` \\*d\\*"
      assert node["label"] == escaped
      assert node["words"] == [%{"text" => escaped}]
      assert node["meta"] == [%{"label" => escaped, "text" => escaped}]
      assert [%{"markdown" => "[Open page](</a?x=(1)>)"}] = node["link"]

      # What is markup only where a line starts.
      for {label, drawn} <- [
            {"- a", "\\- a"},
            {"+ a", "\\+ a"},
            {"12. a", "12\\. a"},
            {"a\n- b", "a - b"},
            {"1.5 m - 2", "1\\.5 m - 2"}
          ] do
        message = build(below(%{nil => [entry("a", %{label: label})]}), catalog: :basic)

        assert [%{"label" => ^drawn}] = Surface.data_model(message)["tree"]["parts"]["nodes"]
      end
    end
  end

  describe "in another world" do
    setup do
      Application.put_env(:ash_a2ui, :world_provider, AshA2ui.Test.Worlds)
      on_exit(fn -> Application.delete_env(:ash_a2ui, :world_provider) end)
    end

    test "the source is told of it, and one that is not a world's source is not asked" do
      test = self()
      world = AshA2ui.World.open("sim:a")
      actor = %{roots: fn opts -> told(test, {:roots, opts[:world]}, [entry("a")]) end}

      log =
        capture_log(fn ->
          trees =
            actor
            |> build([catalog: :admin_v1, world: world], PartsTreeLayoutUI)
            |> Surface.data_model()
            |> Map.fetch!("tree")

          assert %{"status" => "ok"} = trees["parts"]
          assert %{"status" => "failed", "nodes" => []} = trees["untold"]
        end)

      assert_received {:roots, {:sim, "a"}}
      assert log =~ "UntoldTree"
    end
  end

  test "choosing an entry the reader may not see chooses nothing" do
    Part |> Ash.Changeset.for_create(:create, %{id: "engine", name: "Engine"}) |> Ash.create!()

    select = fn id ->
      context = %{"context" => "part", "value" => id}
      message = Messages.call("context_select", "parts_tree", context)
      {_outcome, messages} = ActionHandler.handle(PartsTreeUI, message, authorize?: false)
      inspect(messages)
    end

    assert select.("engine") =~ "Engine"
    refute select.("theirs") =~ "\"value\" => \"theirs\""
  end

  describe "what does not compile" do
    defmodule RootsOnly do
      @moduledoc false
      def roots(_opts), do: []
    end

    defp compile_component(body, kind \\ ":tree, :parts") do
      name = "AshA2ui.TreeTest.Compiled#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{name} do
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Part

            context :part do
              resource AshA2ui.Test.Part
              option_label :name
              picker false
            end

            component :table, :others do
              fields [:name]
            end

            component #{kind} do
              #{body}
            end
          end
        end
        """)
      end)
    end

    test "a tree that is not sound" do
      sound = "source AshA2ui.Test.PartsTree\ncontext :part"

      for {body, words} <- [
            {"context :part", "must declare a `source`"},
            {"source AshA2ui.Test.PartsTree", "must declare the `context`"},
            {"source AshA2ui.Test.PartsTree\ncontext :other", "context :other is not a declared"},
            {"source String\ncontext :part", "does not export roots/1"},
            {"source AshA2ui.TreeTest.RootsOnly\ncontext :part", "does not export children/2"},
            {sound <> "\nfields [:name]", "`fields` is not an option of a :tree"},
            {sound <> "\nlimit 5", "`limit` is"}
          ] do
        assert compile_component(body) =~ words, body
      end

      assert compile_component(sound, ":tree, :\"My tree\"") =~ "lowercase identifier"
      assert compile_component(sound) == ""
    end
  end
end
