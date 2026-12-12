defmodule AshA2ui.StepBarFollowTest do
  @moduledoc """
  Admin catalog 3.44: a step action whose variant follows a table's
  selection (`when_selected`), and one left out of the bar while it waits
  (`until_selected :hidden`).
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Test.{Dossier, DossierStepBarFollowUI, DossierStepBarUI, SchemaHelper}

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)
  end

  defp bar(module) do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(module, actor: %{id: "m1", role: :manager})

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    Enum.find(surface["components"], &(&1["id"] == "step_bar"))
  end

  test "the wire: whenSelected follows the table, untilSelected hides the waiting action" do
    assert [blank, open] = bar(DossierStepBarFollowUI)["actions"]

    assert blank == %{
             "name" => "blank",
             "label" => "Start blank",
             "variant" => "primary",
             "href" => "/dossiers/new/details",
             "whenSelected" => %{"selection" => "/ui/selected/table", "variant" => "secondary"}
           }

    assert open["variant"] == "primary"
    assert open["selection"] == "/ui/selected/table"
    assert open["untilSelected"] == "hidden"
    refute Map.has_key?(open, "whenSelected")
  end

  test "without them, nothing changes on the wire" do
    for action <- bar(DossierStepBarUI)["actions"] do
      refute Map.has_key?(action, "whenSelected")
      refute Map.has_key?(action, "untilSelected")
    end
  end

  describe "the verifier" do
    defp compile(name, action) do
      capture_io(:stderr, fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(Module.concat(__MODULE__, name)) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.Dossier

                component :table do
                  fields [:name]
                  select_row true
                end

                step_bar do
                  unquote(action)
                end
              end
            end
          end
        )
      end)
    end

    test "when_selected defaults to the action's own selection" do
      action =
        quote do
          step_action(:go,
            href_field: :file_url,
            selection: :table,
            when_selected: [variant: :primary]
          )
        end

      assert compile("OwnSelection", action) == ""
    end

    test "when_selected needs a table to follow" do
      action = quote(do: step_action(:go, href: "/", when_selected: [variant: :secondary]))

      assert compile("NothingFollowed", action) =~
               ~r/step_action :go follows a selection with when_selected: name the table/
    end

    test "when_selected follows a table declared select_row true" do
      action =
        quote do
          step_action(:go, href: "/", when_selected: [variant: :secondary, selection: :other])
        end

      assert compile("NotSelectable", action) =~
               ~r/step_action :go when_selected follows :other, which is not a :table declared select_row true \(one of: :table\)/
    end

    test "until_selected :hidden needs a selection" do
      action = quote(do: step_action(:go, href: "/", until_selected: :hidden))

      assert compile("HiddenForever", action) =~
               ~r/step_action :go is hidden until a row is selected: give it `selection`/
    end
  end
end
