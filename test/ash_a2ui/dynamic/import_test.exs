defmodule AshA2ui.Dynamic.ImportTest do
  @moduledoc """
  Whatever a surface declares is in the spec the importer makes of it, or is a rejection:
  over every surface the test suite declares.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Dynamic.Parser
  alias AshA2ui.Dynamic.Sources
  alias AshA2ui.Test.{Author, Bucket, BucketWord, MarkedValue, Tag, Ticket}
  alias Spark.Dsl.Extension

  # Every surface of the test suite, with what its host would have to offer for it. A spec cannot give its own
  # parts a name that ends in "?", as the parts of `CheckRunUI` have.
  defp surfaces do
    {:ok, modules} = :application.get_key(:ash_a2ui, :modules)

    for module <- Enum.sort(modules),
        Code.ensure_loaded?(module) and function_exported?(module, :spark_dsl_config, 0),
        AshA2ui in Spark.extensions(module),
        module != AshA2ui.Test.CheckRunUI do
      components = AshA2ui.Info.components(module)
      resource = AshA2ui.Info.resource!(module)

      resources =
        [resource | Enum.map(AshA2ui.Info.contexts(module), & &1.resource)] ++
          Enum.flat_map(components, &[&1.resource, &1.sections && &1.sections.source])

      {module,
       allowlist: resources |> Enum.reject(&is_nil/1) |> Enum.uniq() |> Dynamic.allowlist(),
       sources: sources(components, resource),
       via_allowlist:
         for(
           %{via: {delegate, _function, _args}} <- AshA2ui.Info.action_settings(module),
           do: delegate
         )}
    end
  end

  defp sources(components, resource) do
    for {component, index} <- Enum.with_index(components),
        component.name in Sources.kinds(),
        into: %{} do
      source =
        component.source ||
          {resource, component.action,
           fields: row_keys(component),
           simulated: component.simulated,
           synthetic: component.synthetic}

      {"source#{index}", source}
    end
  end

  # The buttons of a page header are offered where the host names the surface that has the
  # word on them, as it would for a spec made from its own surface.
  defp host_word(%{"page_header" => %{"actions" => [_ | _]}}, module, host),
    do: [actions_from: module] ++ host

  defp host_word(_spec, _module, host), do: host

  defp row_keys(component) do
    Enum.filter(
      List.wrap(component.fields) ++
        [component.x, component.events | List.wrap(component.y)] ++
        List.wrap(component.rules) ++ List.wrap(component.band),
      &(is_atom(&1) and not is_nil(&1))
    )
  end

  test "every surface of the suite imports, and what it declares is carried or rejected" do
    surfaces = surfaces()
    assert length(surfaces) > 150

    lost =
      for {module, host} <- surfaces do
        {:ok, spec, rejections} = Importer.import(module, Keyword.take(host, [:sources]))

        if spec["components"] do
          case Dynamic.resolve(spec, [surface_id: "s"] ++ host_word(spec, module, host)) do
            {:ok, surface} ->
              differences(module, surface, rejections)

            {:error, errors} ->
              flunk("#{inspect(module)}: #{inspect(Dynamic.Error.messages(errors))}")
          end
        else
          assert rejections != []
          []
        end
      end

    assert List.flatten(lost) == []
  end

  test "the source of every spec compiles to the surface the spec makes" do
    for {module, host} <- surfaces(),
        {:ok, %{"components" => _} = spec, _rejections} <-
          [Importer.import(module, Keyword.take(host, [:sources]))] do
      host = host_word(spec, module, host)
      {:ok, surface} = Dynamic.resolve(spec, [surface_id: "s"] ++ host)
      name = Module.concat(__MODULE__, "Promoted#{System.unique_integer([:positive])}")
      {:ok, source} = Dynamic.to_dsl_source(spec, [module: name] ++ host)
      [{promoted, _binary}] = Code.compile_string(source)

      assert entities(promoted) == entities(surface.dsl_state), inspect(module)
    end
  end

  # Keys that no declared surface of the suite has a use for.
  @others [
    %{
      "resource" => "Ticket",
      "page_header" => %{
        "context" => "author",
        "title" => "name",
        "eyebrow" => "Author",
        "tags" => [
          %{
            "field" => "name",
            "icon" => "user",
            "help" => "Who",
            "help_label" => "About the name"
          },
          %{"field" => "name", "icon_field" => "name"}
        ],
        "meta" => [
          %{
            "field" => "name",
            "tone" => "name",
            "icon_field" => "name",
            "help_field" => "name",
            "help_label" => "About the name"
          }
        ]
      },
      "contexts" => [
        %{
          "name" => "author",
          "resource" => "Author",
          "label" => "Written by",
          "option_value" => "id",
          "option_sort" => "name"
        }
      ],
      "actions" => [
        %{
          "name" => "update",
          "label" => "Close",
          "optimistic" => "remove",
          "on_failure" => "restore"
        }
      ],
      "components" => [
        %{
          "kind" => "table",
          "name" => "tickets",
          "fields" => ["subject", "author_id"],
          "row_actions" => ["update"]
        },
        %{"kind" => "detail", "name" => "who", "context" => "author", "fields" => ["name"]},
        %{"kind" => "detail", "name" => "one", "context" => "author", "fields" => ["name"]},
        %{"kind" => "detail", "name" => "two", "context" => "author", "fields" => ["name"]},
        %{
          "kind" => "form",
          "fields" => ["subject", "author_id"],
          "create_action" => "create",
          "update_action" => "update",
          "nested_forms" => [
            %{
              "name" => "tags",
              "label" => "Labels",
              "option_label" => "name",
              "option_value" => "id",
              "option_sort" => "name",
              "option_limit" => 20
            }
          ]
        }
      ],
      "fields" => [
        # 3.103: a form's field marked required, starting from a field of the record.
        %{"name" => "subject", "required" => true, "default_from" => "subject"},
        %{
          "name" => "author_id",
          "relationship" => "author",
          "hide_label" => true,
          "option_value" => "id",
          "option_sort" => "name",
          "link" => "author",
          "link_label" => "name"
        }
      ],
      "layout" => %{
        "name" => "work",
        "columns" => [
          %{"name" => "list", "label" => "Tickets", "components" => ["tickets"]},
          %{"name" => "who", "components" => ["who"], "expanded" => true},
          %{"name" => "one", "row" => 2, "components" => ["one"]},
          %{"name" => "two", "row" => 2, "components" => ["two"]}
        ]
      }
    },
    %{
      "resource" => "MarkedValue",
      "components" => [
        %{
          "kind" => "table",
          "fields" => ["name", "score"],
          "row_layout" => %{"title" => "name", "mark" => %{"calc" => "name_mark"}}
        }
      ]
    },
    %{
      "resource" => "MarkedValue",
      "components" => [
        %{
          "kind" => "table",
          "fields" => ["name", "status", "band"],
          "row_layout" => %{
            "title" => "name",
            "evidence" => %{"calc" => "name_evidence"},
            "assurance" => %{"calc" => "name_assurance"},
            "disagreement" => %{"calc" => "name_disagreement"}
          }
        }
      ],
      "fields" => [
        %{"name" => "status", "evidence" => %{"calc" => "status_evidence"}},
        %{
          "name" => "band",
          "assurance" => %{"calc" => "band_assurance"},
          "disagreement" => %{"calc" => "band_disagreement"}
        }
      ]
    },
    %{
      "resource" => "BucketWord",
      "components" => [
        %{
          "kind" => "table",
          "fields" => ["word"],
          "read_action" => "bucketed",
          "sections" => %{
            "source" => "Bucket",
            "scope_by" => "bucket_id",
            "label" => "name",
            "value" => "id",
            "read_action" => "read",
            "limit" => 5
          }
        },
        %{
          "kind" => "chart",
          "source" => "count",
          "type" => "dots",
          "x" => "word",
          "y" => ["length"],
          "events" => "marks"
        },
        %{
          "kind" => "chart",
          "name" => "limit",
          "source" => "made_up",
          "type" => "calibration",
          "x" => "word",
          "y" => ["length"],
          "rules" => ["most"]
        }
      ]
    }
  ]

  test "there is a spec for every key, and each is written as source and read back" do
    host = [
      allowlist: Dynamic.allowlist([Author, Bucket, BucketWord, MarkedValue, Tag, Ticket]),
      sources: %{
        "count" => {BucketWord, :count_report, fields: [:word, :length, :marks]},
        "made_up" => {BucketWord, :count_report, fields: [:word, :length, :most], synthetic: true}
      }
    ]

    for spec <- @others do
      name = Module.concat(__MODULE__, "Other#{System.unique_integer([:positive])}")
      {:ok, source} = Dynamic.to_dsl_source(spec, [module: name] ++ host)
      [{module, _binary}] = Code.compile_string(source)
      {:ok, read, rejections} = Importer.import(module, Keyword.take(host, [:sources]))

      # Only defaults are added to what the spec said.
      assert Enum.reject(
               Dynamic.diff(spec, read).changes,
               &(&1.kind == :changed and &1.from == nil)
             ) == []

      assert Enum.map(rejections, & &1.feature) == ["surface_id"]
    end

    specs =
      @others ++
        for {module, host} <- surfaces() do
          {:ok, spec, _rejections} = Importer.import(module, Keyword.take(host, [:sources]))
          spec
        end

    for {entity, keys} <- Parser.vocabulary() do
      used = specs |> Enum.flat_map(&within(&1, entity)) |> Enum.flat_map(&Map.keys/1)
      assert {entity, keys -- used} == {entity, []}
    end
  end

  # The entities of a kind that a spec has.
  defp within(spec, :spec), do: [spec]
  defp within(spec, :layout), do: some(spec["layout"])
  defp within(spec, :document_pane), do: some(spec["document_pane"])

  defp within(spec, :page_header), do: some(spec["page_header"])

  defp within(spec, part) when part in [:tag, :meta, :header_action] do
    key = %{tag: "tags", meta: "meta", header_action: "actions"}[part]
    spec |> within(:page_header) |> Enum.flat_map(&some(&1[key]))
  end

  defp within(spec, :layout_column),
    do: spec |> within(:layout) |> Enum.flat_map(& &1["columns"])

  defp within(spec, :preset),
    do: spec |> within(:query) |> Enum.flat_map(&some(&1["presets"]))

  defp within(spec, entity) when entity in [:component, :field, :action, :context],
    do: some(spec["#{entity}s"])

  defp within(spec, :query), do: some(spec["queries"])

  defp within(spec, entity) do
    key = if entity in [:column, :group, :nested_form], do: "#{entity}s", else: "#{entity}"
    spec |> within(:component) |> Enum.flat_map(&some(&1[key]))
  end

  defp some(nil), do: []
  defp some(value), do: List.wrap(value)

  defp entities(surface),
    do: surface |> Extension.get_entities([:a2ui]) |> Enum.map(&options/1) |> Enum.sort()

  # What is declared on the surface, is not in the one its spec makes, and is in no rejection.
  defp differences(module, surface, rejections) do
    said = Enum.map(rejections, & &1.path)
    features = Enum.map(rejections, & &1.feature)

    for {entity, path} <- placed(Extension.get_entities(module, [:a2ui])),
        path not in said and entity_name(entity) not in features,
        made = find(Extension.get_entities(surface.dsl_state, [:a2ui]), entity),
        {option, value} <- options(entity),
        Map.get(options(made || %{}), option) != value,
        # Every parameter, which a spec names.
        {option, value} != {:params, nil},
        not Enum.any?(said, &String.starts_with?(&1, "#{path}.#{option}")),
        do: {module, path, option, value, made && Map.get(options(made), option)}
  end

  defp placed(entities) do
    entities
    |> Enum.group_by(& &1.__struct__)
    |> Enum.flat_map(fn {struct, entities} ->
      name =
        %{
          AshA2ui.Component => "components",
          AshA2ui.Query => "queries",
          AshA2ui.Field => "fields",
          AshA2ui.Action => "actions",
          AshA2ui.Context => "contexts",
          AshA2ui.Layout => "layout",
          AshA2ui.DocumentPane => "document_pane",
          AshA2ui.PageHeader => "page_header"
        }[struct]

      for {entity, index} <- Enum.with_index(entities), do: {entity, place(name, index)}
    end)
  end

  defp place(nil, _index), do: "nowhere"
  defp place(name, _index) when name in ["layout", "document_pane", "page_header"], do: name
  defp place(name, index), do: "#{name}[#{index}]"

  defp find(entities, %AshA2ui.Component{} = component),
    do:
      Enum.find(
        entities,
        &(is_struct(&1, AshA2ui.Component) and
            AshA2ui.Component.key(&1) == AshA2ui.Component.key(component))
      )

  defp find(entities, %AshA2ui.PageHeader{}),
    do: Enum.find(entities, &is_struct(&1, AshA2ui.PageHeader))

  defp find(entities, %struct{} = entity),
    do: Enum.find(entities, &(is_struct(&1, struct) and &1.name == entity.name))

  defp entity_name(%struct{}) do
    [section] = AshA2ui.sections()
    Enum.find_value(section.entities, &(&1.target == struct && to_string(&1.name)))
  end

  # Its kind is the name of a component that has none.
  defp options(%AshA2ui.Component{as: nil, name: kind} = component) when kind != :form,
    do: options(%{component | as: kind})

  defp options(entity) when is_struct(entity) do
    entity |> Map.from_struct() |> Map.drop([:__spark_metadata__, :__identifier__]) |> plain()
  end

  defp options(none), do: none

  defp plain(value) when is_struct(value), do: options(value)
  defp plain(value) when is_map(value), do: Map.new(value, fn {k, v} -> {k, plain(v)} end)

  # The keys of a JSON object have no order.
  defp plain([{key, _value} | _] = value) when is_atom(key), do: value |> Map.new() |> plain()
  defp plain(value) when is_list(value), do: Enum.map(value, &plain/1)
  # A link to a surface by its key, as an atom or as text.
  defp plain({surface, path}), do: {to_string(surface), List.wrap(path)}
  defp plain(value), do: value
end
