defmodule AshA2ui.FormSubmitTest do
  @moduledoc """
  A form's submit as the person goes through it (`AshA2ui.FormSubmit`,
  admin catalog 3.100): what the admin actionBar carries for it, the
  required paths in the panel, the failure's own words a failed submit
  writes, the metadata it extracts, and the compile-time rules.
  """

  # Not async: capture_io(:stderr) (Warnings.capture) captures the global
  # standard error device, and capture_log the global logger.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias AshA2ui.ActionHandler
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{DocketUI, Messages, SchemaHelper, Sending, SendingUI, Warnings}

  @owner %{id: "owner"}

  defp sending!(attrs \\ %{}) do
    Sending
    |> Ash.Changeset.for_create(
      :create,
      Map.merge(%{title: "Window cleaning", owner_id: "owner"}, attrs)
    )
    |> Ash.create!(authorize?: false)
  end

  defp build(ui, catalog, context_state) do
    [%{"createSurface" => surface} = message] =
      AshA2ui.Info.build_surface(ui,
        catalog: catalog,
        actor: @owner,
        context_state: context_state,
        page: %{"contract" => "/contracts/42"}
      )

    {message, surface}
  end

  defp state(record),
    do: AshA2ui.Info.context_state_for(SendingUI, %{"sending" => record.id}, actor: @owner)

  defp component(surface, id), do: Enum.find(surface["components"], &(&1["id"] == id))

  defp writes(messages, path) do
    for %{"updateDataModel" => %{"path" => ^path, "value" => value}} <- messages, do: value
  end

  defp paths(messages) do
    for %{"updateDataModel" => %{"path" => path}} <- messages, do: path
  end

  defp submit(record, values) do
    context = %{
      "values" => values,
      "contexts" => %{"sending" => %{"value" => record.id, "label" => record.title}}
    }

    ActionHandler.handle(SendingUI, Messages.call("submit_form", "sending", context),
      actor: @owner
    )
  end

  @signers %{
    "vendor_signer_name" => "Tom Becker",
    "vendor_signer_email" => "tom@clearview.ca",
    "pmc_signer_name" => "Marcus Chen"
  }

  describe "the admin action bar" do
    test "carries the declared dialogs, the way out, the pin and the required paths" do
      record = sending!()
      {message, surface} = build(SendingUI, :admin_v1, state(record))
      SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

      bar = component(surface, "action_bar")

      assert bar["confirm"] == %{
               "title" => "Send for signature?",
               "body" =>
                 "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract.",
               "cancelLabel" => "Cancel"
             }

      assert bar["submitWorking"] == %{
               "title" => "Sending for signature",
               "body" => "Sending the contract to %{vendor_signer_name} and %{pmc_signer_name}…"
             }

      assert bar["submitFailed"] == %{
               "title" => "Couldn't send for signature",
               "body" => "Nothing was sent. Your signers and message are still here.",
               "retryLabel" => "Try again",
               "backLabel" => "Cancel",
               "messagePath" => "/ui/panel/failed_message"
             }

      assert bar["cancel"] == %{
               "label" => "Cancel",
               "href" => "/contracts",
               "pagePath" => "/page/contract",
               "live" => "navigate"
             }

      assert bar["pinned"] == true
      assert bar["required"] == %{"@path" => "/ui/panel/required"}
      assert bar["children"] == []

      # the fields the action refuses empty, in the form's order; the
      # optional message is not one
      assert surface["dataModel"]["ui"]["panel"]["required"] == [
               "/form/vendor_signer_name",
               "/form/vendor_signer_email",
               "/form/pmc_signer_name"
             ]
    end

    test "a form without them keeps its wire" do
      docket =
        AshA2ui.Test.Docket
        |> Ash.Changeset.for_create(:create, %{title: "First", owner_id: "owner"})
        |> Ash.create!(authorize?: false)

      state = AshA2ui.Info.context_state_for(DocketUI, %{"docket" => docket.id}, actor: @owner)

      [%{"createSurface" => surface}] =
        AshA2ui.Info.build_surface(DocketUI,
          catalog: :admin_v1,
          actor: @owner,
          context_state: state
        )

      bar = component(surface, "action_bar")

      for key <- ~w(confirm submitWorking submitFailed cancel pinned required),
          do: refute(Map.has_key?(bar, key), "#{key} is sent undeclared")

      refute Map.has_key?(surface["dataModel"]["ui"]["panel"], "required")
    end

    test "the basic catalog draws none of it" do
      {message, surface} = build(SendingUI, :basic, state(sending!()))
      SchemaHelper.assert_valid_agent_message(message, catalogs: Messages.catalogs())

      refute component(surface, "action_bar")
      assert component(surface, "form_submit_button")
    end

    test "the words are translated, each %{field} kept for the renderer" do
      [%{"createSurface" => surface}] =
        AshA2ui.Info.build_surface(SendingUI,
          catalog: :admin_v1,
          actor: @owner,
          context_state: state(sending!()),
          gettext_fn: {AshA2ui.Test.PseudoLocale, :translate}
        )

      bar = component(surface, "action_bar")

      assert bar["confirm"]["body"] ==
               "⟦%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract.⟧"

      assert bar["confirm"]["cancelLabel"] == "⟦Cancel⟧"
      assert bar["submitFailed"]["backLabel"] == "⟦Cancel⟧"
      assert bar["cancel"]["label"] == "⟦Cancel⟧"
    end
  end

  describe "the fixture the JS tests draw" do
    @fixture "test/fixtures/form_submit/surface.json"

    # Set `UPDATE_FIXTURES=1` to rewrite it from the encoder.
    test "is the encoder's output" do
      record =
        Sending
        |> Ash.Changeset.for_create(:create, %{title: "Window cleaning", owner_id: "owner"})
        |> Ash.Changeset.force_change_attribute(:id, "8d0e7a52-3c56-4b5f-9a43-2f1d8a0c7e11")
        |> Ash.create!(authorize?: false)

      {message, _surface} = build(SendingUI, :admin_v1, state(record))

      if System.get_env("UPDATE_FIXTURES") do
        File.mkdir_p!(Path.dirname(@fixture))
        File.write!(@fixture, Jason.encode_to_iodata!(message, pretty: true))
      end

      assert Jason.decode!(Jason.encode!(message)) == @fixture |> File.read!() |> Jason.decode!()
    end
  end

  describe "a failed submit" do
    test "a refusal in words for the person is the failed dialog's body, written before the outcome" do
      record = sending!()

      assert {:error, messages} = submit(record, Map.put(@signers, "message", "refuse"))
      assert writes(messages, "/ui/panel/failed_message") == ["This contract was already sent."]
      assert Messages.feedback(messages)["code"] == "ACTION_FAILED"

      [failed_at, outcome_at] =
        Enum.map(["/ui/panel/failed_message", "/ui/feedback"], fn path ->
          Enum.find_index(paths(messages), &(&1 == path))
        end)

      assert failed_at < outcome_at
    end

    test "an internal error leaves the declared body, and is only logged" do
      log =
        capture_log(fn ->
          assert {:error, messages} = submit(sending!(), Map.put(@signers, "message", "crash"))
          assert writes(messages, "/ui/panel/failed_message") == [""]
          assert Messages.feedback(messages)["message"] == "The action failed."
        end)

      assert log =~ "secret row 42"
    end

    test "a field's error lands on the field, with no words for the dialog" do
      assert {:error, messages} =
               submit(sending!(), Map.put(@signers, "vendor_signer_email", "tom"))

      assert Messages.feedback(messages)["code"] == "VALIDATION_FAILED"
      assert writes(messages, "/errors/vendor_signer_email") == ["is not an email address"]
      assert writes(messages, "/ui/panel/failed_message") == [""]
    end

    test "a success sends the form and writes no failure" do
      record = sending!()
      assert {:ok, messages} = submit(record, @signers)
      assert Messages.feedback(messages)["kind"] == "success"
      assert writes(messages, "/ui/panel/failed_message") == []
      assert Ash.get!(Sending, record.id, authorize?: false).status == "sent"
    end
  end

  test "the dialogs' and the link's words are extracted as metadata" do
    msgids =
      SendingUI
      |> Metadata.surface_messages()
      |> MapSet.new(&elem(&1, 1))

    for text <- [
          "Send for signature?",
          "%{vendor_signer_name} and %{pmc_signer_name} will each get an email to sign the contract.",
          "Sending for signature",
          "Couldn't send for signature",
          "Nothing was sent. Your signers and message are still here."
        ],
        do: assert(MapSet.member?(msgids, text), "#{inspect(text)} is not extracted")
  end

  describe "the compile-time rules" do
    defp compile_ui(body) do
      name = "AshA2ui.FormSubmitTest.Ui#{System.unique_integer([:positive])}"

      Warnings.capture(fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Sending
          #{body}
            end
          end
          """)
        rescue
          error -> IO.warn(Exception.message(error), [])
        end
      end)
    end

    defp form(opts) do
      """
      component :form do
        update_action :send_out
        fields [:vendor_signer_name, :vendor_signer_email, :pmc_signer_name, :message]
        #{opts}
      end
      """
    end

    test "a sound form compiles" do
      assert compile_ui(
               form("""
               submit_while_empty false
               pin_action_bar true
               cancel_link do
                 href "/contracts"
               end
               confirm_submit do
                 title "Send to %{vendor_signer_name}?"
               end
               """)
             ) == ""
    end

    test "a non-nil attribute an update accepts holds the submit: a form sends it, empty, as nil" do
      assert compile_ui("""
             component :form do
               update_action :rename
               fields [:title]
               submit_while_empty false
             end
             """) == ""

      assert AshA2ui.RequiredInput.fields(Sending, :rename, [:title]) == [:title]

      rename = Ash.Resource.Info.action(Sending, :rename)

      refute AshA2ui.RequiredInput.required?(Sending, rename, :title),
             "a prompt leaves the input out, so its field is not required"
    end

    test "rejects unsound declarations" do
      cases = [
        {"""
         component :table do
           fields [:title]
           pin_action_bar true
         end
         """, ~r/pin_action_bar is only valid on a :form component, not on :table/},
        {"""
         component :table do
           fields [:title]
           confirm_submit do
             title "Sure?"
           end
         end
         """, ~r/confirm_submit is only valid on a :form component/},
        {form("""
         confirm_submit do
           title "Send to %{signer}?"
         end
         """), ~r/confirm_submit title names %\{signer\}, which is not a field of the form/},
        {form("""
         submit_working do
           title "Sending"
           body "To %{owner_id}…"
         end
         """), ~r/submit_working body names %\{owner_id\}, which is not a field of the form/},
        {form("""
         submit_failed do
           title "  "
         end
         """), ~r/submit_failed has a blank title/},
        {form("""
         cancel_link do
           label "Back"
         end
         """), ~r/cancel_link needs an address: href, page, or both/},
        {"""
         component :form do
           update_action :send_out
           fields [:message]
           submit_while_empty false
         end
         """, ~r/:send_out refuses none of the form's fields empty/}
      ]

      for {body, expected} <- cases do
        assert compile_ui(body) =~ expected, "expected #{inspect(expected)} for:\n#{body}"
      end
    end
  end
end
