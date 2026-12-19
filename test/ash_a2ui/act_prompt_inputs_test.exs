defmodule AshA2ui.ActPromptInputsTest.SignOffUI do
  @moduledoc """
  An act that asks for a reason and also sends the notes the page showed of its
  record (`inputs`), in the pinned bar and in the page header.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_sign_off"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    page_header do
      context :visit
      title :name

      header_action :sign_here do
        run :sign_off
        inputs shown_notes: :notes
        visible :planned?
      end
    end

    pinned_acts do
      context :visit
      label :name

      act :sign_off do
        run :sign_off
        inputs shown_notes: :notes
        visible :planned?
        variant :primary
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name, :notes]
    end

    action :sign_off do
      prompt_fields [:reason, :notes]
      prompt_title "Sign off the visit"
    end
  end
end

defmodule AshA2ui.ActPromptInputsTest.OverlapUI do
  @moduledoc """
  The same act, whose action's prompt also asks for the argument the act sends
  itself: what the act sends is what runs.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ServiceVisit
    surface_id "visit_overlap"

    context :visit do
      resource AshA2ui.Test.ServiceVisit
      option_label :name
      picker false
    end

    pinned_acts do
      context :visit
      label :name

      act :sign_off do
        run :sign_off
        inputs shown_notes: :notes
      end
    end

    component :detail, :facts do
      context :visit
      fields [:name, :notes]
    end

    action :sign_off do
      prompt_fields [:reason, :shown_notes]
    end
  end
end

