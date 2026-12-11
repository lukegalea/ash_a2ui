defmodule AshA2ui.AlertMessageLinkTest do
  @moduledoc """
  Admin catalog 3.42: a link inside an alert's message. The declared text's
  `%{link}` placeholder is the alert's `message_link`, whose words and
  address are fields of the record. The text is translated as one pattern
  with the placeholder kept, then split: the alertBanner carries
  `messageLink` `{before, label, href, newTab?, after}`, and the alert's own
  `link_href`/`link_label` link is unchanged.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Alert
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{Dossier, DossierMessageLinkUI, SchemaHelper}

  doctest AshA2ui.Alert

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

  # A translation that moves the link to the front of the sentence.
  def translate("Filled in from the %{link} dossier.", bindings, "fr"),
    do: AshA2ui.L10n.interpolate("Le dossier %{link} a rempli ces valeurs.", bindings)

  def translate(_msgid, _bindings, _locale), do: nil

  defp surface(catalog, dossier, opts \\ []) do
    Application.put_env(:ash_a2ui, :catalog, catalog)
    selection = %{"dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}}

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(DossierMessageLinkUI, [context_state: selection] ++ opts)

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  describe "admin catalog" do
    test "the alertBanner carries the message as parts, the link bound to the record",
         %{dossier: dossier} do
      {components, model} = surface(:admin_v1, dossier)

      assert components["detail_filled"] == %{
               "id" => "detail_filled",
               "component" => "alertBanner",
               "variant" => "ai",
               "layout" => "inline",
               "title" => "These values were filled in for you",
               "messageLink" => %{
                 "before" => "Filled in from the ",
                 "label" => %{"@path" => "/detail/dossier/name"},
                 "href" => %{"@path" => "/detail/dossier/file_url"},
                 "newTab" => true,
                 "after" => " dossier."
               },
               # The alert's own link is unchanged.
               "linkHref" => %{"@path" => "/detail/dossier/file_url"},
               "linkLabel" => %{"@path" => "/detail/dossier/owner"}
             }

      record = model["detail"]["dossier"]
      assert record["name"] == "Harbour lease"
      assert record["file_url"] == "/files/7"
    end

    test "a declared text with no link is the message itself", %{dossier: dossier} do
      {components, _model} = surface(:admin_v1, dossier)

      assert components["detail_plain"]["message"] == "Check the values before you go on."
      refute Map.has_key?(components["detail_plain"], "messageLink")
    end

    test "the text is translated as a pattern, the link placed where the translation puts it",
         %{dossier: dossier} do
      {components, _model} =
        surface(:admin_v1, dossier, locale: "fr", gettext_fn: {__MODULE__, :translate})

      link = components["detail_filled"]["messageLink"]
      assert link["before"] == "Le dossier "
      assert link["after"] == " a rempli ces valeurs."
    end

    test "a translation that lost the placeholder keeps its words before the link" do
      assert Alert.split("Filled in from a dossier.") == {"Filled in from a dossier.", ""}
    end
  end

  test "the basic catalog draws the link's words in the sentence, unlinked", %{dossier: dossier} do
    {components, _model} = surface(:basic, dossier)

    assert components["detail_filled_message"]["text"] == %{
             "@call" => "formatString",
             "args" => %{"value" => "Filled in from the ${/detail/dossier/name} dossier."}
           }

    assert components["detail_plain_message"]["text"] == "Check the values before you go on."
  end

  test "the metadata template collects the text with its placeholder" do
    keys = DossierMessageLinkUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))
    assert "Filled in from the %{link} dossier." in keys
    assert "Check the values before you go on." in keys
  end

  test "the record reads the link's fields" do
    view = AshA2ui.ResolvedView.resolve(DossierMessageLinkUI)
    alert = Enum.find(view.details, &(&1.name == :filled)).component.alert
    assert Alert.fields(alert) == [:file_url, :owner, :name]
  end

  describe "compile-time checks" do
    defp compile(name, alert) do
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

                component :detail, :notice do
                  context :dossier
                  unquote(alert)
                end
              end
            end
          end
        )
      end)
    end

    test "a message_link needs a message text" do
      alert =
        quote do
          alert do
            message :notes

            message_link do
              label :name
              href :file_url
            end
          end
        end

      assert compile("FieldMessage", alert) =~
               ~r/declare `message` as a string naming `%\{link\}`/
    end

    test "the text names the placeholder exactly once" do
      alert =
        quote do
          alert do
            message "From %{link} and %{link}."

            message_link do
              label :name
              href :file_url
            end
          end
        end

      assert compile("Twice", alert) =~ ~r/exactly once/

      alert =
        quote do
          alert do
            message "From the file."

            message_link do
              label :name
              href :file_url
            end
          end
        end

      assert compile("Never", alert) =~ ~r/exactly once/
    end

    test "a text naming the placeholder declares the link" do
      alert = quote(do: alert(message: "From %{link}."))
      assert compile("NoLink", alert) =~ ~r/declare its `message_link`/
    end

    test "the link's fields are public fields of the context's resource" do
      alert =
        quote do
          alert do
            message "From %{link}."

            message_link do
              label :nope
              href :file_url
            end
          end
        end

      assert compile("UnknownLabel", alert) =~ ~r/:nope is not a public attribute/
    end
  end
end
