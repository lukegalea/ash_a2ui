defmodule AshA2ui.DescriptionTest do
  @moduledoc """
  Admin catalog 3.34: a surface's `description`, one line under the page's
  title. The entityPage carries it as `description`: the translated text,
  or a `formatString` call that fills its placeholders from the host page's
  values and the context's record, which is read for them.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Description
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{Dossier, DossierDescribedPageUI, DossierDescribedUI, SchemaHelper}

  doctest AshA2ui.Description

  setup do
    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(Dossier)
    end)

    dossier = Ash.create!(Dossier, %{name: "Harbour lease", owner: "Ana"}, authorize?: false)
    %{dossier: dossier}
  end

  defp surface(catalog, dossier, opts \\ []) do
    {ui, opts} = Keyword.pop(opts, :ui, DossierDescribedUI)
    Application.put_env(:ash_a2ui, :catalog, catalog)

    selection = %{"dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}}

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui, [context_state: selection] ++ opts)

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  describe "the wire" do
    test "a bound description is a formatString call over the paths it reads", %{
      dossier: dossier
    } do
      {components, _model} = surface(:admin_v1, dossier)

      assert components["root"]["description"] == %{
               "@call" => "formatString",
               "catalogId" => "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json",
               "args" => %{"value" => "Dossiers of ${/detail/dossier/owner} in ${/page/group}."}
             }

      # The eyebrow is still there, over the title.
      assert components["root"]["eyebrow"] == %{"@path" => "/flow/eyebrow"}
    end

    test "the values it reads are in the data model", %{dossier: dossier} do
      {_components, model} = surface(:admin_v1, dossier, page: %{group: "Harbour"})

      assert model["page"] == %{"group" => "Harbour"}
      assert model["detail"]["dossier"]["owner"] == "Ana"

      # With no page values the key is still there, for the line to read.
      {_components, model} = surface(:admin_v1, dossier)
      assert model["page"] == %{}
    end

    test "a description with nothing bound is its text", %{dossier: dossier} do
      {components, _model} = surface(:admin_v1, dossier, ui: DossierDescribedPageUI)

      assert components["root"]["description"] == "Only the dossiers your team can open."
      assert components["root"]["header"]["title"] == "name"
    end

    test "a surface without one carries none", %{dossier: dossier} do
      {components, _model} = surface(:admin_v1, dossier, ui: AshA2ui.Test.DossierFlowTopBarUI)
      refute Map.has_key?(components["root"], "description")
    end

    test "the words are translated, the placeholders kept for the client", %{dossier: dossier} do
      {components, _model} =
        surface(:admin_v1, dossier,
          locale: "pseudo",
          gettext_fn: {AshA2ui.Test.PseudoLocale, :translate}
        )

      assert components["root"]["description"]["args"]["value"] ==
               "⟦Dossiers of ${/detail/dossier/owner} in ${/page/group}.⟧"
    end

    test "the basic catalog draws none", %{dossier: dossier} do
      {components, _model} = surface(:basic, dossier)
      refute Enum.any?(Map.values(components), &Map.has_key?(&1, "description"))
    end
  end

  test "the metadata template collects the text with its placeholders" do
    keys = Metadata.surface_messages(DossierDescribedUI) |> Enum.map(&elem(&1, 1))
    assert "Dossiers of %{owner} in %{group}." in keys

    keys = Metadata.surface_messages(DossierDescribedPageUI) |> Enum.map(&elem(&1, 1))
    assert "Only the dossiers your team can open." in keys
  end

  describe "wire/1" do
    test "a literal ${ is escaped, an unknown %{name} left as it is" do
      description = %Description{
        text: "Costs ${x} for %{who}, not %{other}.",
        bind: [who: {:page, :who}]
      }

      assert Description.wire(description)["args"]["value"] ==
               "Costs \\${x} for ${/page/who}, not %{other}."
    end

    test "path names are JSON Pointer tokens" do
      assert Description.path({:page, :"a/b~c"}) == "/page/a~1b~0c"
    end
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

                context :dossier do
                  resource AshA2ui.Test.Dossier
                  picker false
                end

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

    test "every placeholder has a source" do
      body = quote(do: description("Records of %{owner}."))

      assert compile("Unbound", body) =~
               ~r/description placeholder %\{owner\} has no source; add owner: to its bind/
    end

    test "every source has a placeholder" do
      body = quote(do: description("All records.", bind: [owner: {:page, :owner}]))

      assert compile("Unused", body) =~
               ~r/description bind owner is not a placeholder of its text/
    end

    test "a source is a page value or a context's field" do
      body = quote(do: description("Records of %{owner}.", bind: [owner: :owner]))

      assert compile("BadSource", body) =~
               ~r/description bind :owner is :owner; give it \{:page, key\} or \{:context, context, field\}/
    end

    test "a context source reads a declared context" do
      body =
        quote(
          do: description("Records of %{owner}.", bind: [owner: {:context, :nowhere, :owner}])
        )

      assert compile("UnknownContext", body) =~ ~r/reads undeclared context :nowhere/
    end

    test "a context source reads a public field of the context's resource" do
      body =
        quote(do: description("Records of %{owner}.", bind: [owner: {:context, :dossier, :nope}]))

      assert compile("UnknownField", body) =~
               ~r/:nope is not a public attribute, calculation or aggregate of AshA2ui.Test.Dossier/
    end

    test "a surface declares one" do
      body =
        quote do
          description("One.")
          description("Two.")
        end

      assert compile("Twice", body) =~ ~r/description is declared more than once/
    end
  end
end
