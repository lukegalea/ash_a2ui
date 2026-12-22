defmodule AshA2ui.EditableRecordChoiceTest do
  @moduledoc """
  A record choice on an editable detail card (admin catalog 3.96): a field
  whose value names another record opens as a search over the records the
  actor can read. The chosen id waits at `/ui/edits/<card>/values/<field>`
  until the save bar saves it through the card's update action. The server
  reads the chosen record again when it is picked and when it is saved, so
  an id the read action does not return is refused at the field's input.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{Bill, BillPayeeEditUI, Messages, Payee, SchemaHelper, Warnings}

  setup do
    on_exit(fn ->
      Ets.stop(Bill)
      Ets.stop(Payee)
    end)

    acme = Ash.create!(Payee, %{name: "Acme Plumbing", city: "Leeds"}, authorize?: false)
    brick = Ash.create!(Payee, %{name: "Brick & Co", city: "York"}, authorize?: false)
    gone = Ash.create!(Payee, %{name: "Gone Ltd", archived: true}, authorize?: false)

    bill =
      Ash.create!(Bill, %{title: "Boiler", payee_id: acme.id, approver_id: acme.id},
        authorize?: false
      )

    %{bill: bill, acme: acme, brick: brick, gone: gone}
  end

  defp surface(bill) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(BillPayeeEditUI,
        authorize?: false,
        context_state: %{"bill" => %{"search" => "", "value" => bill.id, "label" => "x"}}
      )

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  defp call(name, context) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)

    ActionHandler.handle(
      BillPayeeEditUI,
      Messages.call(name, "bill_payee_edit", context),
      authorize?: false
    )
  end

  defp save(bill, values, labels \\ %{}) do
    call("save_changes", %{
      "edits" => %{
        "facts" => %{"recordId" => bill.id, "values" => values, "labels" => labels}
      },
      "choice" => "save",
      "recordId" => bill.id,
      "contexts" => %{"bill" => %{"value" => bill.id, "label" => bill.title}}
    })
  end

  defp write(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> {:ok, value}
      _other -> nil
    end)
  end

  defp reload(record), do: Ash.get!(record.__struct__, record.id, authorize?: false)

  describe "the wire" do
    test "a record choice is a record input, its options bound by card and field",
         %{bill: bill} do
      {components, _model} = surface(bill)

      payee = components["detail_facts_field_payee_name"]
      assert payee["edit"]["input"] == "record"

      assert payee["edit"]["select"] == %{
               "action" => "option_select",
               "context" => %{"component" => "facts", "field" => "payee_name"}
             }

      assert payee["edit"]["search"] == %{
               "action" => "option_search",
               "context" => %{"field" => "facts.payee_name"}
             }

      assert payee["edit"]["noOptionsLabel"] == "No matches"
      assert payee["editOptions"] == %{"@path" => "/options/facts.payee_name"}
      assert payee["editLabel"] == %{"@path" => "/ui/edits/facts/labels/payee_name"}
      assert payee["editDraft"] == %{"@path" => "/ui/edits/facts/values/payee_name"}

      # without option_search the options are narrowed on the client
      approver = components["detail_facts_field_approver_name"]["edit"]
      assert approver["input"] == "record"
      refute Map.has_key?(approver, "search")

      # the bar the choice saves through stays on the record and guards leaving it
      bar = components["save_bar"]
      assert bar["showAlways"] == true
      assert bar["leaveGuard"]["title"] == "Leave without saving?"
      assert bar["action"]["action"] == "save_changes"

      # a field that is no record choice is unchanged
      refute Map.has_key?(components["detail_facts_field_title"], "editOptions")
      assert components["detail_facts_field_title"]["edit"]["input"] == "text"
    end

    test "the options are the choice's read action's, labelled, and the input starts from the id",
         %{bill: bill, acme: acme, brick: brick} do
      {_components, model} = surface(bill)

      assert model["options"]["facts.payee_name"] == [
               %{"label" => "Acme Plumbing", "value" => acme.id},
               %{"label" => "Brick & Co", "value" => brick.id}
             ]

      detail = model["detail"]["bill"]
      assert detail["payee_name"] == "Acme Plumbing"
      assert detail["_edit_payee_name"] == acme.id
      # an argument named after a belongs_to starts from the related key
      assert detail["_edit_approver_name"] == acme.id
    end
  end

  describe "option_search" do
    test "searches the choice's options as the actor, over its option_search attributes",
         %{brick: brick} do
      assert {:ok, messages} =
               call("option_search", %{"field" => "facts.payee_name", "search" => "york"})

      assert {:ok, [%{"value" => value, "label" => "Brick & Co"}]} =
               write(messages, "/options/facts.payee_name")

      assert value == brick.id
    end

    test "an archived payee is never offered" do
      assert {:ok, messages} =
               call("option_search", %{"field" => "facts.payee_name", "search" => "gone"})

      assert {:ok, []} = write(messages, "/options/facts.payee_name")
    end

    test "a choice without option_search is refused" do
      assert {:error, _messages} =
               call("option_search", %{"field" => "facts.approver_name", "search" => "a"})
    end
  end

  describe "option_select" do
    test "a record the actor can read is accepted, and nothing is written", %{brick: brick} do
      assert {:ok, messages} =
               call("option_select", %{
                 "component" => "facts",
                 "field" => "payee_name",
                 "value" => brick.id
               })

      refute Enum.any?(messages, &Map.has_key?(&1, "updateDataModel"))
    end

    test "a record the read action does not return is refused at the field's input",
         %{gone: gone} do
      assert {:error, messages} =
               call("option_select", %{
                 "component" => "facts",
                 "field" => "payee_name",
                 "value" => gone.id
               })

      assert {:ok, text} = write(messages, "/ui/edit_errors/facts/payee_name")
      assert text =~ "not found"
      assert Messages.feedback(messages)["kind"] == "error"
    end

    test "an id that is no id is refused" do
      assert {:error, messages} =
               call("option_select", %{
                 "component" => "facts",
                 "field" => "payee_name",
                 "value" => "not-a-uuid"
               })

      assert {:ok, _text} = write(messages, "/ui/edit_errors/facts/payee_name")
    end

    test "a field that is no record choice is refused", %{brick: brick} do
      assert {:error, messages} =
               call("option_select", %{
                 "component" => "facts",
                 "field" => "title",
                 "value" => brick.id
               })

      assert Messages.feedback(messages)["message"] =~ "no record choice"
    end
  end

  describe "save_changes" do
    test "saves the chosen payee as the belongs_to's attribute, and the card reads it again",
         %{bill: bill, brick: brick} do
      assert {:ok, messages} =
               save(bill, %{"payee_name" => brick.id}, %{"payee_name" => "Brick & Co"})

      assert reload(bill).payee_id == brick.id
      assert {:ok, detail} = write(messages, "/detail/bill")
      assert detail["payee_name"] == "Brick & Co"
      assert detail["_edit_payee_name"] == brick.id
      assert {:ok, %{}} = write(messages, "/ui/edits")
      assert Messages.feedback(messages)["kind"] == "success"
    end

    test "saves the chosen approver through the update action's argument",
         %{bill: bill, brick: brick} do
      assert {:ok, messages} = save(bill, %{"approver_name" => brick.id})

      assert reload(bill).approver_id == brick.id
      assert {:ok, detail} = write(messages, "/detail/bill")
      assert detail["approver_name"] == "Brick & Co"
    end

    test "a refused id saves nothing and is shown at the field's input",
         %{bill: bill, acme: acme, gone: gone} do
      assert {:error, messages} =
               save(bill, %{"title" => "New boiler", "payee_name" => gone.id})

      saved = reload(bill)
      assert saved.payee_id == acme.id
      assert saved.title == "Boiler"

      assert {:ok, %{"facts" => %{"payee_name" => text}}} = write(messages, "/ui/edit_errors")
      assert text =~ "not found"
      assert Messages.feedback(messages)["kind"] == "error"
    end

    test "a spoofed id is refused", %{bill: bill, acme: acme} do
      assert {:error, messages} = save(bill, %{"payee_name" => Ash.UUID.generate()})

      assert reload(bill).payee_id == acme.id
      assert {:ok, %{"facts" => %{"payee_name" => _text}}} = write(messages, "/ui/edit_errors")
    end

    test "the update action's own refusal lands at the field's input",
         %{bill: bill, acme: acme} do
      assert {:error, messages} = save(bill, %{"payee_name" => ""})

      assert reload(bill).payee_id == acme.id
      assert {:ok, %{"facts" => %{"payee_name" => text}}} = write(messages, "/ui/edit_errors")
      assert text =~ "required" or text =~ "must be present"
    end
  end

  describe "the verifier" do
    test "a record choice names an editable field" do
      result =
        Warnings.capture(fn ->
          defmodule ChoiceNotEditable do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Bill

              context :bill do
                resource AshA2ui.Test.Bill
                picker false
              end

              component :detail, :facts do
                context :bill
                fields [:title, :payee_name]

                editable do
                  fields [:title]
                  update_action :correct

                  record_choice :payee_name do
                    resource AshA2ui.Test.Payee
                  end
                end
              end

              save_bar do
                context :bill
              end
            end
          end
        end)

      assert result =~ ~r/record_choice :payee_name is not one of the editable fields/
    end

    test "a record choice is a detail card's" do
      result =
        Warnings.capture(fn ->
          defmodule ChoiceOnTable do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Bill

              component :table, :bills do
                fields [:title, :payee_id]

                editable do
                  fields [:payee_id]
                  update_action :correct

                  record_choice :payee_id do
                    resource AshA2ui.Test.Payee
                  end
                end
              end
            end
          end
        end)

      assert result =~ ~r/a record_choice is a :detail card's/
    end

    test "a record choice edits the card's record, not a related one" do
      result =
        Warnings.capture(fn ->
          defmodule ChoiceRelated do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Statement

              context :statement do
                resource AshA2ui.Test.Statement
                picker false
              end

              component :detail, :term do
                context :statement
                fields [:term_ends_text]

                editable do
                  fields [:term_ends_text]
                  update_action :correct

                  record_choice :term_ends_text do
                    resource AshA2ui.Test.Payee
                  end
                end
              end

              field :term_ends_text, do: edit([:term, :ends_on])

              save_bar do
                context :statement
              end
            end
          end
        end)

      assert result =~ ~r/a related record's value/
    end

    test "its options are checked as an editable document's are" do
      result =
        Warnings.capture(fn ->
          defmodule ChoiceBadSearch do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Bill

              context :bill do
                resource AshA2ui.Test.Bill
                picker false
              end

              component :detail, :facts do
                context :bill
                fields [:payee_name]

                editable do
                  fields [:payee_name]
                  update_action :correct

                  record_choice :payee_name do
                    resource AshA2ui.Test.Payee
                    read_action :nowhere
                  end
                end
              end

              field :payee_name, do: edit(:payee_id)

              save_bar do
                context :bill
              end
            end
          end
        end)

      assert result =~ ~r/:nowhere is not a read action/
    end
  end
end
