defmodule AshA2ui.DescriptionByPageTest do
  @moduledoc """
  Admin catalog 3.45: a surface's `description` picked by a host page value
  (`text_page` and `texts`). The entityPage carries the default as
  `description`, and `descriptionPagePath` and `descriptions` for the
  client to pick from.
  """

  # Not async: capture_io(:stderr) captures a global device, and the catalog
  # is application config.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{DossierDescribedByPageUI, DossierDescribedUI, SchemaHelper}

  setup do
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, :basic) end)
  end

  defp root(ui, opts \\ []) do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] = AshA2ui.Info.build_surface(ui, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

    {Enum.find(surface["components"], &(&1["id"] == "root")), surface["dataModel"]}
  end

  test "the default and a text per page value, each shaped like description" do
    {root, model} = root(DossierDescribedByPageUI)

    assert root["description"] == "Check the details, then continue."
    assert root["descriptionPagePath"] == "/page/start"

    assert [blank, copy] = root["descriptions"]

    assert blank == %{
             "value" => "blank",
             "text" => "Fill in the details yourself, then continue."
           }

    assert copy["value"] == "copy"

    assert %{"@call" => "formatString", "args" => %{"value" => value}} = copy["text"]
    assert value == "Check the details copied from ${/page/group}."

    # The page values are always carried, empty without any from the host.
    assert model["page"] == %{}
  end

  test "the host's page values ride along" do
    {_root, model} = root(DossierDescribedByPageUI, page: %{start: "blank"})
    assert model["page"] == %{"start" => "blank"}
  end

  test "every text is translated with its placeholders kept" do
    {root, _model} =
      root(DossierDescribedByPageUI,
        locale: "pseudo",
        gettext_fn: {AshA2ui.Test.PseudoLocale, :translate}
      )

    assert root["description"] == "⟦Check the details, then continue.⟧"

    assert Enum.map(root["descriptions"], & &1["text"]) == [
             "⟦Fill in the details yourself, then continue.⟧",
             %{
               "@call" => "formatString",
               "catalogId" => "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json",
               "args" => %{"value" => "⟦Check the details copied from ${/page/group}.⟧"}
             }
           ]
  end

  test "without text_page, nothing changes on the wire" do
    {root, _model} = root(DossierDescribedUI)
    refute Map.has_key?(root, "descriptionPagePath")
    refute Map.has_key?(root, "descriptions")
  end

  test "the metadata template collects every text" do
    keys = Metadata.surface_messages(DossierDescribedByPageUI) |> Enum.map(&elem(&1, 1))

    for text <- [
          "Check the details, then continue.",
          "Fill in the details yourself, then continue.",
          "Check the details copied from %{group}."
        ] do
      assert text in keys, "#{text} is not collected"
    end
  end

  describe "the verifier" do
    defp compile(name, description) do
      capture_io(:stderr, fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(Module.concat(__MODULE__, name)) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.Dossier
                unquote(description)

                component :table do
                  fields [:name]
                end
              end
            end
          end
        )
      end)
    end

    test "texts need text_page" do
      body = quote(do: description("Default.", texts: [blank: "Blank."]))
      assert compile("NoPage", body) =~ ~r/description texts need text_page/
    end

    test "text_page needs texts" do
      body = quote(do: description("Default.", text_page: :start))
      assert compile("NoTexts", body) =~ ~r/description text_page needs texts/
    end

    test "a placeholder of any text needs a source" do
      body =
        quote(do: description("Default.", text_page: :start, texts: [copy: "From %{group}."]))

      assert compile("Unbound", body) =~ ~r/description placeholder %\{group\} has no source/
    end

    test "a source used by one of the texts is used" do
      body =
        quote do
          description("Default.",
            bind: [group: {:page, :group}],
            text_page: :start,
            texts: [copy: "From %{group}.", again: "Again from %{group}."]
          )
        end

      assert compile("UsedByAVariant", body) == ""
    end

    test "a text is a string" do
      body = quote(do: description("Default.", text_page: :start, texts: [blank: :blank]))

      assert compile("NotAString", body) =~
               ~r/description texts :blank is :blank; give it a string/
    end
  end
end
