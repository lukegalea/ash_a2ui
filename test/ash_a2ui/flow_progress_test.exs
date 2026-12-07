defmodule AshA2ui.FlowProgressTest do
  @moduledoc """
  Admin catalog 3.23: a surface shows its place in a flow of pages. The
  `flow_progress` entity declares the steps and the current one; the
  surface carries a `flowProgress` component first in the entityPage body,
  bound to `/flow/steps`, whose states come from the declaration and the
  host page's values (`skip_when_page`).
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.FlowProgress
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{Dossier, DossierFlowUI, SchemaHelper}

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)

    dossier = Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana"}, authorize?: false)
    %{dossier: dossier}
  end

  defp surface(catalog, dossier, opts \\ []) do
    Application.put_env(:ash_a2ui, :catalog, catalog)

    selection = %{"dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}}

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(DossierFlowUI, [context_state: selection] ++ opts)

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["components"], surface["dataModel"]}
  end

  defp states(model), do: Enum.map(model["flow"]["steps"], &{&1["name"], &1["state"]})

  describe "the wire" do
    test "a flowProgress component, first in the page body, bound to /flow/steps", %{
      dossier: dossier
    } do
      {components, _list, _model} = surface(:admin_v1, dossier)

      assert components["flow_progress"] == %{
               "id" => "flow_progress",
               "component" => "flowProgress",
               "label" => "Dossier steps",
               "steps" => %{"@path" => "/flow/steps"}
             }

      assert ["flow_progress" | _rest] = components["root"]["children"]
    end

    test "the steps in order: done before the current one, todo after it", %{dossier: dossier} do
      {_components, _list, model} = surface(:admin_v1, dossier)

      assert model["flow"] == %{
               "steps" => [
                 %{
                   "name" => "template",
                   "label" => "Choose a template",
                   "state" => "done",
                   "stateLabel" => "Done",
                   "number" => 1
                 },
                 %{
                   "name" => "source",
                   "label" => "Choose a source",
                   "state" => "done",
                   "stateLabel" => "Done",
                   "number" => 2
                 },
                 %{
                   "name" => "details",
                   "label" => "Check details",
                   "state" => "current",
                   "stateLabel" => "Current step",
                   "number" => 3
                 },
                 %{
                   "name" => "send",
                   "label" => "Send",
                   "state" => "todo",
                   "stateLabel" => "Not started",
                   "number" => 4
                 }
               ]
             }
    end

    test "a step is skipped while its host page value is set, and loses its number", %{
      dossier: dossier
    } do
      {_components, _list, model} = surface(:admin_v1, dossier, page: %{from_source: "q-17"})

      assert states(model) == [
               {"template", "done"},
               {"source", "skipped"},
               {"details", "current"},
               {"send", "todo"}
             ]

      assert Enum.map(model["flow"]["steps"], & &1["number"]) == [1, nil, 2, 3]
      assert Enum.at(model["flow"]["steps"], 1)["stateLabel"] == "Skipped"
      refute Map.has_key?(Enum.at(model["flow"]["steps"], 1), "number")
    end

    test "an empty or false page value skips nothing", %{dossier: dossier} do
      for value <- ["", false, nil] do
        {_components, _list, model} = surface(:admin_v1, dossier, page: %{from_source: value})
        assert {"source", "done"} in states(model), inspect(value)
      end
    end

    test "a data-only refresh carries the same steps", %{dossier: dossier} do
      Application.put_env(:ash_a2ui, :catalog, :admin_v1)

      selection = %{
        "dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}
      }

      %{"updateDataModel" => %{"value" => model}} =
        AshA2ui.Info.build_data_model(DossierFlowUI,
          context_state: selection,
          page: %{from_source: "q-17"}
        )

      assert {"source", "skipped"} in states(model)
    end

    test "the words are translated: labels in the metadata domain, states in the library's", %{
      dossier: dossier
    } do
      {components, _list, model} =
        surface(:admin_v1, dossier,
          locale: "pseudo",
          gettext_fn: {AshA2ui.Test.PseudoLocale, :translate}
        )

      assert components["flow_progress"]["label"] == "⟦Dossier steps⟧"

      assert %{"label" => "⟦Check details⟧", "stateLabel" => "⟦Current step⟧"} =
               Enum.at(model["flow"]["steps"], 2)

      assert Enum.at(model["flow"]["steps"], 3)["label"] == "⟦Send⟧"
    end

    test "the basic catalog draws none", %{dossier: dossier} do
      {components, _list, _model} = surface(:basic, dossier)
      refute Map.has_key?(components, "flow_progress")
      refute Enum.any?(Map.values(components), &(&1["component"] == "flowProgress"))
    end
  end

  test "the metadata template collects the flow's words" do
    keys = Metadata.surface_messages(DossierFlowUI) |> Enum.map(&elem(&1, 1))

    for text <- ["Dossier steps", "Choose a template", "Choose a source", "Check details", "Send"] do
      assert text in keys, "#{text} is not collected"
    end
  end

  test "skipped?/2 reads the page value the step names" do
    step = %FlowProgress.Step{name: :source, skip_when_page: :from_source}

    assert FlowProgress.skipped?(step, %{"from_source" => "1"})
    refute FlowProgress.skipped?(step, %{"from_source" => ""})
    refute FlowProgress.skipped?(step, %{"from_source" => "false"})
    refute FlowProgress.skipped?(step, %{})
    refute FlowProgress.skipped?(%{step | skip_when_page: nil}, %{"from_source" => "1"})
  end

  describe "the verifier" do
    defp compile(name, body) do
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
                end

                unquote(body)
              end
            end
          end
        )
      end)
    end

    test "current must name one of the steps" do
      body =
        quote do
          flow_progress do
            current(:nowhere)
            flow_step(:one)
            flow_step(:two)
          end
        end

      assert compile("UnknownCurrent", body) =~
               ~r/current :nowhere is not one of its steps \(one of: :one, :two\)/
    end

    test "step names are unique" do
      body =
        quote do
          flow_progress do
            current(:one)
            flow_step(:one)
            flow_step(:one)
          end
        end

      assert compile("TwiceNamed", body) =~ ~r/flow_step :one is declared twice/
    end

    test "the current step cannot be skipped" do
      body =
        quote do
          flow_progress do
            current(:one)
            flow_step(:one, skip_when_page: :elsewhere)
          end
        end

      assert compile("SkippedCurrent", body) =~ ~r/is the current step and cannot be skipped/
    end

    test "a flow declares at least one step" do
      body =
        quote do
          flow_progress do
            current(:one)
          end
        end

      assert compile("NoSteps", body) =~ ~r/flow_progress declares no flow_step/
    end
  end
end
