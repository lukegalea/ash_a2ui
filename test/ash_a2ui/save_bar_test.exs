defmodule AshA2ui.SaveBarTest do
  @moduledoc """
  Admin catalog 3.11, editing a record in place: a `:detail` card's
  `editable` fields open as inputs (`edit` on their fieldDisplay), the
  changes wait in `/ui/edits`, and the surface's `save_bar` saves them all
  through `"save_changes"`: each card's update action on its record, with
  the save bar `confirm`'s `then_action` after them on `"then"`.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler

  alias AshA2ui.Test.{
    Messages,
    SchemaHelper,
    Statement,
    StatementDraftUI,
    StatementEditUI,
    StatementSavedMessageUI
  }

  setup do
    on_exit(fn ->
      Ets.stop(Statement)
    end)

    statement =
      Ash.create!(Statement, %{title: "Annual fee", amount: 1200, kind: :invoice},
        authorize?: false
      )

    %{statement: statement}
  end

  defp contexts(statement),
    do: %{"statement" => %{"value" => statement.id, "label" => statement.title}}

  defp surface(catalog, statement, ui \\ StatementEditUI) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, catalog)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui,
        authorize?: false,
        context_state: %{
          "statement" => %{"search" => "", "value" => statement.id, "label" => "x"}
        }
      )

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]["detail"]["statement"]}
  end

  defp save(statement, values, opts \\ []) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    edits =
      Keyword.get(opts, :edits, %{
        "facts" => %{"recordId" => statement.id, "values" => values}
      })

    context = %{
      "edits" => edits,
      "choice" => Keyword.get(opts, :choice, "save"),
      "recordId" => statement.id,
      "contexts" => contexts(statement)
    }

    ActionHandler.handle(
      StatementEditUI,
      Messages.call("save_changes", "statement_edit", context),
      authorize?: false
    )
  end

  defp write(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> {:ok, value}
      _other -> nil
    end)
  end

  defp reload(statement), do: Ash.get!(Statement, statement.id, authorize?: false)

  describe "the wire" do
    test "an editable field's fieldDisplay names its card, field and input, and binds its values",
         %{statement: statement} do
      {components, _detail} = surface(:admin_v1, statement)
      title = components["detail_facts_field_title"]

      assert title["edit"] == %{
               "component" => "facts",
               "field" => "title",
               "recordId" => %{"@path" => "/detail/statement/id"},
               "input" => "text"
             }

      assert title["editValue"] == %{"@path" => "/detail/statement/_edit_title"}
      assert title["editVisible"] == %{"@path" => "/detail/statement/_editable_facts"}
      assert title["editDraft"] == %{"@path" => "/ui/edits/facts/values/title"}
      assert title["editError"] == %{"@path" => "/ui/edit_errors/facts/title"}

      # the amount is shown formatted and edited as the integer behind it
      assert components["detail_facts_field_amount_text"]["edit"]["input"] == "integer"

      assert components["detail_facts_field_kind"]["edit"]["input"] == "choice"

      assert components["detail_facts_field_kind"]["edit"]["options"] == [
               %{"value" => "invoice", "label" => "Invoice"},
               %{"value" => "quote", "label" => "Quote"}
             ]

      refute Map.has_key?(components["detail_facts_field_note"], "edit")
    end

    test "the record carries each editable field's stored value and whether it offers editing",
         %{statement: statement} do
      {_components, detail} = surface(:admin_v1, statement)

      assert detail["_edit_title"] == "Annual fee"
      assert detail["_edit_amount_text"] == 1200
      assert detail["amount_text"] == "$1200"
      assert detail["_edit_kind"] == "invoice"
      assert detail["_editable_facts"] == true
      refute Map.has_key?(detail, "_edit_note")

      locked = Ash.update!(statement, %{locked: true}, authorize?: false)
      {_components, detail} = surface(:admin_v1, locked)
      assert detail["_editable_facts"] == false
    end

    test "the save bar comes last in the page, with what it counts and its dialog",
         %{statement: statement} do
      {components, detail} = surface(:admin_v1, statement)

      assert List.last(components["root"]["children"]) == "save_bar"
      bar = components["save_bar"]

      assert bar["component"] == "saveBar"
      assert bar["message"] == "You have unsaved changes"
      assert bar["messageWaiting"] == "Reviewing the statement"
      assert bar["status"] == "%{count} to check"
      assert bar["statusOne"] == "1 to check"
      assert bar["saveLabel"] == "Save changes"
      assert bar["discardLabel"] == "Discard changes"
      assert bar["editReviews"] == true
      assert bar["edits"] == %{"@path" => "/ui/edits"}
      assert bar["record"] == %{"@path" => "/detail/statement"}

      assert bar["reviews"] == [
               %{"component" => "facts", "field" => "title"},
               %{"component" => "facts", "field" => "amount_text"}
             ]

      assert bar["action"] == %{
               "action" => "save_changes",
               "context" => %{
                 "edits" => %{"@path" => "/ui/edits"},
                 "recordId" => %{"@path" => "/detail/statement/id"},
                 "contexts" => %{"@path" => "/context"}
               }
             }

      assert bar["confirm"] == %{
               "title" => "Save with %{count} values unchecked?",
               "titleOne" => "Save with 1 value unchecked?",
               "message" => "%{count} values still wait.",
               "cancelLabel" => "Cancel",
               "saveLabel" => "Save progress",
               "thenLabel" => "Save and finish",
               "then" => true,
               "thenVisible" => "review_open",
               "thenWhenClear" => false
             }

      # the record says whether the dialog's second choice is offered
      assert detail["review_open"] == true
    end

    test "catalog 3.14: the bar shows while values wait where the record's field says so",
         %{statement: statement} do
      {components, detail} = surface(:admin_v1, statement)

      assert components["save_bar"]["showWhileWaiting"] == "correctable"
      # the record carries the field gating it, read with the bar's record
      assert detail["correctable"] == true

      locked = Ash.update!(statement, %{locked: true}, authorize?: false)
      {_components, detail} = surface(:admin_v1, locked)
      assert detail["correctable"] == false
    end

    test "catalog 3.16: the bar counts the values reviewed with its own words",
         %{statement: statement} do
      {components, _detail} = surface(:admin_v1, statement)

      assert components["save_bar"]["statusReviewed"] == "%{count} checked"
      assert components["save_bar"]["statusReviewedOne"] == "1 checked"
    end

    test "the basic catalog draws the card read-only and no bar", %{statement: statement} do
      {components, _detail} = surface(:basic, statement)

      refute Enum.any?(Map.values(components), &Map.has_key?(&1, "edit"))
      refute Map.has_key?(components, "save_bar")
    end

    test "the admin catalog is 3.11 or later" do
      assert Version.match?(AshA2ui.Experience.admin_catalog_version(), ">= 3.11.0")
    end
  end

  describe "save_changes" do
    test "runs the card's update action with the changed fields, as the attributes they edit",
         %{statement: statement} do
      assert {:ok, messages} =
               save(statement, %{"title" => "Yearly fee", "amount_text" => "1400"})

      saved = reload(statement)
      assert saved.title == "Yearly fee"
      assert saved.amount == 1400
      refute saved.reviewed

      assert write(messages, "/ui/edits") == {:ok, %{}}
      assert write(messages, "/ui/edit_errors") == {:ok, %{}}
      assert {:ok, detail} = write(messages, "/detail/statement")
      assert detail["title"] == "Yearly fee"
      assert detail["amount_text"] == "$1400"
      assert detail["_edit_amount_text"] == 1400

      assert Messages.feedback(messages)["kind"] == "success"
      assert Messages.feedback(messages)["message"] == "Changes saved."
    end

    test "a cleared input saves no value", %{statement: statement} do
      assert {:ok, _messages} = save(statement, %{"amount_text" => ""})
      assert reload(statement).amount == nil
    end

    test "then runs the confirm's then_action after the save", %{statement: statement} do
      assert {:ok, messages} = save(statement, %{"kind" => "quote"}, choice: "then")

      saved = reload(statement)
      assert saved.kind == :quote
      assert saved.reviewed

      assert {:ok, detail} = write(messages, "/detail/statement")
      assert detail["review_open"] == false
      assert Messages.feedback(messages)["message"] == "Saved and finished."
    end

    test "then is refused, and nothing saved, on a record that does not offer it",
         %{statement: statement} do
      Ash.update!(statement, %{reviewed: true}, authorize?: false)

      assert {:error, messages} = save(statement, %{"title" => "Yearly fee"}, choice: "then")
      assert reload(statement).title == "Annual fee"
      assert Messages.feedback(messages)["kind"] == "error"
    end

    test "is refused, and nothing saved, on a record that does not offer editing",
         %{statement: statement} do
      Ash.update!(statement, %{locked: true}, authorize?: false)

      assert {:error, messages} = save(statement, %{"title" => "Yearly fee"})
      assert reload(statement).title == "Annual fee"

      assert Messages.feedback(messages)["message"] ==
               "Editing is not available for this record."
    end

    test "a field the card does not edit is refused", %{statement: statement} do
      assert {:error, messages} = save(statement, %{"note" => "hand-written"})
      assert reload(statement).note == nil
      assert Messages.feedback(messages)["message"] =~ "not an editable field"
    end

    test "a card that is not editable is refused", %{statement: statement} do
      edits = %{"other" => %{"recordId" => statement.id, "values" => %{"title" => "x"}}}

      assert {:error, messages} = save(statement, nil, edits: edits)
      assert Messages.feedback(messages)["message"] =~ "no editable :detail"
    end

    test "a refusal keeps the changes and says why at the field's input",
         %{statement: statement} do
      assert {:error, messages} = save(statement, %{"amount_text" => "-5"})

      assert reload(statement).amount == 1200
      assert {:ok, %{"facts" => %{"amount_text" => text}}} = write(messages, "/ui/edit_errors")
      assert text =~ "greater than or equal to 0"
      refute write(messages, "/ui/edits")
      assert Messages.feedback(messages)["kind"] == "error"
    end

    test "nothing to save is refused", %{statement: statement} do
      assert {:error, messages} = save(statement, %{})
      assert Messages.feedback(messages)["message"] == "Nothing to save."
    end

    test "then with no change runs the then_action alone and writes no correction",
         %{statement: statement} do
      assert {:ok, messages} = save(statement, nil, edits: %{}, choice: "then")

      saved = reload(statement)
      assert saved.reviewed
      assert saved.title == "Annual fee"
      assert saved.amount == 1200

      assert write(messages, "/ui/edits") == {:ok, %{}}
      assert {:ok, detail} = write(messages, "/detail/statement")
      assert detail["review_open"] == false
      assert Messages.feedback(messages)["message"] == "Saved and finished."
    end
  end

  describe "the verifiers" do
    test "an editable detail card needs a save bar" do
      result =
        Warnings.capture(fn ->
          defmodule EditableWithoutBar do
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
            end
          end
        end)

      assert result =~ ~r/has no save_bar/
    end

    test "an edited attribute the update action does not accept does not compile cleanly" do
      result =
        Warnings.capture(fn ->
          defmodule EditableNotAccepted do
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
                fields [:title, :amount_text]

                editable do
                  fields [:amount_text]
                  update_action :review
                end
              end

              field :amount_text, do: edit(:amount)

              save_bar do
                context :statement
              end
            end
          end
        end)

      assert result =~ ~r/editable field :amount_text \(edited as :amount\) is not accepted/
    end

    test "a confirm's then_action must be an update action of the bar's record" do
      result =
        Warnings.capture(fn ->
          defmodule BarThenUnknown do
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
                  then_action(:finish)
                end
              end
            end
          end
        end)

      assert result =~ ~r/then_action :finish is not an update action/
    end

    test "show_while_waiting names a field of the bar's record" do
      result =
        Warnings.capture(fn ->
          defmodule BarShowUnknown do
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
                show_while_waiting(:nowhere)
              end
            end
          end
        end)

      assert result =~ ~r/show_while_waiting :nowhere is not an attribute/
    end

    test "show_while_waiting true shows the bar on every record" do
      defmodule BarShowAlways do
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
            show_while_waiting(true)
          end
        end
      end

      assert AshA2ui.Info.save_bar(BarShowAlways).show_while_waiting == true
      # no reviewed tag unless the bar declares one
      bar = AshA2ui.Info.save_bar(BarShowAlways)
      assert bar.status_reviewed == nil and bar.status_reviewed_one == nil
      assert AshA2ui.SaveBar.show_field(AshA2ui.Info.save_bar(BarShowAlways)) == nil
      assert AshA2ui.Info.save_bar(StatementEditUI).show_while_waiting == :correctable
    end
  end

  describe "catalog 3.93: a bar kept on a record being drafted, and a leave guard" do
    test "the bar says it stays on the record where its field holds, with its saved words",
         %{statement: statement} do
      {components, detail} = surface(:admin_v1, statement, StatementDraftUI)
      bar = components["save_bar"]

      assert bar["showAlways"] == "drafting"
      assert bar["messageSaved"] == "All changes saved"
      assert bar["message"] == "You have unsaved changes"
      # the record carries the field keeping it up, read with the bar's record
      assert detail["drafting"] == true

      reviewed = Ash.update!(statement, %{}, action: :review, authorize?: false)
      {_components, detail} = surface(:admin_v1, reviewed, StatementDraftUI)
      assert detail["drafting"] == false
    end

    test "the leave guard is sent with the bar, its choices worded by the library by default",
         %{statement: statement} do
      {components, _detail} = surface(:admin_v1, statement, StatementDraftUI)

      assert components["save_bar"]["leaveGuard"] == %{
               "title" => "Leave without saving?",
               "body" => "Your changes to this statement will be lost.",
               "keepLabel" => "Keep editing",
               "discardLabel" => "Discard and leave"
             }
    end

    test "a bar declaring neither sends neither", %{statement: statement} do
      {components, _detail} = surface(:admin_v1, statement)
      bar = components["save_bar"]

      refute Map.has_key?(bar, "showAlways")
      refute Map.has_key?(bar, "messageSaved")
      refute Map.has_key?(bar, "leaveGuard")
    end

    test "show_always true keeps the bar on every record, with the library's saved words",
         %{statement: statement} do
      defmodule BarAlwaysOn do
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
            show_always(true)

            leave_guard do
              title "Leave?"
              keep_label "Stay"
              discard_label "Leave anyway"
            end
          end
        end
      end

      bar = AshA2ui.Info.save_bar(BarAlwaysOn)
      assert bar.show_always == true
      assert AshA2ui.SaveBar.always_field(bar) == nil
      assert AshA2ui.SaveBar.always_field(AshA2ui.Info.save_bar(StatementDraftUI)) == :drafting

      {components, _detail} = surface(:admin_v1, statement, BarAlwaysOn)
      assert components["save_bar"]["showAlways"] == true
      assert components["save_bar"]["messageSaved"] == "All changes saved"

      assert components["save_bar"]["leaveGuard"] == %{
               "title" => "Leave?",
               "keepLabel" => "Stay",
               "discardLabel" => "Leave anyway"
             }
    end

    test "show_always names a field of the bar's record" do
      result =
        Warnings.capture(fn ->
          defmodule BarAlwaysUnknown do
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
                show_always(:nowhere)
              end
            end
          end
        end)

      assert result =~ ~r/show_always :nowhere is not an attribute/
    end

    test "a draft's bar saves its changes as any bar does", %{statement: statement} do
      ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

      context = %{
        "edits" => %{
          "facts" => %{"recordId" => statement.id, "values" => %{"title" => "Yearly fee"}}
        },
        "choice" => "save",
        "recordId" => statement.id,
        "contexts" => contexts(statement)
      }

      ActionHandler.handle(
        StatementDraftUI,
        Messages.call("save_changes", "statement_draft", context),
        authorize?: false
      )

      assert reload(statement).title == "Yearly fee"
    end
  end

  describe "catalog 3.98: a message chosen by the record as saved" do
    def translate("Statement saved. It now needs approval.", _bindings, "fr"),
      do: "Relevé enregistré. Il doit maintenant être approuvé."

    def translate(_msgid, _bindings, _locale), do: nil

    defp save_as(ui, surface_id, statement, edits, opts \\ []) do
      ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
      other = Keyword.get(opts, :other)

      contexts =
        if other,
          do: Map.put(contexts(statement), "other", %{"value" => other.id, "label" => "x"}),
          else: contexts(statement)

      context = %{
        "edits" => edits,
        "choice" => Keyword.get(opts, :choice, "save"),
        "recordId" => statement.id,
        "contexts" => contexts
      }

      ActionHandler.handle(
        ui,
        Messages.call("save_changes", surface_id, context),
        Keyword.merge([authorize?: false], Keyword.get(opts, :handle, []))
      )
    end

    defp save_chosen(statement, edits, opts \\ []),
      do: save_as(StatementSavedMessageUI, "statement_saved_message", statement, edits, opts)

    defp facts(statement, values),
      do: %{"facts" => %{"recordId" => statement.id, "values" => values}}

    defp writes(messages, path),
      do: Enum.count(messages, &match?(%{"updateDataModel" => %{"path" => ^path}}, &1))

    defp message(messages), do: Messages.feedback(messages)["message"]

    defp reads(count \\ 0) do
      receive do
        :statement_read -> reads(count + 1)
      after
        0 -> count
      end
    end

    test "the first pair whose field holds after the save gives the message",
         %{statement: statement} do
      assert {:ok, messages} =
               save_chosen(statement, facts(statement, %{"amount_text" => "9000"}))

      assert reload(statement).amount == 9000
      assert Messages.feedback(messages)["kind"] == "success"
      assert message(messages) == "Statement saved. It now needs approval."
    end

    test "no pair holding gives saved_message", %{statement: statement} do
      assert {:ok, messages} = save_chosen(statement, facts(statement, %{"title" => "Yearly"}))
      assert message(messages) == "Statement saved."
    end

    test "with no saved_message, no pair holding gives the library's message",
         %{statement: statement} do
      defmodule BarChosenNoSavedMessage do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.Statement
          surface_id "bar_chosen_default"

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
            saved_message_when(needs_approval: "Needs approval.")
          end
        end
      end

      assert {:ok, messages} =
               save_as(
                 BarChosenNoSavedMessage,
                 "bar_chosen_default",
                 statement,
                 facts(statement, %{"title" => "Yearly"})
               )

      assert message(messages) == "Changes saved."
    end

    test "when two pairs hold, the first declared wins", %{statement: statement} do
      defmodule BarChosenBothHold do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.Statement
          surface_id "bar_chosen_both"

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
            saved_message_when(correctable: "First.", review_open: "Second.")
          end
        end
      end

      assert {:ok, messages} =
               save_as(
                 BarChosenBothHold,
                 "bar_chosen_both",
                 statement,
                 facts(statement, %{"title" => "Yearly"})
               )

      assert message(messages) == "First."
    end

    test "the record is read after the write, both ways", %{statement: statement} do
      # false before, true after
      assert {:ok, messages} = save_chosen(statement, facts(statement, %{"amount_text" => ""}))
      assert message(messages) == "Statement saved. It has no amount yet."

      # true before, false after
      assert {:ok, messages} = save_chosen(statement, facts(statement, %{"amount_text" => "300"}))
      assert message(messages) == "Statement saved."
    end

    test "a refused save says why, with no success and no record written",
         %{statement: statement} do
      assert {:error, messages} =
               save_chosen(statement, facts(statement, %{"amount_text" => "-5"}))

      assert reload(statement).amount == 1200
      assert Messages.feedback(messages)["kind"] == "error"
      assert writes(messages, "/detail/statement") == 0
    end

    test "a then_saved_message still words a then choice, whatever the pairs say",
         %{statement: statement} do
      defmodule BarChosenThenWorded do
        @moduledoc false
        use AshA2ui.Standalone

        a2ui do
          for_resource AshA2ui.Test.Statement
          surface_id "bar_chosen_then"

          context :statement do
            resource AshA2ui.Test.Statement
            picker false
          end

          component :detail, :facts do
            context :statement
            fields [:title, :amount_text]

            editable do
              fields [:title, :amount_text]
              update_action :correct
            end
          end

          field :amount_text, do: edit(:amount)

          save_bar do
            context :statement
            saved_message_when(needs_approval: "Needs approval.")

            confirm do
              title "Finish?"
              then_action :review
              then_saved_message "Saved and finished."
            end
          end
        end
      end

      assert {:ok, messages} =
               save_as(
                 BarChosenThenWorded,
                 "bar_chosen_then",
                 statement,
                 facts(statement, %{"amount_text" => "9000"}),
                 choice: "then"
               )

      assert reload(statement).reviewed
      assert message(messages) == "Saved and finished."

      # and a bar with no pairs keeps it as before
      fresh = Ash.create!(Statement, %{title: "Fresh", amount: 10}, authorize?: false)
      assert {:ok, messages} = save(fresh, %{"kind" => "quote"}, choice: "then")
      assert message(messages) == "Saved and finished."
    end

    test "a then choice with no then_saved_message is worded by the pairs",
         %{statement: statement} do
      assert {:ok, messages} =
               save_chosen(statement, facts(statement, %{"amount_text" => "9000"}),
                 choice: "then"
               )

      saved = reload(statement)
      assert saved.reviewed and saved.amount == 9000
      assert message(messages) == "Statement saved. It now needs approval."
    end

    test "two cards of one record saved together read it once and say one message",
         %{statement: statement} do
      edits =
        statement
        |> facts(%{"amount_text" => "9000"})
        |> Map.put("kind_card", %{"recordId" => statement.id, "values" => %{"kind" => "quote"}})

      assert {:ok, messages} =
               save_chosen(statement, edits, handle: [actor: %{reads_to: self()}])

      # Each card's write reads its row; then the record is read once, for
      # both cards and the bar's message.
      assert reads() == 2 + 1

      saved = reload(statement)
      assert saved.amount == 9000 and saved.kind == :quote
      assert writes(messages, "/detail/statement") == 1
      assert writes(messages, "/ui/feedback") == 1
      assert message(messages) == "Statement saved. It now needs approval."
    end

    test "a save of another context's card is worded by the bar's record",
         %{statement: statement} do
      Ash.update!(statement, %{amount: 9000}, authorize?: false)

      other =
        Ash.create!(Statement, %{title: "Other", amount: 10, kind: :quote}, authorize?: false)

      edits = %{"other_facts" => %{"recordId" => other.id, "values" => %{"amount_text" => "20"}}}

      assert {:ok, messages} = save_chosen(statement, edits, other: other)

      assert Ash.get!(Statement, other.id, authorize?: false).amount == 20
      assert writes(messages, "/detail/other") == 1
      assert writes(messages, "/detail/statement") == 1
      assert message(messages) == "Statement saved. It now needs approval."
    end

    test "the bar's record is read as the actor: one it cannot read words nothing",
         %{statement: statement} do
      Ash.update!(statement, %{amount: 9000}, authorize?: false)

      other =
        Ash.create!(Statement, %{title: "Other", amount: 10, kind: :quote}, authorize?: false)

      edits = %{"other_facts" => %{"recordId" => other.id, "values" => %{"amount_text" => "20"}}}

      assert {:ok, messages} =
               save_chosen(statement, edits,
                 other: other,
                 handle: [actor: %{hidden_statements: [statement.id]}]
               )

      assert Ash.get!(Statement, other.id, authorize?: false).amount == 20
      assert message(messages) == "Statement saved."
      refute inspect(messages) =~ "Annual fee"
    end

    test "a bar's record whose read fails words saved_message: the save stands",
         %{statement: statement} do
      Ash.update!(statement, %{amount: 9000}, authorize?: false)

      other =
        Ash.create!(Statement, %{title: "Other", amount: 10, kind: :quote}, authorize?: false)

      edits = %{"other_facts" => %{"recordId" => other.id, "values" => %{"amount_text" => "20"}}}

      assert {:ok, messages} =
               save_chosen(statement, edits,
                 other: other,
                 handle: [actor: %{failing_statements: [statement.id]}]
               )

      assert Ash.get!(Statement, other.id, authorize?: false).amount == 20
      assert Messages.feedback(messages)["kind"] == "success"
      assert message(messages) == "Statement saved."
      assert writes(messages, "/detail/other") == 1
      assert writes(messages, "/detail/statement") == 0
    end

    test "the chosen message is translated", %{statement: statement} do
      assert {:ok, messages} =
               save_chosen(statement, facts(statement, %{"amount_text" => "9000"}),
                 handle: [locale: "fr", gettext_fn: {__MODULE__, :translate}]
               )

      assert message(messages) == "Relevé enregistré. Il doit maintenant être approuvé."
    end

    test "a bar without the option says what it said before", %{statement: statement} do
      assert {:ok, messages} = save(statement, %{"amount_text" => "9000"})
      assert message(messages) == "Changes saved."
      assert AshA2ui.Info.save_bar(StatementEditUI).saved_message_when == []
    end

    test "the struct names the fields its pairs read" do
      bar = AshA2ui.Info.save_bar(StatementSavedMessageUI)
      assert AshA2ui.SaveBar.saved_fields(bar) == [:needs_approval, :unpriced]
      assert AshA2ui.SaveBar.saved_fields(AshA2ui.Info.save_bar(StatementEditUI)) == []
    end

    test "the pairs' fields are read with the bar's record", %{statement: statement} do
      {_components, detail} = surface(:admin_v1, statement, StatementSavedMessageUI)
      assert detail["needs_approval"] == false
      assert detail["unpriced"] == false
    end

    for {name, pairs, pattern} <- [
          {BarChosenUnknown, quote(do: [nowhere: "Saved."]),
           "saved_message_when :nowhere is not an attribute, calculation or aggregate"},
          {BarChosenBlank, quote(do: [needs_approval: "  "]),
           "saved_message_when :needs_approval has a blank message"},
          {BarChosenRepeated, quote(do: [needs_approval: "One.", needs_approval: "Two."]),
           "saved_message_when names :needs_approval more than once"},
          {BarChosenNotBoolean, quote(do: [amount_text: "Priced."]),
           "saved_message_when :amount_text is not a boolean"},
          {BarChosenPrivate, quote(do: [internally_flagged: "Flagged."]),
           "saved_message_when :internally_flagged is not public"}
        ] do
      test "the verifier refuses #{inspect(name)}" do
        result =
          Warnings.capture(fn ->
            defmodule unquote(Module.concat(__MODULE__, name)) do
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
                  saved_message_when(unquote(pairs))
                end
              end
            end
          end)

        assert result =~ unquote(pattern)
        assert result =~ "a2ui -> save_bar -> saved_message_when"
      end
    end
  end
end
