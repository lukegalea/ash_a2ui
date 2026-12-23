defmodule AshA2ui.Dynamic.PredicateNamesTest do
  @moduledoc """
  A spec names a field that ends in `?` as it is. The name is looked up and never made.
  """

  use ExUnit.Case, async: true

  import AshA2ui.Test.SchemaHelper

  alias AshA2ui.{ActionHandler, Dynamic, Info}
  alias AshA2ui.Dynamic.Error
  alias AshA2ui.Test.{CheckRun, CheckRunListUI, Messages, Surface}

  @allowlist Dynamic.allowlist([CheckRun])

  @spec_map %{
    "resource" => "CheckRun",
    "queries" => [
      %{
        "name" => "runs_q",
        "search_fields" => ["name"],
        "filters" => ["complete?", "stage?"],
        "sortable" => ["name", "complete?"],
        "default_sort" => [%{"field" => "complete?", "direction" => "desc"}],
        "presets" => [%{"name" => "finished", "filter" => %{"complete?" => true}}]
      }
    ],
    "components" => [
      %{
        "kind" => "table",
        "name" => "runs",
        "fields" => ["name", "complete?", "stage?"],
        "query" => "runs_q"
      }
    ],
    "fields" => [%{"name" => "complete?", "label" => "Finished"}]
  }

  setup do
    for {name, complete?} <- [{"Nightly", true}, {"Weekly", false}],
        do: Ash.create!(CheckRun, %{name: name, complete?: complete?, stage?: :planned})

    {:ok, surface} =
      Dynamic.resolve(@spec_map, allowlist: @allowlist, surface_id: "check_run_list")

    %{surface: surface}
  end

  defp refused(spec) do
    {:error, errors} = Dynamic.resolve(spec, allowlist: @allowlist)
    Error.messages(errors)
  end

  defp put_component(key, value), do: put_in(@spec_map, ["components", Access.at(0), key], value)

  for catalog <- [:basic, :admin_v1] do
    test "a composed list draws what a declared one draws (#{catalog})", %{surface: surface} do
      [composed] = Dynamic.build_surface(surface, catalog: unquote(catalog))
      [declared] = Info.build_surface(CheckRunListUI, catalog: unquote(catalog))

      catalogs = if unquote(catalog) == :admin_v1, do: admin_catalogs()
      assert_valid_agent_message(composed, catalogs: catalogs)
      assert Surface.components(composed) == Surface.components(declared)

      assert Enum.map(Surface.data_model(composed)["records"], &{&1["name"], &1["complete?"]}) ==
               [{"Nightly", true}, {"Weekly", false}]
    end
  end

  test "it filters and sorts as a declared one does", %{surface: surface} do
    names = fn query ->
      invocation =
        Messages.call("query", "check_run_list", %{"component" => "runs", "query" => query})

      for ui <- [surface.dsl_state, CheckRunListUI] do
        {:ok, messages} = ActionHandler.handle(ui, invocation, [])
        for row <- rows(messages), do: row["name"]
      end
    end

    assert [["Weekly"], ["Weekly"]] = names.(%{"filters" => %{"complete?" => "false"}})

    assert [["Weekly", "Nightly"], ["Weekly", "Nightly"]] =
             names.(%{"sort" => %{"field" => "complete?", "dir" => "asc"}})
  end

  defp rows(messages) do
    Enum.find_value(messages, fn message ->
      case message["updateDataModel"] do
        %{"path" => "/records", "value" => rows} -> rows
        _other -> nil
      end
    end)
  end

  test "a name that is no field of the resource is refused, and becomes no atom" do
    unknown = "never_heard_of_#{System.unique_integer([:positive])}?"

    for spec <- [
          put_component("fields", [unknown]),
          put_component("date_field", unknown),
          put_in(@spec_map, ["queries", Access.at(0), "filters"], [unknown]),
          put_in(@spec_map, ["fields", Access.at(0), "name"], unknown)
        ] do
      assert Enum.join(refused(spec)) =~ unknown
      assert_raise ArgumentError, fn -> String.to_existing_atom(unknown) end
    end
  end

  test "an atom that is something else's name is refused by what the resource has" do
    assert Enum.join(refused(put_component("fields", ["empty?"]))) =~ ":empty?"
  end

  test "only one mark, and only at the end" do
    for name <- ["complete??", "comp?lete", "?", "complete!", "complete? "] do
      assert Enum.join(refused(put_component("fields", [name]))) =~ "is not a valid name"
    end
  end

  test "a spec cannot give its own parts such a name" do
    assert [message] = refused(put_component("name", "complete?"))
    assert message =~ ~s(components[0].as: "complete?" is not a valid name here)

    assert [message] = refused(put_in(@spec_map, ["queries", Access.at(0), "name"], "complete?"))
    assert message =~ ~s(queries[0].name: "complete?" is not a valid name here)
  end

  test "the schema and the source of a spec know the name" do
    schema = @allowlist |> Dynamic.spec_schema() |> build_schema()
    assert :ok = validate(schema, @spec_map)

    {:ok, source} = Dynamic.to_dsl_source(@spec_map, module: RunsUI, allowlist: @allowlist)
    assert source =~ "fields [:name, :complete?, :stage?]"
    assert source =~ "filter complete?: true"
  end
end
