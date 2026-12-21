defmodule AshA2ui.RowOpensTest do
  @moduledoc """
  A table's `row_opens` (admin catalog 3.89): the row click and its primary
  button follow the row's link for the named field — the record's own page —
  instead of selecting a context or opening View. The click dispatches the
  `open_surface` envelope the linked cell already builds; no record read.
  """

  # Not async: it writes the shared (public ETS) links tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Test.{Links, SchemaHelper}
  alias AshA2ui.Test.Links.Note

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Note)
    end)

    :ok
  end

  defmodule OpensUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource AshA2ui.Test.Links.Note
      surface_id "row_opens_notes"

      context :person do
        resource AshA2ui.Test.Links.Person
        option_label :name
      end

      field :person_name do
        label "Person"
        link :person
      end

      component :table do
        fields [:title, :person_name]
        row_opens(:person_name)
      end
    end
  end

  defmodule OpensWithButtonUI do
    @moduledoc false
    use AshA2ui.Standalone

    a2ui do
      for_resource AshA2ui.Test.Links.Note
      surface_id "row_opens_button_notes"

      context :person do
        resource AshA2ui.Test.Links.Person
        option_label :name
      end

      field :person_name do
        label "Person"
        link :person
      end

      component :table do
        fields [:title, :person_name]
        row_opens(:person_name)

        primary_action do
          width 96
        end
      end
    end
  end

  defp surface do
    [%{"createSurface" => surface} = message] =
      List.wrap(AshA2ui.Info.build_surface(OpensUI, authorize?: false))

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    Map.new(surface["components"], &{&1["id"], &1})
  end

  test "the row click is the link's open_surface envelope, not View" do
    components = surface()
    grid = components["data_grid"]

    assert grid["rowClick"]["action"] == "open_surface"
    assert grid["rowClick"]["context"]["field"] == "person_name"
    assert grid["rowClick"]["context"]["surface"]["@path"] == "_links/person_name/surface"
    assert grid["rowClick"]["context"]["recordId"]["@path"] == "_links/person_name/recordId"

    # the click is the navigation: no View control beside it
    actions = Enum.map(grid["rowActions"], & &1["action"])
    assert "view_record" not in actions
  end

  test "a row_opens table's rows carry the primary button's label and variant" do
    ada = Ash.create!(Links.Person, %{name: "Ada"}, authorize?: false)
    Ash.create!(Note, %{title: "Kickoff", person_id: ada.id}, authorize?: false)
    on_exit(fn -> Ets.stop(Links.Person) end)

    # The notes table is shared with other tests in the run: this one's row is picked by its title.
    %{"updateDataModel" => %{"value" => %{"records" => records}}} =
      OpensWithButtonUI
      |> AshA2ui.Info.build_data_model(authorize?: false)
      |> List.wrap()
      |> Enum.find(&match?(%{"updateDataModel" => %{"value" => %{"records" => _}}}, &1))

    row = Enum.find(records, &(&1["title"] == "Kickoff"))

    # The row's button is drawn from `_primary_label` / `_primary_variant`. They come from the
    # data model, which is encoded without the link-openable annotation the components get, so
    # the row click's label must not depend on it: without them the button has no text.
    assert row["_primary_label"] == "Open"
    assert row["_primary_variant"] == "default"

    # The button is the row click itself, reading those two paths, and the click still follows
    # the link.
    components = Map.new(surface_of(OpensWithButtonUI)["components"], &{&1["id"], &1})
    click = components["data_grid"]["rowClick"]

    assert click["action"] == "open_surface"
    assert click["labelPath"] == "_primary_label"
    assert click["variantPath"] == "_primary_variant"
  end

  test "the manifest of a row_opens table with a primary_action names the button and its anchor" do
    manifest = AshA2ui.Manifest.for_surface(OpensWithButtonUI, authorize?: false)
    table = hd(manifest.tables)

    # Built from the view without the link-openable annotation, like the data model: the
    # click is "Open" all the same, or the journeys that press it have no anchor to name.
    assert %{label: "Open", selector: "[data-a2ui-primary-action]"} = table.primary_action

    assert Enum.any?(manifest.anchors, &(&1.kind == :primary_action))
  end

  defp surface_of(ui) do
    [%{"createSurface" => surface}] = List.wrap(AshA2ui.Info.build_surface(ui, authorize?: false))
    surface
  end

  describe "compile-time checks" do
    # A `row_opens` refusal is a compile-time verifier, so the define
    # compiles the bad surface and returns what the compiler said.
    defp define(component, top_level \\ quote(do: nil)) do
      name = Module.concat(__MODULE__, "Bad#{System.unique_integer([:positive])}")

      capture_io(:stderr, fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(name) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.Links.Note
                surface_id "bad_row_opens"

                context :person do
                  resource AshA2ui.Test.Links.Person
                  option_label :name
                end

                unquote(top_level)

                component :table do
                  unquote(component)
                end
              end
            end
          end
        )
      end)
    end

    test "row_opens and select_context are refused together" do
      assert define(
               quote do
                 fields [:title, :person_name]
                 select_context :person
                 row_opens(:person_name)
               end
             ) =~ "row_opens and select_context are alternatives"
    end

    test "row_opens names a field the table does not declare" do
      assert define(
               quote do
                 fields [:title]
                 row_opens(:person_name)
               end
             ) =~ "row_opens :person_name names a field the table does not declare"
    end

    test "row_opens names a field without a link" do
      assert define(
               quote do
                 fields [:title, :status]
                 row_opens(:status)
               end,
               quote do
                 field :status do
                   label "Status"
                 end
               end
             ) =~ "row_opens :status names a field of the table that does not declare a link"
    end
  end

  # the links domain is shared; make sure it still encodes
  test "the shipped NotesUI still builds" do
    assert [%{"createSurface" => _}] =
             AshA2ui.Info.build_surface(Links.NotesUI, authorize?: false)
  end
end
