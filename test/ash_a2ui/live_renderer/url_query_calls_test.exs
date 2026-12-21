# Phoenix-only: under NO_PHOENIX the LiveRenderer is not compiled (see test/live_renderer_test.exs).
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRenderer.UrlQueryCallsTest do
    use ExUnit.Case, async: true

    # The pure half of `query_in_url`'s patch handling: which `query` calls an
    # address asks for. (The LiveView half is test/live_renderer_test.exs's
    # "query_in_url: the address and the surface agree".)
    alias AshA2ui.LiveRenderer
    alias AshA2ui.Test.{BulkCardsUI, MinimalUI, RowsTableUI}

    @ui MinimalUI

    # `calls/2`: the `query` contexts a set of calls asks for.
    defp contexts(calls) do
      Enum.map(calls, fn %{
                           "callAgentFunction" => %{
                             "callFunction" => %{"args" => %{"context" => context}}
                           }
                         } ->
        context
      end)
    end

    test "the named-table address alias: q[table][...] on a single-table surface named table" do
      calls =
        LiveRenderer.url_query_calls(@ui, %{"page" => 1}, %{
          "q" => %{"table" => %{"preset" => "archived"}}
        })

      assert [%{"callAgentFunction" => _}] = calls
      assert [%{"query" => %{"preset" => "archived"}}] = contexts(calls)
    end

    test "the alias coerces the values it unwraps (page \"2\" is 2)" do
      [context] =
        contexts(
          LiveRenderer.url_query_calls(@ui, %{"page" => 1}, %{
            "q" => %{"table" => %{"page" => "2"}}
          })
        )

      assert context == %{"query" => %{"page" => 2}}
    end

    test "the alias uses the table's own name, not any name" do
      assert [%{"query" => %{"search" => "x"}}] =
               contexts(
                 LiveRenderer.url_query_calls(RowsTableUI, %{"page" => 1}, %{
                   "q" => %{"rows" => %{"search" => "x"}}
                 })
               )

      # `table` is not this surface's table: the alias does not apply, and
      # the key is read as query state, not as the table's wrapper.
      assert [%{"query" => %{"table" => %{"search" => "x"}}}] =
               contexts(
                 LiveRenderer.url_query_calls(RowsTableUI, %{"page" => 1}, %{
                   "q" => %{"table" => %{"search" => "x"}}
                 })
               )
    end

    test "an address with the table's name plus another key is not aliased" do
      context =
        contexts(
          LiveRenderer.url_query_calls(@ui, %{"page" => 1}, %{
            "q" => %{"table" => %{"page" => "2"}, "search" => "x"}
          })
        )

      # Read flat, as today: the `table` key is query state, not a wrapper.
      assert [%{"query" => %{"table" => %{"page" => 2}, "search" => "x"}}] = context
    end

    test "a multi-table surface keeps q[table] per table and ignores a flat q" do
      tracked = %{"inbox" => %{"page" => 1}, "everything" => %{"page" => 1, "search" => "x"}}

      calls =
        LiveRenderer.url_query_calls(BulkCardsUI, tracked, %{
          "q" => %{"inbox" => %{"page" => "2"}, "everything" => %{"page" => "1"}}
        })

      assert [%{"component" => "inbox", "query" => %{"page" => 2}}] = contexts(calls)

      # Even a lone named table is not aliased on a multi-table surface.
      assert [%{"component" => "inbox", "query" => %{"page" => 2}}] =
               contexts(
                 LiveRenderer.url_query_calls(BulkCardsUI, tracked, %{
                   "q" => %{"inbox" => %{"page" => "2"}}
                 })
               )

      # A flat q names no table: dropped, as today.
      assert LiveRenderer.url_query_calls(BulkCardsUI, tracked, %{"q" => %{"page" => "2"}}) == []
    end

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
