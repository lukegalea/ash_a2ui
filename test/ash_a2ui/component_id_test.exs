defmodule AshA2ui.ComponentIdTest do
  @moduledoc """
  Component ids. A 1.0 renderer takes only UAX #31 identifiers, and refuses the
  whole page for one that is not, so every surface of the test suite is encoded
  in both catalogs and each of its ids is checked.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.{ComponentId, Encoder, Info, Manifest, ResolvedView, Sections}
  alias AshA2ui.Test.{CheckRun, CheckRunUI, SchemaHelper, Surface}

  @identifier ~r/\A[\p{L}\p{Nl}_][\p{L}\p{Nl}\p{Mn}\p{Mc}\p{Nd}\p{Pc}]*\z/u
  @catalogs [:basic, :admin_v1]

  {:ok, modules} = :application.get_key(:ash_a2ui, :modules)

  @surfaces for module <- modules,
                Code.ensure_loaded?(module),
                function_exported?(module, :spark_dsl_config, 0),
                AshA2ui in Spark.extensions(module),
                Info.components(module) != [],
                do: module

  defp ids(components), do: Enum.map(components, & &1["id"])

  # The ids a component names where every catalog names them.
  defp references(%{"@path" => _path}), do: []

  defp references(%{} = map) do
    Enum.flat_map(map, fn
      {key, id} when key in ~w(child componentId trigger content) and is_binary(id) -> [id]
      {"children", [first | _] = ids} when is_binary(first) -> ids
      {_key, value} -> references(value)
    end)
  end

  defp references(list) when is_list(list), do: Enum.flat_map(list, &references/1)
  defp references(_other), do: []

  # The basic catalog has no chart, and its root names the one it leaves out.
  defp unfound(components, catalog) do
    missing = Enum.uniq(references(components)) -- ids(components)
    if catalog == :basic, do: Enum.reject(missing, &(&1 =~ ~r/^chart_/)), else: missing
  end

  defp static(module, catalog) do
    view = module |> ResolvedView.resolve(catalog: catalog) |> Sections.expand_static()
    records = if ResolvedView.multi_table?(view), do: %{}, else: []
    view |> Encoder.encode_surface(records, []) |> Surface.components()
  end

  for module <- @surfaces, catalog <- @catalogs do
    test "#{inspect(module)} (#{catalog}): every id is an identifier, one component's, and found" do
      components = static(unquote(module), unquote(catalog))
      ids = ids(components)

      assert Enum.reject(ids, &(&1 =~ @identifier)) == []
      assert ids -- Enum.uniq(ids) == []
      assert unfound(components, unquote(catalog)) == []
    end
  end

  test "the suite has surfaces to check" do
    assert length(@surfaces) > 100
    assert CheckRunUI in @surfaces
  end

  describe "a surface whose names are predicates" do
    setup do
      run =
        Ash.create!(
          CheckRun,
          %{
            name: "Nightly",
            complete: "Every lane",
            complete?: true,
            complete_x3F_: "Third",
            stage?: :done,
            risk?: :high
          },
          authorize?: false
        )

      %{run: run}
    end

    for catalog <- @catalogs do
      test "draws each field from its own path (#{catalog})", %{run: run} do
        opts = [authorize?: false, catalog: unquote(catalog)]
        state = Info.context_state_for(CheckRunUI, %{"run?" => run.id}, opts)
        surface = Info.build_surface(CheckRunUI, opts ++ [context_state: state])
        admin = if unquote(catalog) == :admin_v1, do: SchemaHelper.admin_catalogs()
        SchemaHelper.assert_valid_agent_message(hd(surface), catalogs: admin)

        components = Surface.components(surface)
        ids = ids(components)
        assert Enum.reject(ids, &(&1 =~ @identifier)) == []
        assert ids -- Enum.uniq(ids) == []
        assert unfound(components, unquote(catalog)) == []

        # A fieldDisplay in the admin catalog, a Text beside its label in the basic one.
        part = if unquote(catalog) == :admin_v1, do: "field", else: "value"
        by_id = Surface.components_by_id(surface)

        for {id, field} <- [
              {"complete", "complete"},
              {"complete_x3F_", "complete?"},
              {"complete_x5F_x3F_", "complete_x3F_"}
            ] do
          drawn = by_id["detail_facts_x3F__#{part}_#{id}"]
          assert inspect(drawn) =~ ~s("/detail/run?/#{field}"), id
        end

        detail = Surface.data_model(surface)["detail"]["run?"]
        assert %{"complete" => "Every lane", "complete_x3F_" => "Third"} = detail
        assert Map.has_key?(detail, "complete?")
      end
    end

    test "an action's id says which component it sits on" do
      for catalog <- @catalogs, %{"action" => %{}} = component <- static(CheckRunUI, catalog) do
        assert Surface.event(component)["sourceComponentId"] == component["id"]
      end
    end

    test "the manifest finds its tables" do
      for catalog <- @catalogs do
        manifest = Manifest.for_surface(CheckRunUI, catalog: catalog)
        %{component_id: id} = Enum.find(manifest.tables, &(&1.component_id != nil))
        assert id in ids(static(CheckRunUI, catalog))
        assert id =~ "runs_x3F_"
      end
    end
  end

  describe "encode/1" do
    test "leaves an identifier as it is" do
      for id <- ["root", "detail_run_field_complete", "lane__x_3", "ma_xb", "größe_Übung", "_x"],
          do: assert(ComponentId.encode(id) == id)
    end

    test "never gives two ids one form" do
      alphabet = ["_", "x", "3", "F", "?", "!", "a"]
      longer = fn words -> for word <- words, letter <- alphabet, do: word <> letter end
      words = Enum.flat_map(Enum.take(Stream.iterate([""], longer), 7), & &1)

      encoded = Enum.map(words, &ComponentId.encode("id" <> &1))
      assert Enum.all?(encoded, &(&1 =~ @identifier))
      assert length(Enum.uniq(encoded)) == length(words)
    end
  end

  test "a name that cannot be a step of a data path does not compile" do
    for {name, declared} <- [
          {~s(:"due/date"),
           ~s(component :detail, :"due/date" do\ncontext :run\nfields [:name]\nend)},
          {~s(:"a~b"), ~s(component :detail do\ncontext :run\nfields [:"a~b"]\nend)},
          {~s(:""), ~s(context :"" do\nresource AshA2ui.Test.CheckRun\nend)}
        ] do
      source = """
      defmodule AshA2ui.Test.Unusable#{System.unique_integer([:positive])}UI do
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.CheckRun

          context :run do
            resource AshA2ui.Test.CheckRun
          end

          #{declared}
        end
      end
      """

      said = Warnings.capture(fn -> Code.compile_string(source) end)
      assert said =~ "#{name} cannot be shown", said
    end
  end
end
