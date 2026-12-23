defmodule AshA2ui.Tape.Source do
  @moduledoc """
  The host side of a `:tape` component: the moments worth landing on, and
  optionally the stretch of time the tape covers.

      defmodule MyApp.ReleaseTape do
        @behaviour AshA2ui.Tape.Source

        @impl true
        def marks(_context, opts) do
          for release <- MyApp.Releases.list_releases!(Keyword.take(opts, [:actor, :tenant])) do
            %{at: release.released_at, label: release.name, tone: :info}
          end
        end
      end

  Both callbacks run on every surface build and data-model refresh. Read as
  `opts[:actor]` and `opts[:tenant]`, as any read of the surface does: a
  moment the reader may not see must not be in the list.

  `opts[:as_of]` is the moment the surface shows, `nil` for now. A tape
  normally does not read as of it: the moments after the one shown would
  disappear, and with them the way back to them. It is there for a source
  whose moments depend on it.

  In a world that is not the live one `opts[:world]` is that world, and a
  source is only asked when it is an `AshA2ui.World.Source`.

  An `{:error, reason}`, a raise, or anything that is not what the callback
  returns never fails the page. The tape says in words what it could not
  read, the reason goes to the log, and nothing of it to the reader.
  """

  @typedoc """
  The render the callback answers: the tape's name, the surface id, and the
  surface's selected contexts (`%{name => value}`, `nil` when unselected).
  """
  @type context :: %{
          name: atom,
          surface_id: String.t(),
          contexts: %{atom => String.t() | nil}
        }

  @typedoc "`[actor:, tenant:, as_of:, locale:]`, and `:world` in a world that is not live."
  @type opts :: keyword

  @doc """
  The moments of the tape, in any order (see `t:AshA2ui.Tape.mark/0`). A
  moment outside the window is not on the track; it stays in the list, with
  words that say so.
  """
  @callback marks(context, opts) :: [AshA2ui.Tape.mark()] | {:error, term}

  @doc """
  The stretch of time the tape covers, for a tape that declares no `window`.
  """
  @callback window(context, opts) :: {DateTime.t(), DateTime.t()} | {:error, term}

  @optional_callbacks window: 2
end
