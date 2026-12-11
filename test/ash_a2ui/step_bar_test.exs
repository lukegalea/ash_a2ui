defmodule AshA2ui.StepBarTest do
  @moduledoc """
  Admin catalog 3.32: a step bar pinned to the bottom of the page (a
  previous link, ways on, an "or" between the secondary and the primary
  ones) and a table whose rows are selected one at a time. A way on that
  needs the selected row reads its address from the row, or runs one of
  the table's row actions on it through the row's own invoke.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{Dossier, DossierStepBarUI, Messages, SchemaHelper}

  @manager %{id: "m1", role: :manager}

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)

    dossier =
      Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana", file_url: "/files/7"},
        authorize?: false
      )

    %{dossier: dossier}
  end

  defp surface(catalog, opts \\ []) do
    Application.put_env(:ash_a2ui, :catalog, catalog)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(DossierStepBarUI, [actor: @manager] ++ opts)

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  describe "the wire" do
    test "the stepBar is the entityPage's last child" do
      {components, _model} = surface(:admin_v1)

      assert List.last(components["root"]["children"]) == "step_bar"
      assert components["step_bar"]["component"] == "stepBar"
      assert components["step_bar"]["label"] == "Step actions"
      assert components["step_bar"]["separator"] == "or"

      assert components["step_bar"]["previous"] == %{
               "label" => "Previous: Choose a template",
               "href" => "/dossiers/new",
               "live" => "navigate"
             }
    end

    test "each way on is a navigation or an action, in declaration order" do
      {components, _model} = surface(:admin_v1)

      assert [blank, open, close] = components["step_bar"]["actions"]

      assert blank == %{
               "name" => "blank",
               "label" => "Start blank",
               "variant" => "secondary",
               "href" => "/dossiers/new/details",
               "pagePath" => "/page/blank"
             }

      assert open == %{
               "name" => "open",
               "label" => "Open the file",
               "variant" => "primary",
               "selection" => "/ui/selected/table",
               "hrefPath" => "_step_open"
             }

      assert close["selection"] == "/ui/selected/table"
      refute Map.has_key?(close, "href")

      assert close["action"] == %{
               "label" => "Close selected",
               "action" => "invoke",
               "context" => %{
                 "action" => "close",
                 "recordId" => %{"@path" => "/ui/selected/table/id"},
                 "component" => "table"
               }
             }
    end

    test "the table selects one row at a time, kept at /ui/selected/<table>", %{
      dossier: dossier
    } do
      {components, model} = surface(:admin_v1)

      assert components["data_grid"]["selectRow"] == %{
               "path" => "/ui/selected/table",
               "label" => "Select",
               "selectedLabel" => "Selected"
             }

      assert model["ui"]["selected"] == %{"table" => nil}

      # The rows carry the address the open action reads.
      assert [row] = model["records"]
      assert row["id"] == dossier.id
      assert row["_step_open"] == "/files/7"
    end

    test "a bar that reads a page value carries /page" do
      {_components, model} = surface(:admin_v1, page: %{blank: "/dossiers/new/details?from=list"})
      assert model["page"] == %{"blank" => "/dossiers/new/details?from=list"}
    end

    test "the words are translated: the host's in the metadata domain, Select in the library's" do
      {components, _model} =
        surface(:admin_v1, locale: "pseudo", gettext_fn: {AshA2ui.Test.PseudoLocale, :translate})

      bar = components["step_bar"]
      assert bar["label"] == "⟦Step actions⟧"
      assert bar["separator"] == "⟦or⟧"
      assert bar["previous"]["label"] == "⟦Previous: Choose a template⟧"

      assert Enum.map(bar["actions"], & &1["label"]) == [
               "⟦Start blank⟧",
               "⟦Open the file⟧",
               "⟦Close selected⟧"
             ]

      assert hd(tl(tl(bar["actions"])))["action"]["label"] == "⟦Close selected⟧"
      assert components["data_grid"]["selectRow"]["selectedLabel"] == "⟦Selected⟧"
    end

    test "the basic catalog draws none" do
      {components, _model} = surface(:basic)
      refute Enum.any?(Map.values(components), &(&1["component"] == "stepBar"))
    end
  end

  test "the action's envelope closes the selected row, re-read as the actor", %{
    dossier: dossier
  } do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    context = %{"action" => "close", "recordId" => dossier.id, "component" => "table"}

    assert {:ok, _messages} =
             ActionHandler.handle(
               DossierStepBarUI,
               Messages.call("invoke", "dossier_step_bar", context),
               actor: @manager
             )

    assert Ash.get!(Dossier, dossier.id, authorize?: false).state == :closed
  end

  test "the metadata template collects the bar's words" do
    keys = Metadata.surface_messages(DossierStepBarUI) |> Enum.map(&elem(&1, 1))

    for text <- [
          "Step actions",
          "or",
          "Previous: Choose a template",
          "Start blank",
          "Open the file",
          "Close selected"
        ] do
      assert text in keys, "#{text} is not collected"
    end
  end

  describe "the verifier" do
    defp compile(name, body, table \\ quote(do: select_row(true))) do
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
                  row_actions [:close]
                  unquote(table)
                end

                unquote(body)
              end
            end
          end
        )
      end)
    end

    defp bar(action) do
      quote do
        step_bar do
          unquote(action)
        end
      end
    end

    test "a step action needs an address or run" do
      assert compile("Nowhere", bar(quote(do: step_action(:go)))) =~
               ~r/step_action :go needs an address \(`href`, `page` or `href_field`\) or `run`/
    end

    test "a step action is not both" do
      body = bar(quote(do: step_action(:go, href: "/", run: :close, selection: :table)))
      assert compile("Both", body) =~ ~r/step_action :go declares both `run` and an address/
    end

    test "href_field and run read a selection" do
      assert compile("NoSelection", bar(quote(do: step_action(:go, run: :close)))) =~
               ~r/step_action :go reads the selected row: give it `selection`/
    end

    test "selection names a table declared select_row true" do
      body = bar(quote(do: step_action(:go, run: :close, selection: :table)))

      assert compile("NotSelectable", body, quote(do: nil)) =~
               ~r/step_action :go selection :table is not a :table declared select_row true/
    end

    test "run is one of the table's row actions" do
      body = bar(quote(do: step_action(:go, run: :destroy, selection: :table)))

      assert compile("NotARowAction", body) =~
               ~r/step_action :go runs :destroy, which is not one of :table's row_actions/
    end

    test "step action names are unique" do
      body =
        quote do
          step_bar do
            step_action(:go, href: "/a")
            step_action(:go, href: "/b")
          end
        end

      assert compile("Twice", body) =~ ~r/step_action :go is declared twice/
    end

    test "select_row is not with select_context" do
      body =
        quote do
          context :dossier do
            resource AshA2ui.Test.Dossier
            picker false
          end
        end

      table =
        quote do
          select_row(true)
          select_context(:dossier)
        end

      assert compile("BothSelect", body, table) =~
               ~r/:table declares select_context and select_row; pick one/
    end
  end
end
