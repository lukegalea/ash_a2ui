defmodule AshA2ui.Hang4Test do
  use ExUnit.Case, async: false
  alias AshA2ui.Test.{Messages, SignupUI}

  test "action with on_form_submit callback in a bare task" do
    message = Messages.call("submit_form", "signup", %{"values" => %{"name" => "Ada"}})
    parent = self()

    spawn_link(fn ->
      opts = [
        actor: nil,
        tenant: nil,
        on_form_submit: fn record, action ->
          IO.puts("DBG callback ran")
          send(parent, {:form_submitted, record, action})
        end
      ]

      IO.puts("DBG action begin")
      result = AshA2ui.ActionHandler.handle(SignupUI, message, opts)
      IO.puts("DBG action done: #{inspect(outcome_of(result))}")
      send(parent, {:result, result})
    end)

    receive do
      {:form_submitted, record, action} -> IO.puts("DBG msg got: #{record.name} #{inspect(action)}")
    after
      5_000 -> flunk("no form_submitted message")
    end
  end

  defp outcome_of({outcome, _}), do: outcome
end
