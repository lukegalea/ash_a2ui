defmodule AshA2ui.FormStartAndRequiredTest do
  @moduledoc """
  Admin catalog 3.103: a form's inputs start with a value (`AshA2ui.StartValue`)
  and a form may mark a field required though its action takes it optional
  (`AshA2ui.FormSubmit`); a form may name any argument of its actions, not
  only a file one. The wire, the form's state, the submit and the
  compile-time rules.
  """

  use ExUnit.Case, async: true

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, ContextForm, ResolvedView}

  alias AshA2ui.Test.{
    Envelope,
    EnvelopeOpenUI,
    EnvelopeSendUI,
    EnvelopeTableUI,
    Messages,
    SchemaHelper,
    Warnings
  }

  setup do
    on_exit(fn -> Ets.stop(Envelope) end)

    envelope =
      Ash.create!(Envelope, %{title: "Lease", owner_email: "owner@example.test"},
        action: :open,
        authorize?: false
      )

    %{envelope: envelope}
  end

  defp selected(envelope),
    do: %{"envelope" => %{"search" => "", "value" => envelope.id, "label" => envelope.title}}

  defp send_surface(catalog, envelope) do
    [message] =
      AshA2ui.Info.build_surface(EnvelopeSendUI,
        catalog: catalog,
        authorize?: false,
        context_state: selected(envelope)
      )

    catalogs = if catalog == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    %{"createSurface" => surface} = message
    {Map.new(surface["components"], &{&1["id"], &1}), surface["dataModel"]}
  end

  describe "a form over plain arguments" do
    test "compiles: a form may name any argument of its action" do
      out =
        Warnings.capture(fn ->
          defmodule PlainArgumentsUI do
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Envelope

              component :form do
                update_action :send
                fields [:signer_name, :signer_email, :message, :reminders]
              end
            end
          end
        end)

      refute out =~ "unknown field"
    end

    test "submits its arguments to the action", %{envelope: envelope} do
      {:ok, messages} =
        ActionHandler.handle(
          EnvelopeSendUI,
          Messages.call("submit_form", "envelope_send", %{
            "values" => %{
              "signer_name" => "Vera Synthetic",
              "signer_email" => "vera@example.test",
              "message" => "Please sign.",
              "reminders" => false
            },
            "recordId" => nil,
            "contexts" => %{"envelope" => %{"value" => envelope.id}}
          }),
          authorize?: false
        )

      assert Enum.any?(
               messages,
               &match?(
                 %{
                   "updateDataModel" => %{
                     "path" => "/ui/feedback",
                     "value" => %{"kind" => "success"}
                   }
                 },
                 &1
               )
             )

      stored = Ash.get!(Envelope, envelope.id, authorize?: false)

      assert {stored.sent_to, stored.sent_message, stored.reminders} ==
               {"vera@example.test", "Please sign.", false}
    end
  end

  describe "start values" do
    test "an edit form's argument starts from the record's field, and a switch from its argument's default",
         %{envelope: envelope} do
      {_components, model} = send_surface(:admin_v1, envelope)

      assert model["form"]["signer_email"] == "owner@example.test"
      assert model["form"]["reminders"] == true
      assert model["form"]["signer_name"] in [nil, ""]
      assert model["form"]["message"] in [nil, ""]
    end

    test "the context form's state carries them too", %{envelope: envelope} do
      view = ResolvedView.resolve(EnvelopeSendUI)
      record = Ash.load!(envelope, ResolvedView.form_loads(view), authorize?: false)

      assert %{"signer_email" => "owner@example.test", "reminders" => true} =
               ContextForm.state(view, record)["/form"]
    end

    test "a create form starts with a declared default and a value default, never a function's" do
      [message] = AshA2ui.Info.build_surface(EnvelopeOpenUI, authorize?: false)
      %{"createSurface" => %{"dataModel" => %{"form" => form}}} = message

      assert form["title"] == "Untitled envelope"
      assert form["copies"] == 2
      refute Map.has_key?(form, "stamp")
    end

    test "an edit form never starts over a value the record holds", %{envelope: envelope} do
      {:ok, messages} =
        ActionHandler.handle(
          EnvelopeTableUI,
          Messages.call("start_edit", "envelope_table", %{"recordId" => envelope.id}),
          authorize?: false
        )

      form =
        Enum.find_value(messages, fn
          %{"updateDataModel" => %{"path" => "/form", "value" => value}} -> value
          _other -> nil
        end)

      assert form["title"] == "Lease"

      [message] = AshA2ui.Info.build_surface(EnvelopeTableUI, authorize?: false)
      assert message["createSurface"]["dataModel"]["form"]["title"] == "Untitled envelope"
    end

    test "an untouched switch sends what it shows", %{envelope: envelope} do
      {_components, model} = send_surface(:admin_v1, envelope)

      {:ok, _messages} =
        ActionHandler.handle(
          EnvelopeSendUI,
          Messages.call("submit_form", "envelope_send", %{
            "values" => Map.merge(model["form"], %{"signer_name" => "Vera Synthetic"}),
            "recordId" => nil,
            "contexts" => %{"envelope" => %{"value" => envelope.id}}
          }),
          authorize?: false
        )

      stored = Ash.get!(Envelope, envelope.id, authorize?: false)
      assert {stored.sent_to, stored.reminders} == {"owner@example.test", true}
    end

    test "a field starts from a field of the resource" do
      out =
        Warnings.capture(fn ->
          defmodule UnknownStartUI do
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Envelope

              component :form do
                update_action :send
                fields [:signer_email]
              end

              argument :signer_email do
                default_from :no_such_field
              end
            end
          end
        end)

      assert out =~ "starts from :no_such_field"
    end
  end

  describe "a field marked required" do
    test "holds the submit while it is empty, with the action's own required fields",
         %{envelope: envelope} do
      {_components, model} = send_surface(:admin_v1, envelope)

      assert model["ui"]["panel"]["required"] == [
               "/form/signer_name",
               "/form/signer_email",
               "/form/reminders"
             ]
    end

    test "says so on its admin TextField; the basic catalog draws none", %{envelope: envelope} do
      {components, _model} = send_surface(:admin_v1, envelope)

      assert components["form_input_signer_name"]["required"] == true
      assert components["form_input_signer_email"]["required"] == true
      refute Map.has_key?(components["form_input_message"], "required")
      # a switch marked required carries no mark: only TextField declares it
      # (send_surface checks the payload against the catalogs' schemas)
      refute Map.has_key?(components["form_input_reminders"], "required")

      {basic, _model} = send_surface(:basic, envelope)
      refute Map.has_key?(basic["form_input_signer_name"], "required")
    end

    test "the action stays the rule: an empty one is refused at its field by the action",
         %{envelope: envelope} do
      {:error, messages} =
        ActionHandler.handle(
          EnvelopeSendUI,
          Messages.call("submit_form", "envelope_send", %{
            "values" => %{"signer_name" => "", "signer_email" => "", "reminders" => true},
            "recordId" => nil,
            "contexts" => %{"envelope" => %{"value" => envelope.id}}
          }),
          authorize?: false
        )

      assert Enum.any?(
               messages,
               &match?(%{"updateDataModel" => %{"path" => "/errors/signer_email"}}, &1)
             )

      assert Ash.get!(Envelope, envelope.id, authorize?: false).sent_to == nil
    end
  end
end
