defmodule AshA2ui.HideLabelTest do
  @moduledoc """
  `hide_label true` on a `field` (admin catalog 3.68): its value is drawn
  without its label, which is still sent, as the value's name.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.Test.{Owner, SchemaHelper, Surface}

  defmodule OwnerCardUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource AshA2ui.Test.Owner
      surface_id "owner_card"

      context :owner do
        resource AshA2ui.Test.Owner
        option_label :email
        picker false
      end

      component :table do
        fields [:name, :email]
      end

      component :form do
        fields [:name, :email]
      end

      component :detail, :card do
        context :owner
        fields [:name, :email]
      end

      field :email do
        label "Address"
        note "From sign-up"
        hide_label(true)
      end

      field :name, do: hide_label(false)
    end
  end

  defmodule MatricesUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource AshA2ui.Test.MarkedResult
      surface_id "matrices"

      component :table, :hidden do
        fields [:case_name, :candidate, :outcome]
        display :matrix
        row_field :case_name
        column_field :candidate
        cell_field :outcome
        cell_mark {:calc, :outcome_mark}
      end

      component :table, :drawn do
        fields [:case_name, :candidate, :outcome]
        display :matrix
        row_field :candidate
        column_field :case_name
        cell_field :outcome
        cell_mark {:calc, :outcome_mark}
      end

      component :table, :plain do
        fields [:case_name, :candidate, :outcome]
        display :matrix
        row_field :case_name
        column_field :candidate
        cell_field :outcome
      end

      field :case_name do
        label "Case"
        hide_label(true)
      end
    end
  end

  defp components(catalog, ui \\ OwnerCardUI) do
    [message] = AshA2ui.Info.build_surface(ui, authorize?: false, catalog: catalog)
    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    Surface.components_by_id(message)
  end

  test "a card and a record panel are told not to draw the label, and have it" do
    components = components(:admin_v1)

    for id <- ["detail_card_field_email", "field_display_email"] do
      assert %{"label" => "Address", "hideLabel" => true} = components[id], id
    end

    assert components["detail_card_field_email"]["note"] == "From sign-up"
  end

  test "the heading in the corner of a matrix is not drawn, and is sent as its name" do
    [message] = AshA2ui.Info.build_surface(MatricesUI, authorize?: false, catalog: :admin_v1)

    matrices =
      for {_id, %{"component" => "matrixGrid"} = grid} <- components(:admin_v1, MatricesUI),
          do: grid

    assert Map.new(matrices, &{&1["matrix"]["@path"], &1["hideCorner"]}) ==
             %{"/_matrix_hidden" => true, "/_matrix_drawn" => nil}

    data = Surface.data_model(message)

    for matrix <- ["_matrix_hidden", "_matrix_plain"],
        do: assert(hd(data[matrix]["columns"])["text"] == "Case")

    for {_id, component} <- components(:basic, MatricesUI),
        do: refute(is_map_key(component, "hideCorner"))
  end

  test "a label that is drawn, and those of the table and the form, are sent as they were" do
    components = components(:admin_v1)
    hidden = for {id, %{"hideLabel" => _hidden}} <- components, do: id
    assert Enum.sort(hidden) == ["detail_card_field_email", "field_display_email"]

    assert %{"columns" => columns} =
             Enum.find(Map.values(components), &(&1["component"] == "dataGrid"))

    assert "Address" in Enum.map(columns, & &1["label"])
  end

  test "the basic catalog has no name but the label, and draws it" do
    components = components(:basic)
    refute Enum.any?(components, fn {_id, component} -> component["hideLabel"] end)
    assert inspect(components["detail_card_label_email"] || components) =~ "Address"
  end

  test "a composed surface has it, and is imported and promoted with it" do
    assert {:ok, spec, _rejections} = Importer.import(OwnerCardUI)
    fields = Map.new(spec["fields"], &{&1["name"], &1})
    assert fields["email"]["hide_label"] == true

    opts = [allowlist: Dynamic.allowlist([Owner])]
    assert {:ok, _surface} = Dynamic.resolve(spec, [surface_id: "s"] ++ opts)
    assert {:ok, source} = Dynamic.to_dsl_source(spec, [module: MyApp.OwnerCardUI] ++ opts)
    assert source =~ "hide_label true"

    odd = put_in(spec, ["fields"], [%{"name" => "email", "hide_label" => "yes"}])
    assert {:error, [%{message: message}]} = Dynamic.resolve(odd, [surface_id: "s"] ++ opts)
    assert message =~ "hide_label"
  end
end
