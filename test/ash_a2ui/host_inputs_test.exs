defmodule AshA2ui.HostInputsTest do
  @moduledoc """
  Inputs the host supplies to an action (`AshA2ui.ActionHandler.handle/3`'s
  `:inputs`): merged into the form's action on the server, over the
  client's values, for that action only. A carried document's are in
  `test/ash_a2ui/editable_document/editable_document_test.exs`, the
  LiveView's `inputs_fn` in `test/live_renderer_test.exs`.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.ActionHandler
  alias AshA2ui.Test.{Messages, Receipt, ReceiptUI}

  defp submit(values, opts) do
    message = Messages.call("submit_form", "receipt", %{"values" => values})
    ActionHandler.handle(ReceiptUI, message, [authorize?: false] ++ opts)
  end

  defp receipt!(title), do: Enum.find(Ash.read!(Receipt), &(&1.title == title))

  test "the form's action gets the host's inputs" do
    assert {:ok, _messages} =
             submit(%{"title" => "One"}, inputs: %{file_receipt: %{channel: "counter"}})

    assert receipt!("One").channel == "counter"
  end

  test "a value the client sends under the same key never wins" do
    assert {:ok, _messages} =
             submit(%{"title" => "Two", "channel" => "forged"},
               inputs: %{file_receipt: %{channel: "counter"}}
             )

    assert receipt!("Two").channel == "counter"
  end

  test "another action's inputs are not the form's" do
    assert {:ok, _messages} = submit(%{"title" => "Three"}, inputs: %{other: %{channel: "x"}})
    assert receipt!("Three").channel == nil
  end

  test "inputs not keyed by action and atom are refused" do
    assert_raise ArgumentError, ~r/keyed by atoms/, fn ->
      submit(%{"title" => "Five"}, inputs: %{file_receipt: %{"channel" => "x"}})
    end

    assert_raise ArgumentError, ~r/must map action names/, fn ->
      submit(%{"title" => "Five"}, inputs: %{"file_receipt" => %{channel: "x"}})
    end
  end
end
