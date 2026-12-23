# Phoenix-only: under NO_PHOENIX the LiveRenderer and the test endpoint do not
# exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.StockLive do
    @moduledoc false

    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.Stock.ManyUI,
      read_errors: :show,
      actor_fn: &__MODULE__.keeper/1,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["stock"]],
      refresh_debounce_ms: 0

    def keeper(_socket), do: %{id: "k", role: :keeper}
  end

  defmodule AshA2ui.ReadErrorsLiveTest do
    @moduledoc "`read_errors: :show` reaches every read of a page: the first, one after a broadcast and a query."

    # Not async: what fails is global.
    use ExUnit.Case, async: false

    import ExUnit.CaptureLog
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias Ash.DataLayer.Ets
    alias AshA2ui.Test.{Messages, Stock, StockLive, Surface}

    @endpoint AshA2ui.Test.Endpoint
    @broken {:error, %RuntimeError{message: "the disk of shelf 9 is full"}}

    setup do
      Stock.recover()
      Ash.create!(Stock.Item, %{name: "Anvil"}, authorize?: false)

      on_exit(fn ->
        Stock.recover()
        Ets.stop(Stock.Item)
      end)
    end

    defp sent do
      assert_receive {_ref, {:push_event, "a2ui:messages", %{messages: messages}}}, 1_000
      messages
    end

    test "the first read, a refresh and a query" do
      {_result, log} =
        with_log(fn ->
          Stock.fail(:late, @broken)
          {:ok, view, _html} = live_isolated(build_conn(), StockLive)
          model = Surface.data_model(sent())
          assert [%{"name" => "Anvil"}] = model["records"]["listed"]
          assert %{"_read_failed_late" => true, "_read_failed_listed" => false} = model

          Stock.recover()
          Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "stock", :changed)
          model = Surface.written(sent())
          assert [%{"name" => "Anvil"}] = model["records"]["late"]
          assert model["_read_failed_late"] == false

          Stock.fail(:late, @broken)
          Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "stock", :changed)
          model = Surface.written(sent())
          assert model["records"]["late"] == []
          assert model["_read_failed_late"] == true

          ask = %{"component" => "checks", "query" => %{}}
          render_hook(view, "a2ui:message", Messages.call("query", "stock_many", ask))
          assert Messages.response(sent())["error"]["message"] =~ "could not be read"
        end)

      assert log =~ "could not be read"
    end
  end
end
