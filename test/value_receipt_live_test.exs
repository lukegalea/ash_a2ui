# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.ValueReceiptLiveTest do
    use ExUnit.Case, async: true

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias AshA2ui.Test.{Messages, Surface}
    alias Plug.Conn.Query

    @endpoint AshA2ui.Test.Endpoint
    @path "/live-renderer/value-receipt"
    # An address is any text: what it holds does not end up elsewhere.
    @address "score/1?as_of=x&y=%2F #é"

    defp open(path) do
      conn = Plug.Test.init_test_session(build_conn(), %{})
      {:ok, view, _html} = live(conn, path)
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
      {view, Surface.data_model(messages)["receipt"]["receipt"]}
    end

    defp send_call(view, name, context) do
      render_hook(view, "a2ui:message", Messages.call(name, "receipt_drawer", context))
      assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

      Enum.find_value(messages, fn
        %{"updateDataModel" => %{"path" => "/receipt/receipt", "value" => value}} -> value
        _other -> nil
      end)
    end

    test "a chosen value is in the address, which opens the same receipt" do
      {view, state} = open(@path)
      assert state["status"] == "none"

      chosen = send_call(view, "context_select", %{"context" => "receipt", "value" => @address})
      assert %{"status" => "complete", "address" => @address} = chosen

      path = assert_patch(view)

      assert %{"ctx" => %{"receipt" => @address}} =
               path |> URI.parse() |> Map.fetch!(:query) |> Query.decode()

      {_view, opened} = open(path)
      assert opened == chosen
    end

    test "closing takes it out again" do
      {view, state} = open(@path <> "?" <> Query.encode(ctx: %{receipt: @address}))
      assert state["address"] == @address

      contexts = %{"receipt" => %{"value" => @address, "label" => "", "search" => ""}}

      closed =
        send_call(view, "context_clear", %{"context" => "receipt", "contexts" => contexts})

      assert closed["status"] == "none"
      assert assert_patch(view) == @path
    end

    test "an address that names nothing is no receipt" do
      for query <- ["ctx[receipt]=", "ctx[receipt][x]=1", "ctx=1"] do
        assert {_view, %{"status" => "none"}} = open(@path <> "?" <> query)
      end
    end
  end
end
