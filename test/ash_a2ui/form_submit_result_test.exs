defmodule AshA2ui.FormSubmitResultTest do
  @moduledoc """
  A form's submit result: the success words its `success_from` and
  `success_messages` pick from the record its action returned, the stock
  words without them, the record handed to `:on_form_submit`, and the
  compile-time rules. The LiveView side is in `test/live_renderer_test.exs`.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case

  import ExUnit.CaptureIO

  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{Messages, Signup, SignupPlainUI, SignupUI}

  defp submit(ui, name, opts \\ []) do
    surface = AshA2ui.ResolvedView.surface_id(ui)
    message = Messages.call("submit_form", surface, %{"values" => %{"name" => name}})
    ActionHandler.handle(ui, message, [authorize?: false] ++ opts)
  end

  @doc false
  def translate("Registered.", _bindings, "fr"), do: "Inscrit."
  def translate(_msgid, _bindings, _locale), do: nil

  describe "the success words" do
    test "follow the value the result's metadata holds" do
      assert {:ok, messages} = submit(SignupUI, "Grace")
      assert %{"kind" => "success", "message" => "Registered."} = Messages.feedback(messages)

      assert {:ok, messages} = submit(SignupUI, "Ada")
      assert Messages.feedback(messages)["message"] == "Already registered."
    end

    test "are translated in the metadata domain" do
      assert {:ok, messages} =
               submit(SignupUI, "Grace", locale: "fr", gettext_fn: {__MODULE__, :translate})

      assert Messages.feedback(messages)["message"] == "Inscrit."
    end

    test "are the stock words without a declaration" do
      assert {:ok, messages} = submit(SignupPlainUI, "Grace")
      assert Messages.feedback(messages)["message"] == "Created successfully."
    end
  end

  describe ":on_form_submit" do
    test "gets the record the action returned, metadata and all, and the action" do
      test_pid = self()
      callback = fn record, action -> send(test_pid, {:submitted, record, action}) end

      assert {:ok, _messages} = submit(SignupUI, "Ada", on_form_submit: callback)
      assert_received {:submitted, %Signup{name: "Ada"} = record, :register}
      assert record.__metadata__[:outcome] == :existing
    end

    test "is never called for a refused submit" do
      test_pid = self()
      callback = fn record, action -> send(test_pid, {:submitted, record, action}) end

      assert {:error, _messages} = submit(SignupUI, "", on_form_submit: callback)
      refute_received {:submitted, _record, _action}
    end
  end

  describe "the verifier" do
    defp compile_ui(form) do
      name = "AshA2ui.Test.FormSubmitVerifier#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        try do
          Code.compile_string("""
          defmodule #{name} do
            @moduledoc false
            use AshA2ui.Standalone

            a2ui do
              for_resource AshA2ui.Test.Signup
          #{form}
            end
          end
          """)
        rescue
          error -> IO.puts(:stderr, Exception.message(error))
        end
      end)
    end

    test "refuses success_messages without success_from, and the other way round" do
      assert compile_ui("""
             component :form do
               create_action :register
               success_messages created: "Registered."
             end
             """) =~ "success_messages needs success_from"

      assert compile_ui("""
             component :form do
               create_action :register
               success_from :outcome
             end
             """) =~ "success_from needs success_messages"
    end

    test "refuses them off a form" do
      assert compile_ui("""
             component :table do
               fields [:name]
               success_from :outcome
               success_messages created: "Registered."
             end
             """) =~ "only valid on a :form component"
    end
  end
end
