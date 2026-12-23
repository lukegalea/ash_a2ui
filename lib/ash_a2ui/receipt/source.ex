defmodule AshA2ui.Receipt.Source do
  @moduledoc """
  Where a `:receipt` component's receipts come from (see `AshA2ui.Receipt`).

      defmodule MyApp.ReceiptSource do
        @behaviour AshA2ui.Receipt.Source

        @impl true
        def explain("score/" <> id, opts) do
          case MyApp.Scores.explain_score(id, actor: opts[:actor], tenant: opts[:tenant]) do
            {:ok, explanation} -> {:ok, MyApp.Receipts.from(explanation)}
            {:error, _reason} -> {:error, MyApp.Receipts.nothing_read("score/" <> id)}
          end
        end
      end

  The address is whatever the host uses to name one value. It came from a
  browser: it says which value is asked about, and gives no right to read
  it. Read as `opts[:actor]` and `opts[:tenant]`, as of `opts[:as_of]`
  (`nil` is now). In a world that is not the live one `opts[:world]` is that
  world, and a source is only asked when it is an `AshA2ui.World.Source`.

  Say what is not known. A step that could not be read, was never recorded or
  has been erased is a step with a `gap`, not a step that is left out. An
  answer that was cut short says so with `cut?`. A value the reader may not
  see is `:masked`.

  `{:error, receipt}` is a receipt that could not be read to the end: what it
  holds is drawn under words that say so. An exception, an exit or an answer
  that is no receipt is drawn as a failure with no steps, and the reason is
  logged and not shown.
  """

  @doc "The receipt of the value at `address`."
  @callback explain(address :: String.t(), opts :: keyword) ::
              {:ok, AshA2ui.Receipt.t()} | {:error, AshA2ui.Receipt.t()}
end