defmodule AshA2ui.ActPromptInputsTest do
  @moduledoc """
  An act with both `inputs` and a prompt (ADR 0062): the prompt's call carries
  what the act sends of its record as it was shown, the server checks the act
  with it when the prompt opens and when it is confirmed, and no value of the
  prompt replaces one of its arguments.
  """

  # The surface's catalog is application config.
  use ExUnit.Case, async: false

  alias Ash.DataLayer.Ets
  alias AshA2ui.ActionHandler
  alias AshA2ui.ActPromptInputsTest.{OverlapUI, SignOffUI}
  alias AshA2ui.Info
  alias AshA2ui.Test.{Messages, SchemaHelper, ServiceVisit}

  @person %{id: "p1", role: :clerk}
  @shown "Gate code 4411"

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(ServiceVisit)
    end)

    visit = Ash.create!(ServiceVisit, %{name: "Boiler check", notes: @shown}, authorize?: false)
    %{visit: visit}
  end

  defp surface(ui, visit) do
    opts = [actor: @person, context_state: %{"visit" => %{"search" => "", "value" => visit.id}}]
    [%{"createSurface" => surface} = message] = Info.build_surface(ui, opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  # `name` ("prompt" or "page_action") of the act `act` of `place`, on `visit`.
  defp call(ui, name, visit, context) do
    surface_id = if ui == OverlapUI, do: "visit_overlap", else: "visit_sign_off"

    context =
      Map.merge(
        %{
          "action" => "sign_off",
          "place" => "pinned_acts",
          "recordId" => visit.id,
          "contexts" => %{"visit" => %{"value" => visit.id, "label" => visit.name}}
        },
        context
      )

    ActionHandler.handle(ui, Messages.call(name, surface_id, context), actor: @person)
  end

  defp written(messages, path) do
    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => ^path, "value" => value}} -> value
      _other -> nil
    end)
  end

  defp reread(visit), do: Ash.get!(ServiceVisit, visit.id, authorize?: false)

  describe "the act" do
    test "binds its inputs in the prompt's call and in its Confirm, beside the values",
         %{visit: visit} do
      {components, model} = surface(SignOffUI, visit)
      inputs = %{"shown_notes" => %{"@path" => "/detail/visit/notes"}}

      [act] = components["pinned_acts"]["actions"]
      assert act["action"]["context"]["inputs"] == inputs
      assert act["prompt"]["open"]["context"]["inputs"] == inputs
      assert act["prompt"]["confirm"]["context"]["inputs"] == inputs

      assert act["prompt"]["confirm"]["context"]["values"] == %{
               "@path" => "/prompt/values/sign_off"
             }

      [button] = components["root"]["header"]["actions"]
      assert button["prompt"]["open"]["context"]["inputs"] == inputs
      assert button["prompt"]["confirm"]["context"]["inputs"] == inputs

      assert model["detail"]["visit"]["notes"] == @shown
      assert model["detail"]["visit"]["_pinned_act_sign_off"] == true
    end
  end

  describe "the prompt" do
    test "opens with what the act sends, and is filled from the record", %{visit: visit} do
      assert {:ok, messages} =
               call(SignOffUI, "prompt", visit, %{"inputs" => %{"shown_notes" => @shown}})

      assert written(messages, "/prompt/values/sign_off") == %{"reason" => "", "notes" => @shown}
      assert reread(visit).state == :planned
    end

    test "is refused where the act is not offered with what it sends", %{visit: visit} do
      assert {:error, messages} =
               call(SignOffUI, "prompt", visit, %{"inputs" => %{"shown_notes" => "Sealed"}})

      refute written(messages, "/prompt/values/sign_off")

      assert {:error, messages} =
               call(SignOffUI, "prompt", visit, %{
                 "action" => "sign_here",
                 "place" => "page_header",
                 "inputs" => %{"shown_notes" => "Sealed"}
               })

      refute written(messages, "/prompt/values/sign_off")
    end
  end

  describe "the act with its values and its inputs" do
    test "runs with both", %{visit: visit} do
      assert {:ok, messages} =
               call(SignOffUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => @shown},
                 "values" => %{"reason" => "Tenant away", "notes" => "Call first"}
               })

      visit = reread(visit)

      assert {visit.state, visit.dismiss_reason, visit.notes} ==
               {:dismissed, "Tenant away", "Call first"}

      assert Messages.feedback(messages)["kind"] == "success"
    end

    test "of the page header runs as the pinned one does", %{visit: visit} do
      assert {:ok, _messages} =
               call(SignOffUI, "page_action", visit, %{
                 "action" => "sign_here",
                 "place" => "page_header",
                 "inputs" => %{"shown_notes" => @shown},
                 "values" => %{"reason" => "Tenant away"}
               })

      assert reread(visit).state == :dismissed
    end

    test "is refused in the action's words, with no field label, when the record changed since it was shown",
         %{visit: visit} do
      Ash.update!(visit, %{notes: "Gate code 9902"}, authorize?: false)

      assert {:error, messages} =
               call(SignOffUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => @shown},
                 "values" => %{"reason" => "Tenant away", "notes" => "Call first"}
               })

      message = Messages.feedback(messages)["message"]
      assert message =~ "the notes changed since they were shown"
      refute message =~ "Shown notes"

      visit = reread(visit)
      assert {visit.state, visit.notes} == {:planned, "Gate code 9902"}
    end

    test "is refused where it is not offered with what it sends, whatever the values",
         %{visit: visit} do
      assert {:error, messages} =
               call(SignOffUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => "Sealed"},
                 "values" => %{"reason" => "Tenant away"}
               })

      assert Messages.response(messages)["error"]
      assert reread(visit).state == :planned
    end

    test "with a value the action refuses keeps the prompt, with the error on its field",
         %{visit: visit} do
      assert {:error, messages} =
               call(SignOffUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => @shown},
                 "values" => %{"reason" => "no"}
               })

      assert is_binary(written(messages, "/errors/reason"))
      assert reread(visit).state == :planned
    end

    test "takes no input from the values: what is not a prompt field is dropped", %{visit: visit} do
      assert {:error, _messages} =
               call(SignOffUI, "page_action", visit, %{
                 "values" => %{"reason" => "Tenant away", "shown_notes" => @shown}
               })

      assert reread(visit).state == :planned
    end
  end

  describe "a prompt that also asks for an argument the act sends" do
    test "never replaces it: what the act sends runs", %{visit: visit} do
      Ash.update!(visit, %{notes: "Gate code 9902"}, authorize?: false)

      # What was shown is stale, and the prompt's value is the record's now: refused.
      assert {:error, messages} =
               call(OverlapUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => @shown},
                 "values" => %{"reason" => "Tenant away", "shown_notes" => "Gate code 9902"}
               })

      assert written(messages, "/errors/shown_notes") =~ "the notes changed since they were shown"
      assert reread(visit).state == :planned

      # Sent with none, the prompt's value does not stand in for it.
      assert {:error, _messages} =
               call(OverlapUI, "page_action", visit, %{
                 "values" => %{"reason" => "Tenant away", "shown_notes" => "Gate code 9902"}
               })

      assert reread(visit).state == :planned

      # What was shown is the record's now, and the prompt's value is not: it runs.
      assert {:ok, _messages} =
               call(OverlapUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => "Gate code 9902"},
                 "values" => %{"reason" => "Tenant away", "shown_notes" => @shown}
               })

      assert reread(visit).state == :dismissed
    end

    test "nor lets the prompt's value open the act it would not be offered with",
         %{visit: visit} do
      assert {:error, _messages} =
               call(OverlapUI, "page_action", visit, %{
                 "inputs" => %{"shown_notes" => "Sealed"},
                 "values" => %{"reason" => "Tenant away", "shown_notes" => @shown}
               })

      assert reread(visit).state == :planned
    end
  end
end
