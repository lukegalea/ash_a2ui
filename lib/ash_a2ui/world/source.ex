defmodule AshA2ui.World.Source do
  @moduledoc """
  How a source module says that it knows worlds (see `AshA2ui.World`).

  A tape, a receipt, a log tail, a diagram, an editable document and a board's
  `counts_source` are read through a module of the host, which the library
  cannot narrow as it narrows a query. Such a module is given the world as
  `opts[:world]`. One that does not look at it would show live values in a world
  that is not live, so there it is not asked, and its part of the page says that
  it could not be read, unless it has said that it looks:

      defmodule MyApp.RunLog do
        @behaviour AshA2ui.LogTail.Source
        @behaviour AshA2ui.World.Source

        @impl AshA2ui.World.Source
        def worlds?, do: true

        @impl AshA2ui.LogTail.Source
        def tail(context, opts), do: MyApp.Runs.log(context.contexts[:run], opts[:world])
        # ...
      end

  A diagram and a document find it in their context, as `context.world`.

  It is the same for a host function that runs an action in place of the library
  (the `via` of an `action` entity). It could write to the live records, so in a
  world that is not live it is only called when its module says so here. Its
  context then has the `:world` and, as `:action_context`, what the action must
  carry (`c:AshA2ui.World.Provider.action_context/2`): give both to whatever it
  calls.

  In the live world every source is read, and there is no `:world`.
  """

  @doc "Whether the module reads the world it is given, and answers only with what is of it."
  @callback worlds?() :: boolean
end
