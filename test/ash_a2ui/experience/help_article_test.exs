defmodule AshA2ui.Experience.HelpArticleTest do
  @moduledoc """
  The admin catalog's `helpArticle` (3.21) as its definition validates it: the
  en and fr fixtures (`test/fixtures/help_article`) are valid, alone and in an
  admin surface's `createSurface`, and every malformed article is refused,
  never drawn as a pass: a figure without alt text, a step without a number,
  a note of an unknown kind, and the rest of what the definition requires.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.SchemaHelper

  @catalog "priv/a2ui/admin_v1/catalog.json" |> File.read!() |> Jason.decode!()

  defp fixture(locale),
    do: "test/fixtures/help_article/#{locale}.json" |> File.read!() |> Jason.decode!()

  defp validate(article),
    do: SchemaHelper.validate_catalog_component(@catalog, "helpArticle", article)

  for locale <- ~w(en fr) do
    test "the #{locale} fixture is a valid helpArticle" do
      assert validate(fixture(unquote(locale))) == :ok
    end

    test "the #{locale} fixture is a valid admin surface" do
      message = %{
        "version" => "1.0",
        "createSurface" => %{
          "surfaceId" => "guide",
          "catalogId" => @catalog["catalogId"],
          "components" => [fixture(unquote(locale))],
          "dataModel" => %{"page" => %{"surface" => "projects"}}
        }
      }

      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    end
  end

  test "the smallest article is a title and one numbered step" do
    article = %{
      "component" => "helpArticle",
      "title" => "Archive a project",
      "steps" => [%{"number" => 1, "text" => [[%{"text" => "Press Archive."}]]}]
    }

    assert validate(article) == :ok
  end

  # Each case: what is wrong, and the change to the en fixture that makes it so.
  @refused [
    {"a figure without alt text", [:figure], {:delete, "alt"}},
    {"a figure whose alt text is blank", [:figure], {:put, "alt", "  "}},
    {"a figure with no width", [:figure], {:delete, "width"}},
    {"a figure with a zero height", [:figure], {:put, "height", 0}},
    {"a figure with no src", [:figure], {:delete, "src"}},
    {"a figure with a key it does not know", [:figure], {:put, "decorative", true}},
    {"a step without a number", [:step], {:delete, "number"}},
    {"a step numbered zero", [:step], {:put, "number", 0}},
    {"a step numbered with a string", [:step], {:put, "number", "1"}},
    {"a step without text", [:step], {:delete, "text"}},
    {"a step with no paragraphs", [:step], {:put, "text", []}},
    {"a step with an empty paragraph", [:step], {:put, "text", [[]]}},
    {"a run without text", [:run], {:delete, "text"}},
    {"a run with an empty text", [:run], {:put, "text", ""}},
    {"a note of an unknown kind", [:note], {:put, "kind", "danger"}},
    {"a note without a kind", [:note], {:delete, "kind"}},
    {"a note without text", [:note], {:delete, "text"}},
    {"an article without a title", [], {:delete, "title"}},
    {"an article with a blank title", [], {:put, "title", " "}},
    {"an article without steps", [], {:delete, "steps"}},
    {"an article with no steps", [], {:put, "steps", []}},
    {"a showMe without an action", [:show_me], {:delete, "action"}},
    {"a showMe without a label", [:show_me], {:delete, "label"}},
    {"a showMe action without a name", [:show_me_action], {:delete, "name"}}
  ]

  for {what, at, change} <- @refused do
    test "#{what} is refused" do
      article =
        fixture("en") |> update(unquote(at), &apply_change(&1, unquote(Macro.escape(change))))

      assert {:error, [_ | _]} = validate(article)
    end
  end

  defp apply_change(node, {:delete, key}), do: Map.delete(node, key)
  defp apply_change(node, {:put, key, value}), do: Map.put(node, key, value)

  # The node the change applies to: the article, the first step, its first run,
  # the first figure, the second step's first note, showMe or its action.
  defp update(article, [], change), do: change.(article)

  defp update(article, [:step], change),
    do: update_in(article, ["steps", Access.at(0)], change)

  defp update(article, [:run], change),
    do: update_in(article, ["steps", Access.at(0), "text", Access.at(0), Access.at(0)], change)

  defp update(article, [:figure], change),
    do: update_in(article, ["steps", Access.at(0), "figures", Access.at(0)], change)

  defp update(article, [:note], change),
    do: update_in(article, ["steps", Access.at(1), "notes", Access.at(0)], change)

  defp update(article, [:show_me], change), do: update_in(article, ["showMe"], change)

  defp update(article, [:show_me_action], change),
    do: update_in(article, ["showMe", "action"], change)
end
