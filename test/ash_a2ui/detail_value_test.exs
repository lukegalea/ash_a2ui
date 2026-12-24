defmodule AshA2ui.DetailValueTest do
  @moduledoc """
  A column's detail line takes a `{value}` (admin catalog 3.102), as its
  caption does: `detail_value` names the table field the renderer puts in its
  place, as it is, and the column's detail carries it as `valuePath`.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Test.{ColumnApproval, SchemaHelper, Warnings}

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
    :ok
  end

  defp surface(resource) do
    [%{"createSurface" => %{"components" => components, "dataModel" => data}} = message] =
      AshA2ui.Info.build_surface(resource, authorize?: false)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(components, &{&1["id"], &1}), data}
  end

  test "the column's detail names the field that fills {value}, beside the date's" do
    {components, _data} = surface(ColumnApproval)

    assert [%{"path" => "title", "detail" => detail}] = components["data_grid"]["columns"]

    assert detail == %{
             "path" => "_detail_title",
             "datePath" => "approved_on",
             "valuePath" => "approvals"
           }
  end

  test "rows carry the value as it is and the line with its placeholder, for the renderer to fill" do
    Ash.create!(
      ColumnApproval,
      %{title: "Supply agreement", stage: :circulating, approvals: "1 of 2"},
      authorize?: false
    )

    Ash.create!(
      ColumnApproval,
      %{title: "Lease", stage: :approved, approved_on: ~D[2026-12-01]},
      authorize?: false
    )

    Ash.create!(ColumnApproval, %{title: "Draft"}, authorize?: false)

    {_components, data} = surface(ColumnApproval)
    by_title = Map.new(data["records"], &{&1["title"], &1})

    assert %{"approvals" => "1 of 2", "_detail_title" => "{value} approved"} =
             by_title["Supply agreement"]

    assert by_title["Lease"]["_detail_title"] == "Approved {date}"
    assert by_title["Draft"]["_detail_title"] == ""
  end

  test "detail_value round-trips through a dynamic spec and its promoted DSL" do
    {:ok, spec, _rejections} = Importer.import(ColumnApproval)
    [table] = spec["components"]

    assert [%{"name" => "title", "detail" => "stage", "detail_value" => "approvals"}] =
             table["columns"]

    allowlist = Dynamic.allowlist([ColumnApproval])
    {:ok, resolved} = Dynamic.resolve(spec, allowlist: allowlist)

    [%{"createSurface" => %{"components" => message}}] =
      Dynamic.build_surface(resolved, authorize?: false)

    grid = Enum.find(message, &(&1["id"] == "data_grid"))
    {components, _data} = surface(ColumnApproval)
    assert grid["columns"] == components["data_grid"]["columns"]

    assert {:ok, source} =
             Dynamic.to_dsl_source(spec,
               module: AshA2ui.Test.PromotedApprovals,
               allowlist: allowlist
             )

    assert source =~ "detail_value :approvals"
  end

  describe "compile-time checks" do
    defp define(column_body) do
      Warnings.capture(fn ->
        Module.create(
          Module.concat(__MODULE__, :"Fixture#{System.unique_integer([:positive])}"),
          quote do
            use Ash.Resource, domain: nil, extensions: [AshA2ui]

            attributes do
              uuid_primary_key :id
              attribute :title, :string, public?: true
              attribute :stage, :atom, public?: true
              attribute :approvals, :string, public?: true
            end

            actions do
              defaults [:read]
            end

            a2ui do
              component :table do
                fields [:title, :stage, :approvals]

                column :title do
                  unquote(column_body)
                end
              end
            end
          end,
          Macro.Env.location(__ENV__)
        )
      end)
    end

    test "a detail line with its value compiles cleanly" do
      assert define(
               quote do
                 detail :stage
                 detail_value :approvals
                 detail_text circulating: "{value} approved"
               end
             ) == ""
    end

    test "a {value} needs a detail_value" do
      assert define(
               quote do
                 detail :stage
                 detail_text circulating: "{value} approved"
               end
             ) =~ "a {value} in detail_text without a detail_value field"
    end

    test "a detail_value needs a {value} to fill" do
      assert define(
               quote do
                 detail :stage
                 detail_value :approvals
                 detail_text circulating: "Circulating"
               end
             ) =~ "detail_value without a {value} in any detail_text"
    end

    test "a detail_value needs a detail field" do
      assert define(
               quote do
                 detail_value :approvals
               end
             ) =~ "detail_value or detail icons without a detail field"
    end

    test "a detail_value must be a table field" do
      assert define(
               quote do
                 detail :stage
                 detail_value :nope
                 detail_text circulating: "{value} approved"
               end
             ) =~ ~r/column :title references field :nope/
    end
  end
end
