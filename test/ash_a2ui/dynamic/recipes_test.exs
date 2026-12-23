defmodule AshA2ui.Dynamic.RecipesTest.Odd do
  @moduledoc false
  # Recipes that go wrong, each in its own way.
  @behaviour AshA2ui.Dynamic.Recipe

  alias AshA2ui.Dynamic.Error

  @impl true
  def recipes do
    for {name, expand} <- [
          {"raises", fn bindings -> raise "no: #{inspect(bindings)}" end},
          {"matches", fn bindings -> Map.fetch!(bindings, :nothing) end},
          {"throws", fn bindings -> throw(bindings) end},
          {"exits", fn bindings -> exit(bindings) end},
          {"nil", fn _bindings -> nil end},
          {"text", fn _bindings -> "components" end},
          {"struct", fn _bindings -> Error.new("", "") end},
          {"tuple", fn _bindings -> {:error, :no} end},
          {"atoms", fn _bindings -> %{resource: "Part"} end},
          {"itself", fn bindings -> %{"recipe" => "itself", "bindings" => bindings} end},
          {"bound", fn bindings -> Map.put(bindings, "bindings", %{}) end},
          {"huge", fn _bindings -> %{"components" => Enum.to_list(1..6_000)} end},
          {"deep", fn _bindings -> Enum.reduce(1..20, %{}, &%{"d#{&1}" => &2}) end},
          {"says", fn bindings -> bindings["spec"] end}
        ],
        do: %{name: name, description: "It #{name}.", expand: expand}
  end
end

defmodule AshA2ui.Dynamic.RecipesTest.Twice do
  @moduledoc false
  @behaviour AshA2ui.Dynamic.Recipe

  alias AshA2ui.Dynamic.Recipes.Review

  @impl true
  def recipes, do: Review.recipes()
end

defmodule AshA2ui.Dynamic.RecipesTest.Wrong do
  @moduledoc false
  def recipes, do: [%{name: "two words\n", description: "", expand: & &1}]
end

