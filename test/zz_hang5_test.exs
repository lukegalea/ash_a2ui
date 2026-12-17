defmodule AshA2ui.Hang5Test do
  use ExUnit.Case, async: false
  alias AshA2ui.Test.{Messages, SignupUI}

  test "stack of hung action" do
    message = Messages.call("submit_form", "signup", %{"values" => %{"name" => "Ada"}})
    parent = self()

    pid =
      spawn(fn ->
        opts = [actor: nil, tenant: nil, on_form_submit: fn record, action -> send(parent, {:cb, record, action}) end]
        result = AshA2ui.ActionHandler.handle(SignupUI, message, opts)
        send(parent, {:result, result})
      end)

    Process.sleep(2_000)

    case Process.info(pid, :current_function) do
      {:current_function, cur} ->
        IO.puts("DBG hung at: #{inspect(cur)}")
        {:stacktrace, {_, _, _, frame}} = Process.info(pid, :stacktrace)
        Enum.take(frame, 15) |> Enum.each(&IO.puts("   " <> inspect(&1)))

      nil ->
        IO.puts("DBG process exited")
    end

    assert true
  end
end
