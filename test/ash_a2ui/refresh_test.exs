defmodule AshA2ui.RefreshTest do
  @moduledoc """
  A refresh that nobody asked for writes what the server owns and leaves what a
  person holds, and the server keeps its say over the record they have open.
  """

  # Not async: the desk's records are shared.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Dynamic, Info, Refresh}
  alias AshA2ui.Test.Desk.{Item, ItemCellsUI, ItemPageUI, ItemStepsUI, ItemsUI, Person, Step}
  alias AshA2ui.Test.{Messages, Surface}

  @opts [actor: %{id: "ada"}]
  @held ~w(/form /errors /select /prompt /report /chart /export /bulk /ui)

  setup do
    on_exit(fn -> for resource <- [Item, Person, Step], do: Ets.stop(resource) end)
  end

  defp item!(attrs), do: Ash.create!(Item, attrs, authorize?: false)

  defp change!(item, attrs, action \\ :update) do
    item = Ash.get!(Item, item.id, authorize?: false)

    item
    |> Ash.Changeset.for_update(action, %{}, authorize?: false)
    |> Ash.Changeset.force_change_attributes(attrs)
    |> Ash.update!(authorize?: false)
  end

  # A surface in a person's hands: what its data model is, and what the server
  # remembers of it.
  defp open(ui, opts \\ @opts) do
    messages =
      if is_struct(ui), do: Dynamic.build_surface(ui, opts), else: Info.build_surface(ui, opts)

    held = Refresh.track(Refresh.new(), messages)
    create = Surface.create(messages)

    %{ui: ui, opts: opts, surface: create["surfaceId"], held: held}
    |> Map.merge(%{model: create["dataModel"], wrote: []})
  end

  defp call(page, name, context) do
    message = Messages.call(name, page.surface, context)

    {_outcome, answer} =
      if is_struct(page.ui),
        do: Dynamic.handle_action(page.ui, message, page.opts),
        else: ActionHandler.handle(page.ui, message, page.opts)

    %{
      page
      | held: Refresh.track(page.held, answer, message),
        model: Surface.written(answer, page.model)
    }
  end

  defp refresh(page, opts \\ []) do
    opts = Keyword.merge(page.opts, opts)

    model =
      if is_struct(page.ui),
        do: Dynamic.build_data_model(page.ui, opts),
        else: Info.build_data_model(page.ui, opts)

    {messages, held} = Refresh.messages(page.ui, [model], page.held, opts)
    Enum.each(messages, &assert_valid_agent_message/1)

    %{page | held: held, model: Surface.written(messages, page.model), wrote: paths(messages)}
  end

  defp paths(messages), do: for(%{"updateDataModel" => %{"path" => path}} <- messages, do: path)

  defp typed(page, path, value), do: put_in(page, [Access.key(:model) | path], value)

  defp held_paths(page), do: Enum.filter(page.wrote, &String.starts_with?(&1, @held))

  describe "what a person holds" do
    test "a form that creates a record is not written, and the list beside it is" do
      page = ItemsUI |> open() |> call("start_create", %{})
      page = typed(page, ["form", "title"], "Half a title")
      item!(%{title: "From somebody else"})

      page = refresh(page)
      assert held_paths(page) == []
      refute "/" in page.wrote
      assert [%{"title" => "From somebody else"}] = page.model["records"]
      assert page.model["form"]["title"] == "Half a title"
      assert page.model["ui"]["panel"]["mode"] == "create"
    end

    test "nor are the errors of a save that was refused, or the step of a form in steps" do
      page = ItemStepsUI |> open() |> call("start_create", %{})
      page = call(page, "wizard_next", %{"index" => 0, "values" => %{"title" => "Long enough"}})
      assert page.model["ui"]["wizard"]["index"] == 1
      # Refused, the form goes back to the step of the field that the server speaks of.
      page = call(page, "submit_form", %{"values" => %{"title" => "no"}})
      assert page.model["errors"] != %{}
      step = page.model["ui"]["wizard"]

      page = refresh(page)
      assert held_paths(page) == []
      assert page.model["ui"]["wizard"] == step
      assert page.model["errors"] != %{}
    end

    test "filters that are typed and not applied stay, and the results are those of the applied ones" do
      for title <- ["Alpha", "Beta"], do: item!(%{title: title})
      page = open(ItemsUI)
      page = call(page, "query", %{"query" => %{"search" => "alp"}})
      assert ["Alpha"] = Enum.map(page.model["records"], & &1["title"])
      page = typed(page, ["query", "search"], "alpha and more")
      page = typed(page, ["query", "filters", "state"], ["done"])

      item!(%{title: "Alpine"})
      page = refresh(page, query_state: %{"search" => "alp"})
      assert Enum.map(page.model["records"], & &1["title"]) == ["Alpha", "Alpine"]
      assert page.model["query"]["search"] == "alpha and more"
      assert page.model["query"]["filters"]["state"] == ["done"]
      refute "/query" in page.wrote
    end

    test "options that were searched stay narrowed to the words, and are read again" do
      for name <- ["Ann", "Bob"], do: Ash.create!(Person, %{name: name})
      page = ItemsUI |> open() |> call("start_create", %{})
      page = call(page, "option_search", %{"field" => "person_id", "search" => "an"})
      assert [%{"label" => "Ann"}] = page.model["options"]["person_id"]

      Ash.create!(Person, %{name: "Anders"})
      page = refresh(page)

      assert Enum.sort(for(o <- page.model["options"]["person_id"], do: o["label"])) ==
               ["Anders", "Ann"]
    end

    test "a dialog that is open on a record stays as it is" do
      item = item!(%{title: "Alpha", fee: "eleven quid"})
      page = ItemsUI |> open() |> call("prompt", %{"action" => "complete", "recordId" => item.id})
      page = typed(page, ["prompt", "values", "complete", "reason"], "Because")

      item!(%{title: "Aardvark"})
      page = refresh(page)
      assert held_paths(page) == []

      assert page.model["prompt"]["values"]["complete"] == %{
               "reason" => "Because",
               "fee" => "eleven quid"
             }
    end
  end

  describe "the record that is open in a form" do
    setup do
      item = item!(%{title: "Alpha", fee: "eleven quid", steps: [%{body: "First"}]})
      page = ItemsUI |> open() |> call("start_edit", %{"recordId" => item.id})
      assert page.model["form"]["fee"] == "eleven quid"
      %{item: item, page: page}
    end

    test "nothing is said of it while it is the same", %{page: page} do
      item!(%{title: "Another"})
      assert page |> refresh() |> held_paths() == []
    end

    test "what changed is beside the form, once, and not in it", %{item: item, page: page} do
      change!(item, %{title: "Omega"})
      page = refresh(page)
      assert held_paths(page) == ["/ui/panel/latest"]
      assert page.model["form"]["title"] == "Alpha"
      # The version that the save compares stays the one the form was opened with.
      assert page.model["ui"]["panel"]["latest"]["form"] == %{"title" => "Omega"}
      assert page |> refresh() |> held_paths() == []

      # Back to what it was: a form that took the change takes this one too.
      change!(item, %{title: "Alpha"})
      page = refresh(page)
      assert page.model["ui"]["panel"]["latest"]["form"] == %{"title" => "Alpha"}
    end

    test "its rows and the name of a chosen record come with it", %{item: item, page: page} do
      ann = Ash.create!(Person, %{name: "Ann"})
      change!(item, %{person_id: ann.id})
      Ash.create!(Step, %{body: "Second", item_id: item.id})

      latest = refresh(page).model["ui"]["panel"]["latest"]
      assert latest["form"]["person_id"] == ann.id
      assert latest["select"]["person_id"]["label"] == "Ann"

      assert Enum.sort(for(row <- latest["form"]["steps"], do: row["body"])) == [
               "First",
               "Second"
             ]
    end

    test "a value that may no longer be read is emptied, also where it was typed over", context do
      page = typed(context.page, ["form", "fee"], "ten and more")
      change!(context.item, %{sealed: true})
      page = refresh(page)
      assert "/form/fee" in page.wrote
      assert page.model["form"]["fee"] == nil
      refute inspect(page.model["ui"]) =~ "eleven quid"
      assert page.model["form"]["title"] == "Alpha"

      # Once: what is typed after that is the person's.
      page = page |> typed(["form", "fee"], "twenty") |> refresh()
      assert page.model["form"]["fee"] == "twenty"
    end

    test "the form closes when the record is gone, or may not be read or changed any more" do
      for {what, how} <- [
            gone: &Ash.destroy!(&1, authorize?: false),
            kept: &change!(&1, %{kept_by: "grace"}),
            closed: &change!(&1, %{closed: true})
          ] do
        item = item!(%{title: "Beta #{what}"})
        page = ItemsUI |> open() |> call("start_edit", %{"recordId" => item.id})
        page = typed(page, ["form", "title"], "Half a title")
        how.(item)

        page = refresh(page)
        assert page.model["form"]["title"] == nil, "#{what}"
        assert page.model["ui"]["panel"]["visible"] == []
        assert page.model["ui"]["intent"] == "browse"
        assert %{"kind" => "warning", "message" => message} = page.model["ui"]["feedback"]
        assert message =~ "no longer available"

        # And that is the end of it.
        assert page |> refresh() |> held_paths() == []
      end
    end

    test "it is forgotten when the form closes, and when it opens on another record", context do
      page = call(context.page, "cancel_record_task", %{})
      change!(context.item, %{title: "Omega"})
      page = refresh(page)
      assert held_paths(page) == []

      other = item!(%{title: "Beta"})
      page = call(page, "start_edit", %{"recordId" => other.id})
      refute page.model["ui"]["panel"]["latest"]
      change!(context.item, %{title: "Alpha again"})
      assert page |> refresh() |> held_paths() == []
    end

    test "a read that fails says nothing of the record" do
      assert ActionHandler.refresh_panel(ItemsUI, "edit", "no id", @opts) == :unknown
    end

    # The desk's ETS table is shared with the other tests of this module, so
    # these hold to what they wrote: one per-row write for the row they
    # changed, the whole array when the rows' ids moved.
    test "a refresh that finds one row changed writes only that row" do
      alpha = item!(%{title: "Sole Alpha"})
      page = open(ItemsUI)

      change!(alpha, %{title: "Sole Alpha II"})
      page = refresh(page)
      assert [path] = Enum.filter(page.wrote, &String.starts_with?(&1, "/records"))
      assert [index] = Regex.run(~r|^/records/(\d+)$|, path, capture: :all_but_first)
      index = String.to_integer(index)

      assert Enum.at(page.model["records"], index)["id"] == alpha.id
      assert Enum.at(page.model["records"], index)["title"] == "Sole Alpha II"
    end

    test "a refresh that finds a row added keeps the whole-array write" do
      item!(%{title: "Sole Alpha"})
      page = open(ItemsUI)

      beta = item!(%{title: "Sole Beta"})
      page = refresh(page)
      assert "/records" in page.wrote
      assert beta.id in Enum.map(page.model["records"], & &1["id"])

      # And the next refresh, the rows settled, the records are not written.
      page = refresh(page)
      refute "/records" in page.wrote
    end
  end

  test "the View panel shows the record as it is now, and closes with it" do
    item = item!(%{title: "Alpha"})
    page = ItemsUI |> open() |> call("view_record", %{"recordId" => item.id})
    change!(item, %{title: "Omega"})
    page = refresh(page)
    assert held_paths(page) == ["/ui/panel/record"]
    assert page.model["ui"]["panel"]["record"]["title"] == "Omega"

    Ash.destroy!(Ash.get!(Item, item.id, authorize?: false), authorize?: false)
    assert refresh(page).model["ui"]["panel"]["visible"] == []
  end

  describe "the record that a dialog is open on" do
    setup do
      item = item!(%{title: "Alpha", fee: "eleven quid"})
      page = ItemsUI |> open() |> call("prompt", %{"action" => "complete", "recordId" => item.id})
      %{item: item, page: typed(page, ["prompt", "values", "complete", "reason"], "Because")}
    end

    test "gone, or with the action no longer offered: the dialog is told, and emptied", context do
      for how <- [&change!(&1, %{state: :done}), &change!(&1, %{kept_by: "grace"})] do
        how.(context.item)
        page = refresh(context.page)
        assert page.model["prompt"]["values"]["complete"] == %{}

        assert %{"recordId" => id, "message" => message} =
                 page.model["prompt"]["gone"]["complete"]

        assert id == context.item.id
        assert message =~ "no longer available"
        assert page |> refresh() |> held_paths() == []
        change!(context.item, %{state: :open, kept_by: nil})
      end
    end

    test "a filled value that may no longer be read is taken out", %{item: item, page: page} do
      change!(item, %{sealed: true})
      page = refresh(page)
      assert page.model["prompt"]["values"]["complete"] == %{"reason" => "Because", "fee" => ""}
      assert page |> refresh() |> held_paths() == []
    end
  end

  test "a form about a chosen record stays with it, and closes when it is gone" do
    item = item!(%{title: "Alpha"})
    state = Info.context_state_for(ItemPageUI, %{"item" => item.id}, @opts)
    page = open(ItemPageUI, @opts ++ [context_state: state])
    assert page.model["form"]["title"] == "Alpha"
    page = typed(page, ["form", "title"], "Alpha and more")

    change!(item, %{due_on: ~D[2026-03-04]})
    page = refresh(page)
    assert held_paths(page) == ["/ui/panel/latest"]
    assert page.model["form"]["title"] == "Alpha and more"

    Ash.destroy!(Ash.get!(Item, item.id, authorize?: false), authorize?: false)
    page = refresh(page)
    assert page.model["ui"]["panel"]["visible"] == []
    assert page.model["form"]["title"] == nil
  end

  test "a surface that is composed of a spec keeps the same rule" do
    item = item!(%{title: "Alpha"})

    {:ok, surface} =
      Dynamic.resolve(
        %{
          "resource" => "Item",
          "components" => [
            %{"kind" => "table", "fields" => ["title"]},
            %{"kind" => "form", "fields" => ["title", "due_on"], "update_action" => "update"}
          ]
        },
        allowlist: Dynamic.allowlist([Item]),
        surface_id: "composed_desk"
      )

    page = surface |> open() |> call("start_edit", %{"recordId" => item.id})
    page = typed(page, ["form", "due_on"], "2026-01-01")
    change!(item, %{title: "Omega"})
    page = refresh(page)
    assert held_paths(page) == ["/ui/panel/latest"]
    assert [%{"title" => "Omega"}] = page.model["records"]

    assert page.model["form"] |> Map.take(["title", "due_on"]) == %{
             "title" => "Alpha",
             "due_on" => "2026-01-01"
           }
  end

  test "a key that the data model no longer has is removed" do
    page = open(ItemCellsUI)

    {messages, _held} =
      Refresh.messages(
        ItemCellsUI,
        [AshA2ui.Encoder.update_data_model("desk_cells", "/", %{"records" => []})],
        page.held,
        @opts
      )

    written = for %{"updateDataModel" => %{"path" => path, "value" => nil}} <- messages, do: path
    assert "/options" in written
    assert Enum.filter(written, &String.starts_with?(&1, @held)) == []
  end
end
