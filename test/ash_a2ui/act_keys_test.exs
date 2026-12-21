defmodule AshA2ui.ActKeysTest do
  @moduledoc """
  The keys of acts (`AshA2ui.Keys`, admin catalog 3.78): what is sent with the buttons, the sheet
  that is made from that, and the keys that do not compile.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Info, Keys}
  alias AshA2ui.Test.{KeyedParcelsUI, Parcel, ParcelsUI, SchemaHelper}

  @manager %{id: "m1", role: :manager}

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
  end

  defp components(ui, opts \\ []) do
    [%{"createSurface" => surface}] = Info.build_surface(ui, [actor: @manager] ++ opts)
    Map.new(surface["components"], &{&1["id"], &1})
  end

  defp keys(entries), do: for(%{"key" => key} = each <- entries, do: {each["label"], key})

  test "a key goes with its button, on the rows and in the bar" do
    components = components(KeyedParcelsUI)

    grid =
      Enum.find_value(components, fn {_id, each} -> each["component"] == "dataGrid" && each end)

    assert keys(grid["rowActions"]) == [{"Recall", "r"}, {"Rename", "n"}]
    assert keys(components["pinned_acts"]["actions"]) == [{"Release", "v"}, {"Its page", "p"}]
  end

  test "the sheet has the keys that were sent, with the labels of their buttons, and the page names it" do
    components = components(KeyedParcelsUI)
    sheet = components["shortcuts"]

    assert components["root"]["shortcuts"] == "shortcuts"
    refute "shortcuts" in components["root"]["children"]

    assert sheet["groups"] == [
             %{
               "label" => "On the row that has the focus",
               "keys" => [
                 %{"key" => "r", "label" => "Recall"},
                 %{"key" => "n", "label" => "Rename"}
               ]
             },
             %{
               "label" => "On the chosen record",
               "keys" => [
                 %{"key" => "v", "label" => "Release"},
                 %{"key" => "p", "label" => "Its page"}
               ]
             }
           ]
  end

  test "a surface that is read and not acted on has the keys of its links alone" do
    sheet = components(KeyedParcelsUI, as_of: ~U[2026-01-01 00:00:00Z])["shortcuts"]
    assert [%{"keys" => [%{"key" => "p"}]}] = sheet["groups"]
  end

  test "a surface without a key has no sheet and the buttons that it had" do
    components = components(ParcelsUI)
    refute is_map_key(components, "shortcuts")
    refute is_map_key(components["root"], "shortcuts")
    refute inspect(components) =~ ~s("key" =>)
  end

  test "what is sent is valid in the catalog" do
    SchemaHelper.assert_valid_agent_messages(
      Info.build_surface(KeyedParcelsUI, actor: @manager),
      catalogs: SchemaHelper.admin_catalogs()
    )
  end

  test "the basic catalog has no keys" do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :basic)
    components = components(KeyedParcelsUI)
    refute is_map_key(components, "shortcuts")
    refute Enum.any?(components, fn {_id, each} -> is_map_key(each, "key") end)
  end

  test "an import says that a composed surface has no keys" do
    {:ok, _spec, rejections} = Importer.import(KeyedParcelsUI)
    assert inspect(rejections) =~ "key"
  end

  describe "a key that something else needs does not compile, and says what does:" do
    for {key, why} <- [
          {"a", "is the library's: it opens the menu"},
          {"V", "needs Shift"},
          {"ctrl+k", "has a modifier"},
          {"alt-v", "has a modifier"},
          {"shift", "has a modifier"},
          {"Enter", "presses a button"},
          {" ", "presses a button"},
          {"esc", "closes a dialog"},
          {"Tab", "moves the focus"},
          {"ArrowDown", "moves between rows"},
          {"PageUp", "is the browser's"},
          {"F5", "is the browser's"},
          {"/", "is no letter"},
          {"?", "the list of keys use"},
          {"1", "is no letter"},
          {"é", "is no letter"},
          {"vv", "is no letter"},
          {"v\n", "is no letter"}
        ] do
      test inspect(key) do
        assert Keys.problem(unquote(key)) =~ unquote(why)
        assert compile(row: unquote(key)) =~ unquote(why)
        assert compile(act: unquote(key)) =~ unquote(why)
      end
    end
  end

  test "every other letter is free" do
    for <<letter <- "bcdefghijklmnopqrstuvwxyz">>, do: refute(Keys.problem(<<letter>>))
    assert compile(row: "v", act: "b") == ""
  end

  describe "two acts with one key do not compile:" do
    test "a row's and a pinned one" do
      assert compile(row: "v", act: "v") =~
               ~s(the key of action :recall is "v", and so is that of act :release of pinned_acts)
    end

    test "two of the rows" do
      assert compile(row: "v", other: "v") =~ ~s(is "v", and so is that of action :rename)
    end
  end

  test "a key of an action that no row offers does not compile" do
    assert compile(row: "v", row_actions: [:rename]) =~
             "would do nothing, because no table offers it"
  end

  defp compile(opts) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")
    key = fn at -> if value = opts[at], do: quote(do: key(unquote(value))) end

    Warnings.capture(fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(Parcel)

              context :parcel do
                resource unquote(Parcel)
                option_label :name
              end

              pinned_acts do
                context :parcel
                label :name

                act :release do
                  run :release
                  unquote(key.(:act))
                end
              end

              component :table do
                fields [:name]
                row_actions unquote(Keyword.get(opts, :row_actions, [:recall, :rename]))
              end

              action :recall do
                label "Recall"
                unquote(key.(:row))
              end

              action :rename do
                label "Rename"
                unquote(key.(:other))
              end
            end
          end
        end
      )
    end)
  rescue
    error -> Exception.message(error)
  end
end
