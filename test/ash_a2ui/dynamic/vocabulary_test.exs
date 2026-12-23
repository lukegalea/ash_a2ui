defmodule AshA2ui.Dynamic.VocabularyTest do
  @moduledoc """
  What a spec composes: each kind of component, over the sources the host offers, in a
  layout and beside a document; as the reader it is built for, and as source.
  """

  # Not async: setup_all writes the shared (public ETS) parts table.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper

  alias AshA2ui.{Dynamic, Info, World}
  alias AshA2ui.Dynamic.{Error, Importer, Parser, Promoter}
  alias AshA2ui.Test.{Appointment, JobGraph, JobGraphLayoutUI, Part, PartDiff, PartsTree}
  alias AshA2ui.Test.{RunLog, Surface, TableDisplays, Tape, UntoldGraph, ValueReceiptSource}
  alias AshA2ui.Test.{ValueReceiptCase, VisitDocumentUI, Worlds}
  alias Spark.Dsl.Extension

  @sources %{
    "parts" => PartsTree,
    "lineage" => JobGraph,
    "old_lineage" => UntoldGraph,
    "changes" => PartDiff,
    "output" => RunLog,
    "history" => Tape,
    "why" => ValueReceiptSource
  }

  @host [
    allowlist: Dynamic.allowlist([Part, ValueReceiptCase, AshA2ui.Receipt.Address]),
    sources: @sources
  ]

  # One of each kind that reads a module's source.
  defp spec(more \\ %{}) do
    Map.merge(
      %{
        "resource" => "Part",
        "contexts" => [
          %{"name" => "part", "resource" => "Part", "picker" => false},
          %{"name" => "receipt", "resource" => "Address", "picker" => false}
        ],
        "components" => [
          %{"kind" => "tree", "name" => "tree", "source" => "parts", "context" => "part"},
          %{"kind" => "graph", "name" => "graph", "source" => "lineage", "context" => "part"},
          %{"kind" => "diff", "name" => "diff", "source" => "changes", "context" => "part"},
          %{"kind" => "log_tail", "name" => "log", "source" => "output", "limit" => 5},
          %{
            "kind" => "tape",
            "name" => "tape",
            "source" => "history",
            "window" => %{"unit" => "days", "count" => 7},
            "live_end" => true
          },
          %{"kind" => "receipt", "name" => "receipt", "source" => "why", "context" => "receipt"}
        ]
      },
      more
    )
  end

  @engine %{"part" => %{"value" => "dyn_engine", "label" => "Engine"}}

  setup_all do
    Ash.create!(Part, %{id: "dyn_engine", name: "Engine"})
    :ok
  end

  defp resolve!(spec, opts \\ []) do
    {:ok, surface} = Dynamic.resolve(spec, Keyword.merge([surface_id: "s"] ++ @host, opts))
    surface
  end

  defp build(surface, opts \\ []) do
    [message] = Dynamic.build_surface(surface, Keyword.merge([catalog: :admin_v1], opts))
    assert_valid_agent_message(message, catalogs: admin_catalogs())
    message
  end

  describe "the components that read a source" do
    test "are drawn, each over the source the host gave its name to" do
      surface = resolve!(spec())

      assert Enum.map(Info.components(surface.dsl_state), &{&1.as, &1.source}) == [
               tree: PartsTree,
               graph: JobGraph,
               diff: PartDiff,
               log: RunLog,
               tape: Tape,
               receipt: ValueReceiptSource
             ]

      drawn = surface |> build() |> Surface.components() |> MapSet.new(& &1["component"])

      for component <- ~w(treeView graphView diffView logTail),
          do: assert(component in drawn, "#{component} in #{inspect(drawn)}")
    end

    test "read as the reader the surface is built for, in their tenant, with policies on" do
      test = self()

      told = fn kind, answer ->
        fn _context, opts ->
          send(test, {kind, opts[:actor][:id], opts[:tenant], opts[:authorize?] != false})
          answer
        end
      end

      actor = %{
        id: "ana",
        roots: fn opts -> told.(:tree, []).(nil, opts) end,
        graph: told.(:graph, {:ok, %{nodes: [], edges: []}}),
        load: told.(:diff, {:ok, PartDiff.diff([])}),
        tail: told.(:log, {:ok, %{lines: [], cursor: nil}}),
        marks: told.(:tape, [])
      }

      surface = resolve!(spec())
      build(surface, actor: actor, tenant: "t1", context_state: @engine)

      for kind <- [:tree, :graph, :diff, :log, :tape],
          do: assert_received({^kind, "ana", "t1", true})
    end

    test "that know no worlds do not show the live records in another one" do
      Application.put_env(:ash_a2ui, :world_provider, Worlds)
      on_exit(fn -> Application.delete_env(:ash_a2ui, :world_provider) end)

      test = self()
      actor = %{graph: fn _context, opts -> send(test, opts[:world]) && {:error, :none} end}

      graph = fn source ->
        %{"kind" => "graph", "name" => source, "source" => source, "context" => "part"}
      end

      surface =
        resolve!(spec(%{"components" => Enum.map(["lineage", "old_lineage"], graph)}))

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          message =
            build(surface,
              actor: actor,
              world: World.open("sim:a"),
              authorize?: false,
              context_state: @engine
            )

          # The surface says which world it is of, whatever the spec holds.
          assert inspect(Surface.components(message)) =~ "world_notice"
          refute inspect(Surface.data_model(message)["graph"]["old_lineage"]) =~ "Billing"
        end)

      assert log =~ "UntoldGraph"
    end
  end

  describe "a layout" do
    @layout %{
      "name" => "work",
      "columns" => [
        %{"name" => "graph", "components" => ["lineage"]},
        %{"name" => "card", "components" => ["job_card"], "expanded" => true}
      ]
    }

    test "is the one a declared surface has" do
      {:ok, spec, rejections} = Importer.import(JobGraphLayoutUI, sources: @sources)
      assert Enum.map(rejections, & &1.feature) == ["surface_id"]

      assert [%{"components" => ["lineage"]}, %{"components" => ["job_card"]}] =
               spec["layout"]["columns"]

      [declared] = Info.build_surface(JobGraphLayoutUI, catalog: :admin_v1)
      dynamic = resolve!(spec, surface_id: "job_graph_layout", imported?: true)
      assert build(dynamic) == declared
    end

    test "has rows, and places only what the spec declares" do
      rows =
        spec(%{
          "layout" => %{
            "name" => "work",
            "columns" => [
              %{"name" => "a", "components" => ["tree"], "expanded" => true},
              %{"name" => "b", "components" => ["graph", "diff"]},
              %{"name" => "c", "row" => 2, "components" => ["log"], "weight" => 2},
              %{"name" => "d", "row" => 2, "components" => ["tape"], "collapse" => true}
            ]
          }
        })

      assert [%{columns: columns}] =
               rows |> resolve!() |> Map.fetch!(:dsl_state) |> layouts()

      assert Enum.map(columns, &{&1.name, &1.row}) == [a: 1, b: 1, c: 2, d: 2]
      rows |> resolve!() |> build()

      elsewhere = put_in(rows, ["layout", "columns", Access.at(0), "components"], ["nothing"])
      assert {:error, [%Error{} = error]} = Dynamic.resolve(elsewhere, @host)
      assert error.message =~ "is not a declared"
    end

    defp layouts(dsl_state) do
      dsl_state
      |> Extension.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, AshA2ui.Layout))
    end
  end

  test "a document pane is drawn beside the record" do
    {:ok, spec, rejections} = Importer.import(VisitDocumentUI)

    # The address that opens the pane is the host's to choose.
    assert Enum.map(rejections, & &1.feature) == ["surface_id", "url_param"]

    surface = resolve!(spec, allowlist: Dynamic.allowlist([Appointment]))
    assert %{"name" => "referral", "source" => "referral_document"} = spec["document_pane"]
    assert inspect(Surface.components(build(surface))) =~ "Show referral"

    outside = put_in(spec, ["document_pane", "source"], "no_such_field_of_a_visit")

    assert {:error, [%Error{path: "document_pane.source"}]} =
             Dynamic.resolve(outside, allowlist: Dynamic.allowlist([Appointment]))
  end

  test "a table is drawn as a timeline and as a matrix" do
    for {ui, resource} <- [
          {TableDisplays.TimelineUI, TableDisplays.Visit},
          {TableDisplays.MatrixUI, TableDisplays.Result}
        ] do
      {:ok, spec, _rejections} = Importer.import(ui)

      surface =
        resolve!(spec, allowlist: Dynamic.allowlist([resource]), imported?: true)

      declared = AshA2ui.ResolvedView.resolve(ui)

      table = fn view -> view.tables |> hd() |> Map.fetch!(:component) |> plain() end
      assert table.(AshA2ui.ResolvedView.resolve(surface.dsl_state)) == table.(declared)
    end
  end

  describe "the schema a model is given" do
    test "has the keys the parser takes, at every depth" do
      sources =
        Map.merge(@sources, %{
          "rows" => {AshA2ui.Test.BucketWord, :count_report, fields: [:word, :length]}
        })

      schema = Dynamic.spec_schema(@host[:allowlist], sources: sources)
      top = schema["properties"]
      item = fn schema, key -> schema["properties"][key]["items"] end
      component = top["components"]["items"]

      schemas = %{
        spec: schema,
        component: component,
        primary_action: component["properties"]["primary_action"],
        row_layout: component["properties"]["row_layout"],
        column: item.(component, "columns"),
        group: item.(component, "groups"),
        nested_form: item.(component, "nested_forms"),
        sections: component["properties"]["sections"],
        query: top["queries"]["items"],
        preset: item.(top["queries"]["items"], "presets"),
        field: top["fields"]["items"],
        action: top["actions"]["items"],
        context: top["contexts"]["items"],
        layout: top["layout"],
        layout_column: item.(top["layout"], "columns"),
        document_pane: top["document_pane"],
        page_header: top["page_header"],
        tag: item.(top["page_header"], "tags"),
        meta: item.(top["page_header"], "meta"),
        header_action: item.(top["page_header"], "actions")
      }

      for {entity, keys} <- Parser.vocabulary() do
        assert {entity, Enum.sort(Map.keys(schemas[entity]["properties"]))} ==
                 {entity, Enum.sort(keys)}

        assert schemas[entity]["additionalProperties"] == false
      end
    end
  end

  describe "the source a spec is promoted to" do
    test "has every key the parser takes" do
      written = Promoter.vocabulary()

      # What is written as an argument or a block of its own.
      elsewhere = %{
        component: ~w(kind name resource source params row_layout columns groups nested_forms
                      sections primary_action),
        sections: ~w(source),
        query: ~w(presets),
        context: ~w(resource),
        layout: ~w(columns),
        layout_column: ~w(context),
        spec: ~w(resource title components queries fields actions contexts layout document_pane
                  page_header),
        page_header: ~w(tags meta actions),
        tag: ~w(field),
        meta: ~w(field)
      }

      for {entity, keys} <- Parser.vocabulary() do
        left = keys -- (["name" | elsewhere[entity] || []] ++ (written[entity] || []))
        assert {entity, left} == {entity, []}
      end
    end

    @hostile [
      ~S|"#{System.halt(1)}"|,
      ~S|#{send(self(), :ran)}|,
      "end\n  System.halt(1)\nend",
      ~S|""" <> raise("x") <> """|,
      ~S|~s{#{raise "x"}}|,
      ~S|\" \\ \x00 \u{202e}|,
      "tab\tand\r\nlines\u2028and\u0000nothing",
      "' ; :ok |> ~S(",
      String.duplicate("long ", 900)
    ]

    test "holds the text of the spec as text, whatever it says" do
      for text <- @hostile do
        spec = hostile(text)
        name = Module.concat(__MODULE__, "Hostile#{System.unique_integer([:positive])}")
        surface = resolve!(spec)

        {:ok, source} = Dynamic.to_dsl_source(spec, [module: name, surface_id: text] ++ @host)
        refute code(source) =~ "System"
        [{module, _binary}] = Code.compile_string(source)
        refute_received :ran

        assert Info.a2ui_surface_id!(module) == text
        assert options(module) == options(surface.dsl_state)
      end
    end

    # The calls and the names of a source, without the text in it.
    defp code(source) do
      {_ast, words} =
        source
        |> Code.string_to_quoted!()
        |> Macro.prewalk([], fn
          {:__aliases__, _meta, names} = node, words -> {node, names ++ words}
          {name, _meta, _args} = node, words when is_atom(name) -> {node, [name | words]}
          node, words -> {node, words}
        end)

      inspect(words, limit: :infinity)
    end

    defp options(surface) do
      for entity <- Extension.get_entities(surface, [:a2ui]), do: plain(entity)
    end

    defp plain(%_struct{} = entity) do
      entity
      |> Map.from_struct()
      |> Map.drop([:__spark_metadata__, :__identifier__])
      |> Map.new(fn {key, value} -> {key, plain(value)} end)
    end

    defp plain(values) when is_list(values), do: Enum.map(values, &plain/1)
    defp plain(value), do: value

    defp hostile(text) do
      %{
        "resource" => "ValueReceiptCase",
        "title" => text,
        "contexts" => [
          %{"name" => "part", "resource" => "Part", "label" => text},
          %{"name" => "case", "resource" => "ValueReceiptCase"}
        ],
        "queries" => [
          %{"name" => "q", "presets" => [%{"name" => "p", "filter" => %{"name" => text}}]}
        ],
        "components" => [
          %{
            "kind" => "table",
            "name" => "end",
            "label" => text,
            "section" => text,
            "heading" => text,
            "description" => text,
            "fields" => ["name", "score", "status"],
            "query" => "q",
            "select_context" => "case",
            "footer_link" => %{"href" => ~S|/"#{System.halt(1)}"|, "label" => text},
            "row_layout" => %{
              "title" => "name",
              "badge" => "status",
              "expand" => ["score"],
              "expand_label" => text,
              "badge_text" => %{"a" => text}
            },
            "primary_action" => %{"label" => text}
          },
          %{
            "kind" => "tree",
            "name" => "do",
            "source" => "parts",
            "context" => "part",
            "label" => text
          }
        ],
        "fields" => [%{"name" => "name", "label" => text, "note" => text, "empty_text" => text}],
        "layout" => %{
          "name" => "fn",
          "columns" => [
            %{"name" => "when", "label" => text, "components" => ["end"], "expanded" => true},
            %{"name" => "after", "label" => text, "components" => ["do"]}
          ]
        }
      }
    end
  end

  test "a change to the layout, or to the pane, is in the diff that a person approves" do
    old = spec(%{"layout" => @layout})

    new =
      spec(%{
        "layout" => %{
          "name" => "work",
          "columns" => [
            %{"name" => "graph", "components" => ["lineage", "log"]},
            %{"name" => "more", "components" => ["job_card"], "expanded" => true}
          ]
        },
        "document_pane" => %{"name" => "paper", "context" => "part", "source" => "name"}
      })

    lines = old |> Dynamic.diff(new) |> Dynamic.Diff.summary() |> Enum.join("\n")

    for said <- ["layout", "graph", "card", "more", "paper"], do: assert(lines =~ said)
    assert Dynamic.diff(old, old).changes == []
  end
end
