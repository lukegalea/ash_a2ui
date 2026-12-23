defmodule AshA2ui.Bulk.GroupedBulkTest do
  @moduledoc """
  A list grouped by its own rows (`sections ... from_rows? true`) and a bulk
  action that asks once for the whole run (`prompt_fields` on a bulk action):
  the groups are the distinct values the table's read returns as the actor,
  each headed by its total; a group's Select page and bulk run stay inside
  it; one note is recorded on every selected record; a record the actor's
  policies forbid is refused and reported while the rest proceed.
  """

  # Shared ETS fixtures.
  use ExUnit.Case, async: false

  import AshA2ui.Test.SchemaHelper
  import AshA2ui.Test.BulkHelpers

  alias AshA2ui.ActionHandler
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{GroupedBulkTasksUI, Messages}

  setup do
    reset!()
    :ok
  end

  defp call(name, context) do
    ActionHandler.handle(
      GroupedBulkTasksUI,
      Messages.call(name, "grouped_bulk_tasks", context, source: "bulk_toolbar"),
      actor: actor()
    )
  end

  defp surface do
    [%{"createSurface" => %{"components" => components, "dataModel" => data}} = create] =
      AshA2ui.Info.build_surface(GroupedBulkTasksUI, actor: actor())

    assert_valid_agent_message(create)
    {Map.new(components, &{&1["id"], &1}), data}
  end

  defp root_children(components), do: components["root"]["children"]

  describe "groups over the table's own rows" do
    test "are the distinct values the read returns, ascending, each with its total" do
      for _ <- 1..3, do: task!("brief", %{kind: "Morning brief"})
      for _ <- 1..2, do: task!("review", %{kind: "Steward decision"})
      task!("one-off", %{kind: "Approve expense"})
      # not in the read (archived), not readable (secret), in no group (nil)
      task!("old", %{kind: "Archived kind", archived: true})
      task!("hidden", %{kind: "Hidden kind", secret: true})
      task!("loose")

      {components, data} = surface()

      assert data["_lane_total_work_Approve_expense"] == "1"
      assert data["_lane_total_work_Morning_brief"] == "3"
      assert data["_lane_total_work_Steward_decision"] == "2"
      refute Map.has_key?(data["records"], "work_Archived_kind")
      refute Map.has_key?(data["records"], "work_Hidden_kind")

      assert data["records"] |> Map.keys() |> Enum.sort() ==
               ["work_Approve_expense", "work_Morning_brief", "work_Steward_decision"]

      assert length(data["records"]["work_Morning_brief"]) == 3
      assert Enum.all?(data["records"]["work_Morning_brief"], &(&1["_selected"] == false))

      # each group is headed by a Row: its heading (the value) and its total
      headers = Enum.filter(root_children(components), &String.starts_with?(&1, "group_"))

      assert headers == [
               "group_work_Approve_expense_header",
               "group_work_Morning_brief_header",
               "group_work_Steward_decision_header"
             ]

      assert components["group_work_Morning_brief_header"]["children"] ==
               ["table_heading_work_Morning_brief", "group_work_Morning_brief_total"]

      assert components["group_work_Morning_brief_total"]["text"] ==
               %{"@path" => "/_lane_total_work_Morning_brief"}

      assert components["table_heading_work_Morning_brief"]["text"] =~ "Morning brief"

      # every group keeps its select control (select_context) and its toolbar
      assert components["bulk_work_Morning_brief_toolbar"]
      assert Enum.any?(Map.keys(components), &(&1 =~ ~r/^row_context_work_Morning_brief/))
    end

    test "values that sanitize alike keep distinct groups" do
      task!("a", %{kind: "Weekly-review"})
      task!("b", %{kind: "Weekly review"})

      {_components, data} = surface()

      assert data["records"] |> Map.keys() |> Enum.sort() ==
               ["work_Weekly_review", "work_Weekly_review_2"]

      assert data["_lane_total_work_Weekly_review"] == "1"
      assert data["_lane_total_work_Weekly_review_2"] == "1"
    end

    test "select page and a bulk run stay inside their group, and its total follows" do
      briefs = for title <- ["b1", "b2", "b3"], do: task!(title, %{kind: "Morning brief"})
      [review] = for title <- ["r1"], do: task!(title, %{kind: "Steward decision"})

      assert {:ok, selected} =
               call("bulk_select", %{
                 "component" => "work_Morning_brief",
                 "selected" => true,
                 "records" => []
               })

      marked = value_at(selected, "/records/work_Morning_brief")
      assert length(marked) == 3
      assert Enum.all?(marked, & &1["_selected"])

      # a forged row from another group is refused, never approved
      rows = rows(briefs ++ [review], briefs ++ [review])

      assert {:ok, messages} =
               call("bulk_invoke", %{
                 "action" => "approve",
                 "component" => "work_Morning_brief",
                 "records" => rows
               })

      Enum.each(messages, &assert_valid_agent_message/1)
      assert Enum.map(briefs, &reload!(&1).status) == [:approved, :approved, :approved]
      assert reload!(review).status == :open

      assert value_at(messages, "/bulk/work_Morning_brief/result")["refused"] == 1
      # the active read still returns approved tasks: the total is unchanged
      assert value_at(messages, "/_lane_total_work_Morning_brief") == "3"
    end
  end

  describe "the extracted catalog" do
    test "walks a grouped table's columns, actions and prompts, and no group heading" do
      task!("b1", %{kind: "Morning brief"})
      messages = Metadata.surface_messages(GroupedBulkTasksUI)

      assert {nil, "Remark"} in messages
      assert {nil, "Add a note to every selected task"} in messages
      assert {nil, "Note"} in messages
      refute Enum.any?(messages, &match?({_context, "Morning brief"}, &1))
    end
  end

  describe "a group whose rows are all gone" do
    test "a bulk event naming it empties it on the page, not an unknown-table error" do
      [brief] = for title <- ["b1"], do: task!(title, %{kind: "Morning brief"})
      task!("r1", %{kind: "Steward decision"})

      # The brief leaves the read (archived), so its group no longer expands.
      Ash.update!(brief, %{archived: true}, authorize?: false)

      for {name, context} <- [
            {"bulk_select", %{"selected" => true, "records" => []}},
            {"bulk_invoke", %{"action" => "approve", "records" => rows([brief], [brief])}}
          ] do
        assert {:ok, messages} =
                 call(name, Map.put(context, "component", "work_Morning_brief"))

        Enum.each(messages, &assert_valid_agent_message/1)
        assert value_at(messages, "/records/work_Morning_brief") == []
        assert value_at(messages, "/_lane_total_work_Morning_brief") == "0"
        assert Messages.feedback(messages)["message"] == "Nothing is left in this group."
      end

      assert reload!(brief).status == :open

      # A name that is no group of a grouped table is still unknown.
      assert {:error, messages} =
               call("bulk_select", %{"component" => "elsewhere", "selected" => true})

      assert Messages.feedback(messages)["message"] =~ "Unknown bulk table"
    end
  end

  describe "a bulk action with prompt_fields" do
    test "renders one prompt Modal on the toolbar, opened empty and confirmed with the selection" do
      task!("b1", %{kind: "Morning brief"})

      {components, _data} = surface()
      base = "bulk_work_Morning_brief_action_remark"

      toolbar = components["bulk_work_Morning_brief_toolbar"]["children"]
      assert "#{base}_modal" in toolbar
      refute "#{base}_button" in toolbar

      assert components["#{base}_modal"]["trigger"] == "#{base}_button"
      trigger = components["#{base}_button"]["action"]["functionCall"]["args"]
      assert trigger["name"] == "prompt"

      assert trigger["context"] == %{
               "action" => "remark",
               "component" => "work_Morning_brief",
               "bulk" => true
             }

      assert components["#{base}_prompt_input_note"]["value"] == %{
               "@path" => "/prompt/values/remark/note"
             }

      confirm = components["#{base}_confirm_button"]["action"]["functionCall"]["args"]
      assert confirm["name"] == "bulk_invoke"
      assert confirm["context"]["action"] == "remark"
      assert confirm["context"]["values"] == %{"@path" => "/prompt/values/remark"}

      assert confirm["context"]["records"] == %{
               "@path" => "/records/work_Morning_brief"
             }

      # the prompt opens empty: nothing is pre-filled from any one row
      assert {:ok, opened} =
               call("prompt", %{
                 "action" => "remark",
                 "component" => "work_Morning_brief",
                 "bulk" => true
               })

      assert value_at(opened, "/prompt/values/remark") == %{"note" => ""}
      assert value_at(opened, "/errors") == %{}
    end

    test "records the one note on every selected record; a forbidden one is refused and reported" do
      [a, b, c] = for title <- ["b1", "b2", "b3"], do: task!(title, %{kind: "Morning brief"})
      locked = task!("b4", %{kind: "Morning brief", score: -1})
      tasks = [a, b, c, locked]

      assert {:ok, messages} =
               call("bulk_invoke", %{
                 "action" => "remark",
                 "component" => "work_Morning_brief",
                 "records" => rows(tasks, tasks),
                 "values" => %{"note" => "Cleared the backlog"}
               })

      Enum.each(messages, &assert_valid_agent_message/1)

      assert Enum.map([a, b, c], &reload!(&1).note) ==
               ["Cleared the backlog", "Cleared the backlog", "Cleared the backlog"]

      assert reload!(locked).note == nil

      result = value_at(messages, "/bulk/work_Morning_brief/result")
      assert %{"ok" => 3, "refused" => 1, "failed" => 0, "skipped" => 0} = result
      assert [%{"id" => id, "message" => message}] = result["errors"]
      assert id == locked.id
      assert message =~ "not authorized"

      feedback = Messages.feedback(messages)
      assert feedback["kind"] == "warning"
      assert feedback["message"] == "Remark: 3 of 4 selected records done; 1 refused."
    end

    test "only values for the prompt's fields reach the action" do
      task = task!("b1", %{kind: "Morning brief"})

      assert {:ok, _messages} =
               call("bulk_invoke", %{
                 "action" => "remark",
                 "component" => "work_Morning_brief",
                 "records" => rows([task], [task]),
                 "values" => %{"note" => "ok", "title" => "renamed"}
               })

      assert reload!(task).note == "ok"
      assert reload!(task).title == "b1"
    end

    test "a bulk prompt names a bulk action that prompts" do
      task!("b1", %{kind: "Morning brief"})

      assert {:error, messages} =
               call("prompt", %{
                 "action" => "flag",
                 "component" => "work_Morning_brief",
                 "bulk" => true
               })

      assert Messages.feedback(messages)["message"] =~ "not listed in the view's bulk_actions"

      assert {:error, messages} =
               call("prompt", %{
                 "action" => "approve",
                 "component" => "work_Morning_brief",
                 "bulk" => true
               })

      assert Messages.feedback(messages)["message"] =~ "does not declare prompt_fields"
    end
  end
end
