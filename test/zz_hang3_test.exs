defmodule AshA2ui.Hang3Test do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  alias AshA2ui.Test.Messages
  @endpoint AshA2ui.Test.Endpoint

  test "submit delivers, given time" do
    conn = Plug.Test.init_test_session(build_conn(), %{})
    {:ok, view, _html} = live(conn, "/live-renderer/form-submit")
    assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

    render_hook(view, "a2ui:message", Messages.call("submit_form", "signup", %{"values" => %{"name" => "Ada"}}))

    receive do
      {:form_submitted, record, :register} ->
        IO.puts("DBG DELIVERED: #{record.name}")
    after
      8_000 -> IO.puts("DBG NEVER DELIVERED")
    end
  end
end
