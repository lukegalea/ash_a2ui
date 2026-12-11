defmodule AshA2ui.ColumnTagTest do
  @moduledoc """
  A column's status `tag` (admin catalog 3.38): another field's value drawn
  as a tag after the column's text, its words and colour chosen per value.
  """

  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{ColumnTask, SchemaHelper, TaggedTasksUI}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(ColumnTask)
    end)

    :ok
  end

  defp surface do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(TaggedTasksUI, authorize?: false)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  test "the column carries the tag's bindings, and its field is folded into it" do
    {components, _data} = surface()

    assert components["data_grid"]["columns"] == [
             %{
               "label" => "Title",
               "path" => "title",
               "tag" => %{"path" => "_tag_title", "tonePath" => "_tag_tone_title"}
             }
           ]
  end

  test "each row carries the tag's words and tone, picked by its value" do
    for {title, priority} <- [
          {"Roof", :high},
          {"Filters", :low},
          {"Paint", :normal},
          {"Gutters", nil}
        ],
        do: Ash.create!(ColumnTask, %{title: title, priority: priority}, authorize?: false)

    {_components, data} = surface()
    rows = Map.new(data["records"], &{&1["title"], {&1["_tag_title"], &1["_tag_tone_title"]}})

    # the declared label, else the humanized value; no tone entry is neutral
    assert rows["Roof"] == {"Urgent", "danger"}
    assert rows["Filters"] == {"Low", "success"}
    assert rows["Paint"] == {"Normal", "neutral"}
    # no value, no tag
    assert rows["Gutters"] == {"", "neutral"}
  end

  test "a column without tag_tones binds no tone" do
    column = %AshA2ui.Column{name: :title, tag: :priority}

    assert AshA2ui.Column.row_data([column], %{title: "a", priority: "high"}) ==
             %{"_tag_title" => "High", "_tag_tone_title" => "neutral"}

    assert :priority in AshA2ui.Column.source_fields(column)
  end

  test "the tag's words are collected for translation" do
    texts = TaggedTasksUI |> Metadata.surface_messages() |> Enum.map(&elem(&1, 1))

    assert "Urgent" in texts
    # a value given a colour but no label is translated by its humanized name
    assert "Low" in texts
  end

  describe "compile-time checks" do
    defp define(body) do
      name = Module.concat(__MODULE__, "Bad#{System.unique_integer([:positive])}")

      capture_io(:stderr, fn ->
        Code.eval_quoted(
          quote do
            defmodule unquote(name) do
              @moduledoc false
              use AshA2ui.Standalone

              a2ui do
                for_resource AshA2ui.Test.ColumnTask

                component :table do
                  fields [:title, :priority, :status]
                  unquote(body)
                end
              end
            end
          end
        )
      end)
    end

    test "tag options need a tag field" do
      assert define(
               quote do
                 column :title do
                   tag_tones high: :danger
                 end
               end
             ) =~ "tag_labels or tag_tones without a tag field"
    end

    test "tones come from the badge tone vocabulary" do
      assert define(
               quote do
                 column :title do
                   tag :priority
                   tag_tones high: :red
                 end
               end
             ) =~ ~r/tag_tones for :high must be one of/
    end

    test "the tag's field cannot also be a column of its own" do
      assert define(
               quote do
                 column :title do
                   tag :status
                 end

                 column :status do
                 end
               end
             ) =~ "reads from :status, which is a column of its own"
    end
  end
end
