defmodule AshA2ui.RowLinkTest do
  @moduledoc """
  A table's `row_link` (admin catalog 3.39): a secondary link in each row,
  its address read from the row, drawn before the row's primary action.
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Test.{Appointment, PreviewedVisitsUI, SchemaHelper}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Appointment)
    end)

    :ok
  end

  defp surface do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(PreviewedVisitsUI, authorize?: false)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  test "the grid carries the link: its words, the row's address, its icon and new tab" do
    {components, _data} = surface()

    assert components["data_grid"]["rowLink"] == %{
             "label" => "Preview",
             "hrefPath" => "_row_link_href",
             "icon" => "eye",
             "newTab" => true
           }

    # the address field is loaded for the link, not drawn as a column
    paths = Enum.map(components["data_grid"]["columns"], & &1["path"])
    assert paths == ["title", "status"]
  end

  test "each row carries its own address, and none when its field is empty" do
    open = Ash.create!(Appointment, %{title: "Checkup"}, authorize?: false)
    Ash.create!(Appointment, %{title: "Done", status: :completed}, authorize?: false)

    {_components, data} = surface()
    rows = Map.new(data["records"], &{&1["title"], &1["_row_link_href"]})

    assert rows == %{"Checkup" => "/visits/#{open.id}", "Done" => ""}
  end

  test "row data without a row link is empty, and a value is written as a string" do
    assert AshA2ui.RowLink.row_data(nil, %{}) == %{}

    link = %AshA2ui.RowLink{label: "Open", href: :url}
    assert AshA2ui.RowLink.row_data(link, %{url: nil}) == %{"_row_link_href" => ""}
    assert AshA2ui.RowLink.row_data(link, %{url: "/a"}) == %{"_row_link_href" => "/a"}
  end

  test "the eye is in the icon vocabulary" do
    assert :eye in AshA2ui.Column.icons()
  end

  describe "compile-time checks" do
    defp define(component) do
      name = Module.concat(__MODULE__, "Bad#{System.unique_integer([:positive])}")

      capture_io(:stderr, fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(name) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.Appointment

                context :visit do
                  resource AshA2ui.Test.Appointment
                  picker false
                end

                unquote(component)
              end
            end
          end
        )
      end)
    end

    test "href must be a field of the table's resource" do
      assert define(
               quote do
                 component :table do
                   fields [:title]

                   row_link do
                     label "Preview"
                     href :nowhere
                   end
                 end
               end
             ) =~ "has href :nowhere, which is not a public attribute, calculation or aggregate"
    end

    test "the icon comes from the cell icon vocabulary" do
      assert define(
               quote do
                 component :table do
                   fields [:title]

                   row_link do
                     label "Preview"
                     icon :rocket
                     href :page_url
                   end
                 end
               end
             ) =~ "has icon :rocket, which is not one of"
    end

    test "only on tables" do
      assert define(
               quote do
                 component :detail, :card do
                   context :visit
                   fields [:title]

                   row_link do
                     label "Preview"
                     href :page_url
                   end
                 end
               end
             ) =~ "`row_link` is only supported on :table components"
    end
  end
end