defmodule AshA2ui.Dynamic.RecipesTest do
  @moduledoc """
  A spec that names a recipe. Its bindings are untrusted, and so is what is made of them.
  """

  # Not async: it writes the shared (public ETS) parts table.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper
  import ExUnit.CaptureLog

  alias AshA2ui.{Dynamic, Info}
  alias AshA2ui.Dynamic.{Error, Recipes}
  alias AshA2ui.Dynamic.RecipesTest.{Odd, Twice, Wrong}
  alias AshA2ui.Test.{JobGraph, Part, PartsTree}
  alias Spark.Dsl.Extension

  @host [
    allowlist: Dynamic.allowlist([Part]),
    sources: %{"parts" => PartsTree, "lineage" => JobGraph}
  ]

  @evidence [
    %{"kind" => "graph", "name" => "links", "source" => "lineage", "context" => "record"}
  ]

  setup do
    offer([Recipes.Review, Recipes.Directory, Recipes.Compare, Odd])
    on_exit(fn -> Application.delete_env(:ash_a2ui, :recipes) end)
  end

  defp offer(modules), do: Application.put_env(:ash_a2ui, :recipes, modules)

  defp request(name, bindings), do: %{"recipe" => name, "bindings" => bindings}

  defp review(more \\ %{}) do
    request(
      "review",
      Map.merge(
        %{
          "resource" => "Part",
          "queue" => ["id", "name"],
          "record" => ["name"],
          "evidence" => @evidence
        },
        more
      )
    )
  end

  defp directory(more \\ %{}) do
    request(
      "directory",
      Map.merge(%{"resource" => "Part", "list" => ["name"], "record" => ["id", "name"]}, more)
    )
  end

  defp compare, do: request("compare", %{"resource" => "Part", "fields" => ["id", "name"]})

  defp resolve(spec, opts \\ []),
    do: Dynamic.resolve(spec, Keyword.merge([surface_id: "s"] ++ @host, opts))

  defp resolve!(spec) do
    {:ok, surface} = resolve(spec)
    surface
  end

  defp refused(spec, opts \\ []) do
    assert {:error, [_ | _] = errors} = resolve(spec, opts)
    errors
  end

  describe "the recipes of this package" do
    test "arrange what the bindings describe" do
      for {request, columns} <- [
            {review(), [queue: [:queue], record: [:record], evidence: [:links]]},
            {directory(), [list: [:list], record: [:record]]},
            {compare(), [baseline: [:baseline], candidate: [:candidate]]}
          ] do
        surface = resolve!(request)

        [layout] =
          for %AshA2ui.Layout{} = layout <- Extension.get_entities(surface.dsl_state, [:a2ui]),
              do: layout

        assert Enum.map(layout.columns, &{&1.name, &1.components}) == columns

        [message] = Dynamic.build_surface(surface, catalog: :admin_v1, authorize?: false)
        assert_valid_agent_message(message, catalogs: admin_catalogs())
      end
    end

    test "take the optional bindings, and draw the same as the spec written out" do
      more = %{
        "title" => "Parts to review",
        "contexts" => [%{"name" => "other", "resource" => "Part"}]
      }

      surface = resolve!(review(more))

      assert surface.title == "Parts to review"
      assert Enum.map(Info.contexts(surface.dsl_state), & &1.name) == [:record, :other]

      written = resolve!(surface.spec)
      assert entities(written.dsl_state) == entities(surface.dsl_state)
      assert Dynamic.fingerprint(written) == Dynamic.fingerprint(surface)
    end

    test "say which binding is missing, unknown or of another shape" do
      for {request, words} <- [
            {request("review", %{"resource" => "Part"}), "it needs queue, record, evidence"},
            {review(%{"colour" => "red"}), "it has no binding colour"},
            {review(%{"evidence" => []}), "`evidence` is an array of components"},
            {review(%{"evidence" => %{}}), "`evidence` is an array of components"},
            {review(%{"evidence" => [%{"kind" => "graph"}]}), "needs a `name`"},
            {review(%{"evidence" => ["links"]}), "needs a `name`"},
            {review(%{"contexts" => "record"}), "`contexts` is an array of contexts"},
            {Map.delete(directory(), "bindings"), "it needs resource, list, record"}
          ] do
        assert [%Error{path: "bindings", message: message}] = refused(request)
        assert message =~ words
      end
    end
  end

  describe "a spec that names a recipe" do
    test "is refused when the host offers no such recipe" do
      for name <- ["Review", "", nil, 1, %{}, ["review"], "Elixir.AshA2ui.Dynamic.Recipes.Review"] do
        assert [%Error{path: "recipe", message: message}] = refused(request(name, %{}))
        assert message =~ "use one of:"
        assert message =~ "review"
      end

      offer([])
      assert [%Error{path: "recipe", message: "the host offers no recipe"}] = refused(review())

      Application.delete_env(:ash_a2ui, :recipes)
      assert [%Error{path: "recipe", message: "the host offers no recipe"}] = refused(review())
    end

    test "holds nothing beside its bindings" do
      spec = Map.merge(review(), %{"resource" => "Part", "components" => []})
      assert ["components", "resource"] = Enum.map(refused(spec), & &1.path)

      assert [%Error{path: "bindings", message: "bindings must be a JSON object"}] =
               refused(%{"recipe" => "review", "bindings" => []})

      # Bindings without a recipe are a key nobody draws.
      spec = %{"resource" => "Part", "components" => [%{"kind" => "table"}], "bindings" => %{}}
      assert [%Error{path: "bindings", message: message}] = refused(spec)
      assert message =~ "unknown"
    end

    test "is bounded, before and after it is expanded" do
      many = review(%{"queue" => List.duplicate("name", 6_000)})
      assert [%Error{message: message}] = refused(many)
      assert message =~ "at most 5000 values"
      refute message =~ "recipe"

      for {name, words} <- [{"huge", "at most 5000 values"}, {"deep", "at most 12 levels deep"}] do
        assert [%Error{message: message}] = refused(request(name, %{}))
        assert message =~ words
        assert message =~ "(in the spec that recipe #{name} made)"
      end
    end

    test "is refused in words when the recipe fails, and the bindings are repeated nowhere" do
      for name <- ~w(raises matches throws exits) do
        log =
          capture_log(fn ->
            assert [%Error{path: "recipe", message: message}] =
                     refused(request(name, %{"who" => "a private word"}))

            assert message == "recipe #{name} failed on these bindings"
          end)

        assert log =~ "recipe #{name}"
        refute log =~ "a private word"
      end
    end

    test "is refused when the recipe makes something else than a spec" do
      for name <- ~w(nil text struct tuple) do
        assert [%Error{path: "recipe", message: message}] = refused(request(name, %{}))
        assert message == "recipe #{name} made no spec of these bindings"
      end

      assert [%Error{message: message}] = refused(request("atoms", %{}))
      assert message =~ "the keys of a spec are strings"
    end

    test "cannot reach another recipe through the first" do
      for name <- ~w(itself bound) do
        assert [%Error{path: "recipe", message: message}] = refused(request(name, %{}))
        assert message =~ "names a recipe itself, and a recipe cannot"
      end

      nested = review(%{"evidence" => [Map.put(review(), "name", "links")]})
      assert Enum.any?(refused(nested), &(&1.path =~ ~r/components\[2\]/))
    end
  end

  describe "what a recipe makes" do
    test "is held to all that a spec is" do
      link = hd(@evidence)

      for {request, path} <- [
            {review(%{"resource" => "Secret"}), "resource"},
            {review(%{"queue" => ["password"]}), "a2ui.component.table.fields"},
            {review(%{"evidence" => [Map.put(link, "source", "Elixir.System")]}),
             "components[2].source"},
            {review(%{"evidence" => [Map.put(link, "colour", 1)]}), "components[2].colour"},
            {review(%{"evidence" => [Map.put(link, "world", "live")]}), "components[2].world"},
            {review(%{"evidence" => [Map.put(link, "simulated", false)]}),
             "components[2].simulated"},
            {review(%{"row_actions" => ["erase"]}), "a2ui.component.table.row_actions"},
            {review(%{"contexts" => [%{"name" => "x", "resource" => "Secret"}]}),
             "contexts[1].resource"}
          ] do
        errors = refused(request)
        assert Enum.any?(errors, &String.starts_with?(&1.path, path)), inspect({path, errors})
        assert Enum.all?(errors, &(&1.message =~ "(in the spec that recipe review made)"))
      end
    end

    test "is refused, and does not raise, whatever a binding holds" do
      odd = [nil, 1, true, "", "\"", [], [1], [nil], %{}, %{"name" => 1}, [%{}], [[["name"]]]]

      for request <- [review(), directory(), compare()],
          {binding, _value} <- request["bindings"],
          value <- odd do
        case resolve(put_in(request, ["bindings", binding], value)) do
          {:error, [%Error{} | _]} -> :ok
          # No fields are none, in a recipe as in any spec.
          {:ok, _surface} -> assert value == [] and binding in ~w(queue list record fields)
        end
      end
    end

    test "cannot take a name that the recipe has given" do
      for name <- ["queue", "record"] do
        evidence = [Map.put(hd(@evidence), "name", name)]
        assert [%Error{} | _] = refused(review(%{"evidence" => evidence}))
      end
    end

    test "makes no atom of a source, or of a recipe's name" do
      word = "recipe_word_#{System.unique_integer([:positive])}"
      refused(request(word, %{word => word}))
      refused(review(%{word => 1}))
      refused(review(%{"evidence" => [Map.put(hd(@evidence), "source", word)]}))

      assert_raise ArgumentError, fn -> String.to_existing_atom(word) end
    end

    test "is read as the reader the surface is built for" do
      test = self()

      graph = fn _context, opts ->
        send(test, {:read, opts[:actor][:id], opts[:tenant], opts[:authorize?] != false})
        {:ok, %{nodes: [], edges: []}}
      end

      Ash.create!(Part, %{id: "recipe_part", name: "Wheel"})
      state = %{"record" => %{"value" => "recipe_part", "label" => "Wheel"}}

      Dynamic.build_surface(resolve!(review()),
        catalog: :admin_v1,
        actor: %{id: "ana", graph: graph},
        tenant: "t1",
        context_state: state
      )

      assert_received {:read, "ana", "t1", true}
    end
  end

  describe "a composed surface" do
    test "holds the spec that was made, and what it was made from" do
      surface = resolve!(review())

      assert surface.recipe == "review@" <> Dynamic.fingerprint(review())
      refute is_map_key(surface.spec, "recipe")
      assert resolve!(surface.spec).recipe == nil

      # Stored, it no longer depends on the recipe.
      stored = Dynamic.serialize(surface)
      offer([])
      assert {:ok, again} = Dynamic.deserialize(stored, [surface_id: "s"] ++ @host)
      assert entities(again.dsl_state) == entities(surface.dsl_state)

      # A request that is stored does.
      assert {:error, [%Error{path: "recipe"}]} =
               review() |> Dynamic.serialize() |> Dynamic.deserialize(@host)
    end

    test "is promoted to the declaration, which names its recipe" do
      title = ~S(Parts" #{raise "no"} ) <> "\n  end\n# recipe: other"
      surface = resolve!(review(%{"title" => title}))
      module = Module.concat(__MODULE__, "Promoted#{System.unique_integer([:positive])}")
      opts = [module: module] ++ @host

      assert {:ok, source} = Dynamic.to_dsl_source(review(%{"title" => title}), opts)
      assert {:ok, ^source} = Dynamic.to_dsl_source(surface, opts)

      assert [line] = Regex.run(~r/^  # recipe: .*$/m, source)
      assert line == "  # recipe: #{surface.recipe}"
      assert source =~ Dynamic.fingerprint(surface)

      Code.compile_string(source)
      assert entities(module) == entities(surface.dsl_state)

      assert {:ok, plain} = Dynamic.to_dsl_source(surface.spec, opts)
      refute plain =~ ~r/^  # recipe: /m
    end

    test "is compared as what was made" do
      assert Dynamic.diff(review(), resolve!(review())).changes == []

      changed = Dynamic.diff(review(), review(%{"record" => ["id", "name"]}))
      assert [_ | _] = changed.changes

      assert_raise ArgumentError, ~r/the host offers no recipe|is not a recipe/, fn ->
        Dynamic.diff(request("none", %{}), review())
      end
    end
  end

  describe "spec_schema/2" do
    test "offers the recipes, with what each is for" do
      schema = Dynamic.spec_schema(@host[:allowlist])
      recipe = schema["properties"]["recipe"]

      assert "review" in recipe["enum"]
      assert recipe["description"] =~ "directory: A list beside the record chosen in it"
      assert validate(build_schema(schema), review()) == :ok
    end

    test "has no recipe when the host offers none" do
      offer([])
      schema = Dynamic.spec_schema(@host[:allowlist])

      refute is_map_key(schema["properties"], "recipe")
      refute is_map_key(schema["properties"], "bindings")
      assert schema["required"] == ["resource", "components"]
      assert {:error, _errors} = validate(build_schema(schema), review())
    end
  end

  test "what the host configured wrongly raises" do
    offer([Recipes.Review, Twice])
    assert_raise ArgumentError, ~r/two recipes are named review/, fn -> resolve(review()) end

    offer([Wrong])
    assert_raise ArgumentError, ~r/recipe name/, fn -> resolve(review()) end
  end

  defp entities(surface) do
    for entity <- Extension.get_entities(surface, [:a2ui]), do: plain(entity)
  end

  # An entity without where it was written.
  defp plain(%module{} = entity) do
    entity
    |> Map.from_struct()
    |> Map.drop([:__spark_metadata__, :__identifier__])
    |> Map.new(fn {key, value} -> {key, plain(value)} end)
    |> Map.put(:module, module)
  end

  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(other), do: other
end
