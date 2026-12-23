defmodule AshA2ui.LogTail.Source do
  @moduledoc """
  The host side of a `:log_tail` component: the newest lines of a log, and
  what says that there are newer ones.

      defmodule MyApp.RunLog do
        @behaviour AshA2ui.LogTail.Source

        @impl true
        def tail(%{contexts: %{run: run_id}}, opts) do
          scope = Keyword.take(opts, [:actor, :tenant])

          case MyApp.Runs.list_lines(run_id, opts[:cursor], opts[:limit], scope) do
            {:ok, lines} -> {:ok, %{lines: lines, cursor: last_id(lines) || opts[:cursor]}}
            {:error, reason} -> {:error, reason}
          end
        end

        @impl true
        def topic(%{contexts: %{run: run_id}}, _opts), do: "run_log:" <> run_id
      end

  **Read as `opts[:actor]` and `opts[:tenant]`.** The context's value came
  from a browser: it says which log is asked about, and gives no right to read
  it. `topic/2` decides nothing: a message on it only asks for another
  `tail/2`, and what the message holds is never drawn.

  An `{:error, reason}`, a raise, or anything that is not what `tail/2`
  returns never fails the page, and is never drawn as a log with no lines. The
  component says that the log could not be read. The reason goes to the
  server's log, and nothing of it to the reader.
  """

  @typedoc """
  One line. `text` is required. `level` is a `Logger` level, or a word of the
  host's; `source` is what wrote the line.
  """
  @type line :: %{
          required(:text) => String.t(),
          optional(:at) => DateTime.t() | nil,
          optional(:level) => atom | String.t() | nil,
          optional(:source) => String.t() | nil
        }

  @typedoc """
  The log asked for: the component's name, the surface id, and the surface's
  selected contexts (`%{name => value}`, `nil` when unselected).
  """
  @type context :: %{
          name: atom,
          surface_id: String.t(),
          contexts: %{atom => String.t() | nil}
        }

  @typedoc """
  `[actor:, tenant:, as_of:, locale:]`, for `tail/2` with `:limit` and
  `:cursor`, and `:world` in a world that is not live.
  """
  @type opts :: keyword

  @doc """
  The newest lines, oldest first, at most `opts[:limit]` of them. More than
  that are cut to the newest.

  With `opts[:cursor]`, a cursor an earlier answer gave, only the lines after
  it. `cursor: nil` in the answer says that the source cannot go on from a
  place: the whole tail is then read each time.

  `opts[:as_of]` is the moment the surface shows, `nil` for now. In a world
  that is not the live one `opts[:world]` is that world, and a source is only
  asked when it is an `AshA2ui.World.Source`.
  """
  @callback tail(context, opts) ::
              {:ok, %{lines: [line], cursor: String.t() | nil}} | {:error, term}

  @doc """
  The `Phoenix.PubSub` topic that says there are newer lines, or `nil` for a
  log nothing is added to. Send it `AshA2ui.LogTail.broadcast/2`.
  """
  @callback topic(context, opts) :: String.t() | nil
end
