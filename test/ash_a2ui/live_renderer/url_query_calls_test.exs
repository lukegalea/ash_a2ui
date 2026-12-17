# Phoenix-only: under NO_PHOENIX the LiveRenderer is not compiled (see test/live_renderer_test.exs).
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRenderer.UrlQueryCallsTest do
    use ExUnit.Case, async: true

    # The pure half of `query_in_url`'s patch handling: which `query` calls an
    # address asks for. (The LiveView half is test/live_renderer_test.exs's
    # "query_in_url: the address and the surface agree".)
    alias AshA2ui.LiveRenderer
    alias AshA2ui.Test.MinimalUI

    @ui MinimalUI

    test "a bare address names nothing: no call" do
      assert LiveRenderer.url_query_calls(@ui, %{"page" => 1, "search" => "alp"}, %{}) == []
      assert LiveRenderer.url_query_calls(@ui, %{"page" => 1}, %{"q" => %{"page" => "1"}}) == []
    end

    test "a single-table surface: the address's q is the query, no component named" do
      [call] = LiveRenderer.url_query_calls(@ui, %{"page" => 1}, %{"q" => %{"page" => "2"}})

      assert %{
               "callAgentFunction" => %{
                 "callFunction" => %{"args" => %{"name" => "query", "context" => context}}
               }
             } =
               call

      assert context == %{"query" => %{"page" => 2}}
      refute Map.has_key?(context, "component")
    end

    test "a multi-table surface: one call per table the address names, with the component" do
      tracked = %{
        "table" => %{"page" => 1},
        "lifecycle" => %{"page" => 1, "search" => "x"}
      }

      calls =
        LiveRenderer.url_query_calls(@ui, tracked, %{
          "q" => %{"table" => %{"page" => "2"}, "lifecycle" => %{"page" => "1"}}
        })

      assert [%{"callAgentFunction" => %{"callFunction" => %{"args" => %{"context" => context}}}}] =
               calls

      assert context["component"] == "table"
      assert context["query"] == %{"page" => 2}
    end

    test "a table the address does not name is left alone" do
      tracked = %{"table" => %{"page" => 1}, "lifecycle" => %{"page" => 4}}

      assert LiveRenderer.url_query_calls(@ui, tracked, %{"q" => %{"table" => %{"page" => "2"}}}) !=
               []

      tracked = %{"table" => %{"page" => 2}, "lifecycle" => %{"page" => 4}}

      assert LiveRenderer.url_query_calls(@ui, tracked, %{"q" => %{"table" => %{"page" => "2"}}}) ==
               []
    end

    test "anything but a map of tracked state and params asks for nothing" do
      assert LiveRenderer.url_query_calls(@ui, nil, %{}) == []
      assert LiveRenderer.url_query_calls(@ui, %{"page" => 1}, nil) == []
    end
  end
end
