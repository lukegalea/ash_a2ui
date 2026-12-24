defmodule AshA2ui.ActionWhenTest do
  @moduledoc """
  Admin catalog 3.105: a field's button and a save bar's `then` choice run
  the action the record chooses. `field_action_when` and `then_action_when`
  name, as `field: action` pairs, the records on which another update action
  runs (as an editable card's `update_action_when`): the first pair whose
  field is `true` on the record wins, and offers the action whatever the
  declared gate says.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.Warnings

  alias AshA2ui.Test.{
    Finding,
    FindingFieldsWhenUI,
    Messages,
    SchemaHelper,
    Statement,
    StatementFilledUI
  }

  setup do
    on_exit(fn ->
      Ets.stop(Finding)
      Ets.stop(Statement)
    end)

    :ok
  end

  defp finding(attrs),
    do:
      Ash.create!(Finding, Map.merge(%{title: "Annual fee", amount: 1200}, attrs),
        authorize?: false
      )

  defp statement(attrs),
    do:
      Ash.create!(Statement, Map.merge(%{title: "Annual fee", amount: 1200}, attrs),
        authorize?: false
      )

  defp build(ui, context, record) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui,
        authorize?: false,
        context_state: %{context => %{"search" => "", "value" => record.id, "label" => "x"}}
      )

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]["detail"][context]}
  end

  defp field_action(finding, field) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    context = %{
      "component" => "facts",
      "field" => field,
      "recordId" => finding.id,
      "contexts" => %{"finding" => %{"value" => finding.id, "label" => finding.title}}
    }

    ActionHandler.handle(
      FindingFieldsWhenUI,
      Messages.call("field_action", "finding_fields_when", context),
      authorize?: false
    )
  end

  defp save(statement, values, choice) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    edits =
      if values, do: %{"facts" => %{"recordId" => statement.id, "values" => values}}, else: %{}

    context = %{
      "edits" => edits,
      "choice" => choice,
      "recordId" => statement.id,
      "contexts" => %{"statement" => %{"value" => statement.id, "label" => statement.title}}
    }

    ActionHandler.handle(
      StatementFilledUI,
      Messages.call("save_changes", "statement_filled", context),
      authorize?: false
    )
  end

  describe "field_action_when" do
    test "the record offers the button when a pair holds, whatever field_action_visible says" do
      filled = finding(%{template_filled: true, checked_fields: [:title]})
      {components, detail} = build(FindingFieldsWhenUI, "finding", filled)

      assert detail["_action_title"] == true
      # The button is the declared one: the wire never names the action.
      assert components["detail_facts_field_title"]["action"]["label"] == "Mark as checked"
      # The gates are loaded for the button, not drawn.
      refute Map.has_key?(detail, "title_to_confirm")

      done =
        finding(%{template_filled: true, confirmed_fields: [:title], checked_fields: [:title]})

      {_components, detail} = build(FindingFieldsWhenUI, "finding", done)
      assert detail["_action_title"] == false
    end

    test "runs the pair's action on a record where it holds, with the field's name" do
      filled = finding(%{template_filled: true})

      assert {:ok, messages} = field_action(filled, "title")

      read = Ash.get!(Finding, filled.id, authorize?: false)
      assert read.confirmed_fields == [:title]
      assert read.checked_fields == []
      assert Messages.response(messages)["value"]["kind"] == "success"
    end

    test "runs the pair's action where field_action_visible does not hold" do
      # Checked already, so field_action is not offered: only the pair lets it through.
      filled = finding(%{template_filled: true, checked_fields: [:title]})

      assert {:ok, _messages} = field_action(filled, "title")
      assert Ash.get!(Finding, filled.id, authorize?: false).confirmed_fields == [:title]
    end

    test "runs field_action on a record where no pair holds" do
      plain = finding(%{})

      assert {:ok, _messages} = field_action(plain, "title")

      read = Ash.get!(Finding, plain.id, authorize?: false)
      assert read.checked_fields == [:title]
      assert read.confirmed_fields == []
    end

    test "is refused on a record that offers neither" do
      done =
        finding(%{template_filled: true, confirmed_fields: [:title], checked_fields: [:title]})

      assert {:error, messages} = field_action(done, "title")
      assert Messages.response(messages)["error"]
    end

    test "a field without pairs keeps its one action" do
      filled = finding(%{template_filled: true})

      assert {:ok, _messages} = field_action(filled, "amount")
      assert Ash.get!(Finding, filled.id, authorize?: false).checked_fields == [:amount]
    end

    test "a pair names a field of the record" do
      result =
        Warnings.capture(fn ->
          defmodule WhenUnknownField do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Finding

              context :finding do
                resource AshA2ui.Test.Finding
                picker false
              end

              component :detail, :facts do
                context :finding
                fields [:title]
              end

              field :title do
                field_action :check_field
                field_action_when nowhere: :confirm_field
              end
            end
          end
        end)

      assert result =~ ~r/field_action_when \[nowhere: :confirm_field\] names :nowhere/
    end

    test "a pair's field is a boolean" do
      result =
        Warnings.capture(fn ->
          defmodule WhenNotBoolean do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Finding

              context :finding do
                resource AshA2ui.Test.Finding
                picker false
              end

              component :detail, :facts do
                context :finding
                fields [:title]
              end

              field :title do
                field_action :check_field
                field_action_when checked_fields: :confirm_field
              end
            end
          end
        end)

      assert result =~ ~r/names :checked_fields, which is not a boolean field/
    end

    test "needs a field_action" do
      result =
        Warnings.capture(fn ->
          defmodule WhenNoFieldAction do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Finding

              context :finding do
                resource AshA2ui.Test.Finding
                picker false
              end

              component :detail, :facts do
                context :finding
                fields [:title]
              end

              field :title do
                field_action_when title_to_confirm: :confirm_field
              end
            end
          end
        end)

      assert result =~ ~r/declares field_action_when but no field_action/
    end

    test "a pair names an update action of the record" do
      result =
        Warnings.capture(fn ->
          defmodule WhenUnknownAction do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Finding

              context :finding do
                resource AshA2ui.Test.Finding
                picker false
              end

              component :detail, :facts do
                context :finding
                fields [:title]
              end

              field :title do
                field_action :check_field
                field_action_when title_to_confirm: :finish
              end
            end
          end
        end)

      assert result =~ ~r/names :finish, which is not an update action/
    end
  end

  describe "then_action_when" do
    test "the confirm reads the record's offer, which a pair gives whatever then_visible says" do
      filled = statement(%{filled: true, reviewed: true})
      {components, detail} = build(StatementFilledUI, "statement", filled)

      bar = Enum.find(Map.values(components), &(&1["component"] == "saveBar"))
      assert bar["confirm"]["thenVisible"] == "_then_offered"
      assert bar["confirm"]["then"] == true
      assert detail["_then_offered"] == true

      reviewed = statement(%{reviewed: true})
      {_components, detail} = build(StatementFilledUI, "statement", reviewed)
      assert detail["_then_offered"] == false

      open = statement(%{})
      {_components, detail} = build(StatementFilledUI, "statement", open)
      assert detail["_then_offered"] == true
    end

    test "then runs the pair's action on a record where it holds" do
      filled = statement(%{filled: true})

      assert {:ok, _messages} = save(filled, %{"title" => "Yearly fee"}, "then")

      read = Ash.get!(Statement, filled.id, authorize?: false)
      assert read.title == "Yearly fee"
      assert read.filled_finished
      refute read.reviewed
    end

    test "then runs the pair's action where then_visible does not hold" do
      # Reviewed already, so then_action is not offered: only the pair lets it through.
      filled = statement(%{filled: true, reviewed: true})

      assert {:ok, _messages} = save(filled, %{"title" => "Yearly fee"}, "then")

      read = Ash.get!(Statement, filled.id, authorize?: false)
      assert read.title == "Yearly fee"
      assert read.filled_finished
    end

    test "then runs then_action on a record where no pair holds" do
      open = statement(%{})

      assert {:ok, _messages} = save(open, nil, "then")

      read = Ash.get!(Statement, open.id, authorize?: false)
      assert read.reviewed
      refute read.filled_finished
    end

    test "then is refused, and nothing saved, on a record that offers neither" do
      reviewed = statement(%{reviewed: true})

      assert {:error, messages} = save(reviewed, %{"title" => "Yearly fee"}, "then")
      assert Messages.response(messages)["error"]
      assert Ash.get!(Statement, reviewed.id, authorize?: false).title == "Annual fee"
    end

    test "needs a then_action" do
      result =
        Warnings.capture(fn ->
          defmodule ThenWhenAlone do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Statement

              context :statement do
                resource AshA2ui.Test.Statement
                picker false
              end

              component :detail, :facts do
                context :statement
                fields [:title]

                editable do
                  fields [:title]
                  update_action :correct
                end
              end

              save_bar do
                context :statement

                confirm do
                  title "Sure?"
                  then_action_when filled_open: :finish_filled
                end
              end
            end
          end
        end)

      assert result =~ ~r/then_action_when needs a then_action/
    end

    test "a pair names an update action of the bar's record" do
      result =
        Warnings.capture(fn ->
          defmodule ThenWhenUnknown do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Statement

              context :statement do
                resource AshA2ui.Test.Statement
                picker false
              end

              component :detail, :facts do
                context :statement
                fields [:title]

                editable do
                  fields [:title]
                  update_action :correct
                end
              end

              save_bar do
                context :statement

                confirm do
                  title "Sure?"
                  then_action :review
                  then_action_when filled_open: :finish
                end
              end
            end
          end
        end)

      assert result =~ ~r/then_action_when \[filled_open: :finish\] names :finish/
    end

    test "a pair's field is a boolean of the bar's record" do
      result =
        Warnings.capture(fn ->
          defmodule ThenWhenNotBoolean do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Statement

              context :statement do
                resource AshA2ui.Test.Statement
                picker false
              end

              component :detail, :facts do
                context :statement
                fields [:title]

                editable do
                  fields [:title]
                  update_action :correct
                end
              end

              save_bar do
                context :statement

                confirm do
                  title "Sure?"
                  then_action :review
                  then_action_when title: :finish_filled
                end
              end
            end
          end
        end)

      assert result =~ ~r/names a field that is unfit: :title is not a boolean field/
    end
  end
end
