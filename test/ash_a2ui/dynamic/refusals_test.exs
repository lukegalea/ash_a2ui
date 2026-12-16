defmodule AshA2ui.Dynamic.RefusalsTest.TestDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered? true
  end
end

defmodule AshA2ui.Dynamic.RefusalsTest.Shipment do
  @moduledoc false
  use Ash.Resource,
    domain: AshA2ui.Dynamic.RefusalsTest.TestDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
  end

  actions do
    defaults [:read]

    action :totals, {:array, :map} do
      argument :from, :integer, public?: true
      argument :margin, :integer, public?: false, default: 1

      run fn input, context ->
        send(self(), {:totals, input.arguments, context})
        {:ok, [%{day: 1, count: 2, secret: 3}]}
      end
    end
  end

  policies do
    policy action(:totals) do
      authorize_if actor_attribute_equals(:role, :planner)
    end
  end
end

defmodule AshA2ui.Dynamic.RefusalsTest do
  @moduledoc """
  What a spec cannot do. A spec is written by a model over a person's real data, so it is
  untrusted input: it names things, and the server resolves the names in what the host
  allowed.
  """

  use ExUnit.Case, async: false

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.{Error, Parser}
  alias AshA2ui.Dynamic.RefusalsTest.Shipment
  alias AshA2ui.Test.{Messages, Part, PartDiff, PartsTree, RunLog}

  @sources %{
    "parts" => PartsTree,
    "changes" => PartDiff,
    "output" => RunLog,
    "totals" => {Shipment, :totals, fields: [:day, :count]},
    "planned" => {Shipment, :totals, fields: [:day, :count], simulated: true, synthetic: true}
  }
  @host [allowlist: Dynamic.allowlist([Part, Shipment]), sources: @sources]

  defp resolve(spec, opts \\ []), do: Dynamic.resolve(spec, Keyword.merge(@host, opts))

  defp refused(spec, opts \\ []) do
    assert {:error, errors} = resolve(spec, opts)
    errors
  end

  defp shipments(component, more \\ %{}),
    do: Map.merge(%{"resource" => "Shipment", "components" => [component]}, more)

  defp chart(more \\ %{}) do
    Map.merge(
      %{
        "kind" => "chart",
        "source" => "totals",
        "type" => "line",
        "x" => "day",
        "y" => ["count"]
      },
      more
    )
  end

  defp parts(component) do
    %{
      "resource" => "Part",
      "contexts" => [%{"name" => "part", "resource" => "Part"}],
      "components" => [component]
    }
  end

  # A spec with every kind of entity, at every depth, that resolves.
  defp whole do
    %{
      "resource" => "Part",
      "title" => "Parts",
      "contexts" => [%{"name" => "part", "resource" => "Part"}],
      "queries" => [
        %{
          "name" => "q",
          "sortable" => ["name"],
          "default_sort" => [%{"field" => "name", "direction" => "asc"}],
          "presets" => [%{"name" => "named", "filter" => %{"name" => "a"}}]
        }
      ],
      "components" => [
        %{
          "kind" => "table",
          "fields" => ["id", "name"],
          "query" => "q",
          "select_context" => "part",
          "footer_link" => %{"href" => "#all", "label" => "All"},
          "row_layout" => %{"title" => "name"},
          "primary_action" => %{"label" => "Open"}
        },
        %{"kind" => "table", "name" => "grid", "columns" => [%{"name" => "name"}]},
        %{
          "kind" => "form",
          "fields" => ["id", "name"],
          "groups" => [%{"name" => "main", "fields" => ["id", "name"]}]
        },
        %{"kind" => "detail", "name" => "card", "context" => "part", "fields" => ["name"]},
        %{"kind" => "tree", "name" => "tree", "source" => "parts", "context" => "part"}
      ],
      "fields" => [%{"name" => "name", "label" => "Part"}],
      "layout" => %{
        "name" => "work",
        "columns" => [
          %{"name" => "list", "components" => ["table"], "expanded" => true},
          %{"name" => "record", "components" => ["card"]}
        ]
      }
    }
  end

  describe "a key that is not in the vocabulary" do
    test "is refused wherever it stands, by its path" do
      assert {:ok, _surface} = resolve(whole())

      places = [
        [],
        ["contexts", 0],
        ["queries", 0],
        ["queries", 0, "default_sort", 0],
        ["queries", 0, "presets", 0],
        ["components", 0],
        ["components", 0, "footer_link"],
        ["components", 0, "row_layout"],
        ["components", 0, "primary_action"],
        ["components", 1, "columns", 0],
        ["components", 2, "groups", 0],
        ["components", 4],
        ["fields", 0],
        ["layout"],
        ["layout", "columns", 1]
      ]

      for place <- places, key <- ["colour", "Label", "fields "] do
        access = Enum.map(place, &if(is_integer(&1), do: Access.at(&1), else: &1))

        spec =
          if place == [],
            do: Map.put(whole(), key, 1),
            else: update_in(whole(), access, &Map.put(&1, key, 1))

        path = Enum.reduce(place ++ [key], "", &path/2)
        assert [%Error{path: ^path, message: message}] = refused(spec), path
        assert message =~ "unknown", path
      end
    end

    defp path(index, path) when is_integer(index), do: "#{path}[#{index}]"
    defp path(key, ""), do: key
    defp path(key, path), do: "#{path}.#{key}"

    test "is refused in a document pane, a window, a receipt, a delegate and nested forms" do
      pane = %{"name" => "p", "context" => "part", "source" => "name", "url_param" => "x"}

      assert [%Error{path: "document_pane.url_param"}] =
               refused(Map.merge(Map.delete(whole(), "layout"), %{"document_pane" => pane}))

      tape = %{"kind" => "tape", "window" => %{"unit" => "hours", "count" => 1, "to" => "now"}}
      tape = Map.put(tape, "source", "tape")
      sources = Map.put(@sources, "tape", AshA2ui.Test.Tape)

      assert [%Error{path: "components[0].window.to"}] = refused(parts(tape), sources: sources)

      receipt = %{"name" => "name", "receipt" => %{"calc" => "name", "label" => "Why"}}

      assert [%Error{path: "fields[0].receipt.label"}] =
               refused(Map.put(whole(), "fields", [receipt]))

      via = %{"name" => "go", "via" => %{"mfa" => "A.b/1", "timeout" => 1}}

      assert [%Error{path: "actions[0].via.timeout"}] =
               refused(Map.put(whole(), "actions", [via]))

      form = %{"kind" => "form", "nested_forms" => [%{"name" => "lines", "max" => 2}]}

      assert [%Error{path: "components[0].nested_forms[0].max"}] = refused(parts(form))
    end

    test "is refused together with the others, in one answer" do
      spec = parts(%{"kind" => "table", "b" => 1, "a" => 2})

      assert ["components[0].a", "components[0].b"] = spec |> refused() |> Enum.map(& &1.path)
    end

    test "is refused when another kind of component draws it" do
      # What each kind took and said nothing about.
      unheard = %{
        "form" => %{
          "label" => "L",
          "section" => "S",
          "query" => "q",
          "row_actions" => ["read"],
          "hide_empty" => ["name"]
        },
        "detail" => %{
          "read_action" => "read",
          "create_action" => "create",
          "row_actions" => ["read"],
          "require_context" => ["part"],
          "select_context" => "part",
          "context_filter" => %{"name" => "part"}
        },
        "table" => %{
          "context" => "part",
          "create_action" => "create",
          "update_action" => "create"
        },
        "tree" => %{"fields" => ["name"], "query" => "q", "limit" => 5, "type" => "line"}
      }

      for {kind, options} <- unheard, {key, value} <- options do
        spec = parts(%{"kind" => kind, key => value})

        assert [%Error{path: "components[0]." <> ^key, message: message}] = refused(spec)
        assert message =~ "a #{kind} does not draw"
      end
    end
  end

  describe "a source" do
    test "is one the host offers, for that kind, on that resource" do
      tree = %{"kind" => "tree", "context" => "part"}

      for name <- [
            "nothing",
            "changes",
            "totals",
            "AshA2ui.Test.PartsTree",
            "Elixir.AshA2ui.Test.PartsTree",
            "",
            nil,
            1,
            %{},
            ["parts"]
          ] do
        assert [%Error{path: "components[0].source", message: message}] =
                 tree |> Map.put("source", name) |> parts() |> refused()

        assert message =~ "use one of: parts"
      end

      # The action is of another resource than the one the surface is of.
      assert [%Error{path: "components[0].source", message: message}] = refused(parts(chart()))
      assert message =~ "not of the resource"
      assert {:ok, _surface} = resolve(shipments(chart()))
    end

    test "is none without the host's word" do
      for kind <- ~w(chart report tree graph diff log_tail tape receipt) do
        spec = parts(%{"kind" => kind, "source" => "parts"})

        assert [%Error{path: "components[0].source", message: message}] =
                 refused(spec, sources: %{})

        assert message =~ "the host offers none"
      end

      kinds = Dynamic.spec_schema(@host[:allowlist])["properties"]["components"]["items"]
      assert kinds["properties"]["kind"]["enum"] == ["table", "form", "detail"]
      refute Map.has_key?(kinds["properties"], "source")
    end

    test "is never made from the spec: no module, action or atom" do
      name = "nobody_has_named_this_source"
      named = ~w(x y rules events params)

      for spec <- [
            parts(%{"kind" => "tree", "context" => "part", "source" => name}),
            shipments(chart(%{"source" => name}))
            | for(
                key <- named,
                do: shipments(chart(%{key => if(key in ~w(x events), do: name, else: [name])}))
              )
          ] do
        assert [_error] = refused(spec)
        assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
      end

      via = %{"mfa" => "NobodyHas.NamedThisModule.nor_this_function/1"}
      refused(Map.put(whole(), "actions", [%{"name" => "read", "via" => via}]))

      for text <- ["Elixir.NobodyHas.NamedThisModule", "nor_this_function"],
          do: assert_raise(ArgumentError, fn -> String.to_existing_atom(text) end)
    end

    test "is not said in the words of the host" do
      for spec <- [parts(%{"kind" => "tree", "source" => "x"}), shipments(chart(%{"x" => "y"}))],
          %Error{message: message} <- refused(spec),
          do: refute(message =~ "AshA2ui")

      refute Jason.encode!(Dynamic.spec_schema(@host[:allowlist], sources: @sources)) =~
               "AshA2ui"
    end

    test "cannot have its action, its module or its labels chosen by the spec" do
      for {key, value} <- [
            {"action", "totals"},
            {"simulated", false},
            {"synthetic", false},
            {"world", "live"}
          ] do
        assert [%Error{path: "components[0]." <> ^key, message: message}] =
                 refused(shipments(chart(%{"source" => "planned", key => value})))

        assert message =~ "the host"
      end

      {:ok, surface} = resolve(shipments(chart(%{"source" => "planned"})))
      assert [%{simulated: true, synthetic: true}] = AshA2ui.Info.components(surface.dsl_state)

      # A report does not say that its rows are simulated, so it cannot have them.
      report = %{"kind" => "report", "source" => "planned", "fields" => ["day"]}
      assert [%Error{path: "components[0].source"}] = refused(shipments(report))
    end

    test "is not a calibration when the host does not say whether the rows were made up" do
      calibration = chart(%{"type" => "calibration"})

      assert [%Error{path: "components[0].type", message: message}] =
               refused(shipments(calibration))

      assert message =~ "made up"
      assert {:ok, _surface} = resolve(shipments(Map.put(calibration, "source", "planned")))
    end

    test "shows the row keys and asks for the arguments the host offers" do
      for {key, value} <- [
            {"x", "secret"},
            {"y", ["count", "secret"]},
            {"band", ["day", "secret"]},
            {"params", ["margin"]}
          ] do
        assert [%Error{path: path, message: message}] =
                 refused(shipments(chart(%{key => value})))

        assert path == "components[0].#{key}"
        assert message =~ "is not one the source offers"
      end

      report = %{"kind" => "report", "source" => "totals", "fields" => ["day", "secret"]}
      assert [%Error{path: "components[0].fields"}] = refused(shipments(report))

      # Without any named, the reader is asked for the public ones only.
      {:ok, surface} = resolve(shipments(chart()))
      assert [%{params: [:from]}] = AshA2ui.Info.components(surface.dsl_state)
    end

    test "that the host offers wrongly is the host's mistake, and raises" do
      for {source, message} <- [
            {String, "is a source of no component"},
            {{Shipment, :read, fields: [:day]}, "is not a generic action"},
            {{String, :totals, fields: [:day]}, "is not an Ash resource"},
            {{Shipment, :totals, []}, "lists the keys"},
            {{Shipment, :totals, fields: [:day], simulated: nil}, "booleans"},
            {"PartsTree", "must be a module"}
          ] do
        assert_raise ArgumentError, ~r/#{message}/, fn ->
          resolve(shipments(chart()), sources: %{"one" => source})
        end
      end

      assert_raise ArgumentError, ~r/source name/, fn ->
        resolve(shipments(chart()), sources: %{"no name" => PartsTree})
      end
    end
  end

  describe "the reader" do
    test "sees what they may see: the action runs as them, under its policies" do
      report = %{"kind" => "report", "name" => "r", "source" => "totals", "fields" => ["day"]}
      {:ok, surface} = resolve(shipments(report), surface_id: "s")

      run = fn actor, params ->
        message = Messages.call("report", "s", %{"report" => "r", "params" => params})
        Dynamic.handle_action(surface, message, actor: actor, tenant: "t1")
      end

      assert {:error, _messages} = run.(nil, %{})
      assert {:error, _messages} = run.(%{role: :reader}, %{})
      refute_received {:totals, _arguments, _context}

      # What the client sends for an argument nobody asked for does not reach the action.
      assert {:ok, _messages} = run.(%{role: :planner}, %{"from" => 5, "margin" => 99})
      assert_received {:totals, %{from: 5, margin: 1}, context}
      assert %{actor: %{role: :planner}, tenant: "t1"} = context
    end
  end

  describe "a bound" do
    test "is the library's at most" do
      log = fn more -> parts(Map.merge(%{"kind" => "log_tail", "source" => "output"}, more)) end
      query = fn more -> Map.put(whole(), "queries", [Map.put(more, "name", "q")]) end

      for {spec, path} <- [
            {log.(%{"limit" => AshA2ui.LogTail.max_limit() + 1}), "components[0].limit"},
            {log.(%{"limit" => 0}), "components[0].limit"},
            {log.(%{"limit" => "10"}), "components[0].limit"},
            {query.(%{"max_page_size" => 10_000}), "queries[0].max_page_size"},
            {query.(%{"page_size" => 101}), "queries[0].page_size"},
            {put_in(whole(), ["contexts", Access.at(0), "option_limit"], 501),
             "contexts[0].option_limit"},
            {put_in(whole(), ["layout", "columns", Access.at(0), "row"], 3),
             "layout.columns[0].row"}
          ] do
        assert [%Error{path: ^path, message: message}] = refused(spec)
        assert message =~ "must be a whole number from"
      end
    end

    test "holds for the columns of a layout" do
      columns = fn count ->
        for index <- 1..count, do: %{"name" => "c#{index}", "expanded" => index == 1}
      end

      for count <- [1, 4, 7] do
        assert [%Error{}] = refused(put_in(whole(), ["layout", "columns"], columns.(count)))
      end
    end

    test "holds for the whole spec, and is said" do
      deep = Enum.reduce(1..20, 1, fn _level, inner -> %{"a" => inner} end)
      wide = for index <- 1..6_000, do: index
      long = String.duplicate("a", 250_000)

      for {value, message} <- [
            {deep, "a spec is at most 12 levels deep"},
            {wide, "a spec has at most 5000 values"},
            {long, "a spec has at most 200000 bytes of text"},
            {<<255>>, "is not valid UTF-8 text"},
            {{:a, 1}, "is not a JSON value"},
            {[1 | 2], "is not a JSON value"},
            {%{name: "x"}, "the keys of a spec are strings"}
          ] do
        assert [%Error{message: said}] = refused(Map.put(whole(), "title", value))
        assert said =~ message
      end

      schema = Dynamic.spec_schema(@host[:allowlist])

      for bound <- ["5000 values", "200000 bytes", "12 levels"],
          do: assert(schema["description"] =~ bound)
    end

    test "is what the schema says it is" do
      schema = Dynamic.spec_schema(@host[:allowlist], sources: @sources)["properties"]
      component = schema["components"]["items"]["properties"]
      item = fn key -> component[key]["items"]["properties"] end

      said = %{
        component: component,
        row_layout: component["row_layout"]["properties"],
        group: item.("groups"),
        nested_form: item.("nested_forms"),
        sections: component["sections"]["properties"],
        query: schema["queries"]["items"]["properties"],
        preset: schema["queries"]["items"]["properties"]["presets"]["items"]["properties"],
        field: schema["fields"]["items"]["properties"],
        context: schema["contexts"]["items"]["properties"],
        layout_column: schema["layout"]["properties"]["columns"]["items"]["properties"]
      }

      for {kind, bounds} <- Parser.bounds(), {key, first..last//_} <- bounds do
        assert %{"minimum" => ^first, "maximum" => ^last} = said[kind][key], "#{kind}.#{key}"
      end
    end
  end

  describe "the text of a spec" do
    test "is no name when it holds anything else" do
      for name <- [
            "name\n",
            "na me",
            "1name",
            "name;",
            "nil",
            "true",
            "",
            String.duplicate("a", 65)
          ] do
        assert [%Error{message: message}] =
                 refused(parts(%{"kind" => "table", "fields" => [name]}))

        assert message =~ "is not a valid name"
      end
    end

    test "does not lead to another site" do
      link = fn href ->
        put_in(
          whole(),
          ["components", Access.at(0), "footer_link"],
          %{"href" => href, "label" => "All"}
        )
      end

      for href <- [
            "https://example.com",
            "//example.com",
            "/\\example.com",
            "/\t/example.com",
            "/\n/example.com",
            "javascript:alert(1)",
            " /parts",
            "parts",
            ""
          ] do
        assert [%Error{path: "components[0].footer_link.href"}] = refused(link.(href))
      end

      for href <- ["/", "/parts?x=1#top", "#all", "?page=2", "/pièces"],
          do: assert({:ok, _surface} = resolve(link.(href)))

      for words <- [
            "[Sign in](https://example.com)",
            "![](//example.com/x.png)",
            "<https://example.com>",
            "Ok\n[a]: https://example.com"
          ],
          {place, path} <- [
            {["title"], "title"},
            {["fields", Access.at(0), "label"], "fields[0].label"},
            {["components", Access.at(0), "footer_link", "label"],
             "components[0].footer_link.label"},
            {["components", Access.at(0), "heading"], "components[0].heading"},
            {["layout", "columns", Access.at(0), "label"], "layout.columns[0].label"}
          ] do
        assert [%Error{path: ^path, message: message}] = refused(put_in(whole(), place, words))
        assert message =~ "plain words"
      end

      assert {:ok, _surface} = resolve(Map.put(whole(), "title", "Age < 30 [EUR] (net) & more"))
    end
  end
end
