defmodule AshA2ui.World.Provider do
  @moduledoc """
  The host's side of worlds (see `AshA2ui.World`): what a `?world=` reference
  names, how its records are read, and what an action taken in it carries.

  A host has one provider:

      config :ash_a2ui, :world_provider, MyApp.Worlds

      defmodule MyApp.Worlds do
        @behaviour AshA2ui.World.Provider

        require Ash.Query

        @worlds [MyApp.Planning.Order, MyApp.Planning.Stock]

        @impl true
        def parse("live"), do: {:ok, :live}

        def parse("sim:" <> id) do
          case Ecto.UUID.cast(id) do
            {:ok, id} -> {:ok, {:sim, id}}
            :error -> {:error, "That is not the id of a simulation run."}
          end
        end

        def parse(_ref), do: {:error, "No such world."}

        @impl true
        def label(:live), do: "Live"
        def label({:sim, id}), do: "Simulation \#{String.slice(id, 0, 8)}"

        @impl true
        def live?(world), do: world == :live

        # Every read of every resource comes through here. A resource that has
        # no rows of this world has no rows here: never its live ones.
        @impl true
        def prepare_query(%{resource: resource} = query, {:sim, id}) when resource in @worlds,
          do: Ash.Query.filter(query, simulation_run_id == ^id)

        def prepare_query(query, _world), do: Ash.Query.filter(query, false)

        @impl true
        def read_options(_world, _opts), do: []

        @impl true
        def action_context({:sim, id}, _opts),
          do: %{shared: %{execution_context: :scenario, simulation_run_id: id}}
      end

  ## What the library does with it

    * **`parse/1`, `label/1` and `live?/1`** open the world, once per page.
      They are called before anything is read and are not told who asks, so
      they should be cheap, and a label should say nothing that only some
      people may know. Who may see a world's records is the resources'
      policies' business: they apply in a world as anywhere.
    * **`prepare_query/2`** is given a fresh `Ash.Query` of each resource that
      is read, before the read action is applied to it, and returns it
      narrowed to the world's rows. Loaded relationships are read through it
      too.
    * **`read_options/2`** returns where the world's records are: a `:tenant`,
      a `:context` and an `:as_of`, and nothing else, merged over the
      surface's. A world does not change who is reading. An action runs in the
      same `:tenant`, and the sources of the host are told it and the `:as_of`.
    * **`action_context/2`** returns what is merged into the `context` of
      every action run in the world: a create, an update, a destroy, a
      generic action and so also a report's or a chart's. `opts` holds the
      `:actor`, the `:tenant` it runs in, the `:resource` and the `:action`. An
      action that is not made for other worlds is refused by raising here.

  A live world (`live?/1` is `true`) is read as if no world were named: none of
  the last three is called.

  ## When it fails

  Nothing is shown in place of a world that cannot be read:

    * a `parse/1` that answers `{:error, reason}`, or a `parse/1`, `label/1` or
      `live?/1` that raises or answers something else, refuses the world. The
      page says so, with the reason when there is one, and reads nothing.
      So does a `label/1` with nothing in it a person could read: the page must
      be able to say which world it shows.
    * a `prepare_query/2` that raises, or answers something that is not a valid
      query of the same resource, refuses the read, and with it the page. So does
      a `read_options/2` that raises, or answers with anything but the three
      options above. An action is refused as well: a world that cannot be read is
      not written to.
    * an `action_context/2` that raises, or answers something that is not a map
      with at least one key, refuses the action. Nothing is run.

  What was raised is logged. People are only ever shown `parse/1`'s reason.

  ## What stays with the host

  The library prepares the queries it builds, with the conditions it adds to
  them: a filter or a search of a surface that goes through a relationship goes
  by the related records of the world. What stays with the host is said at each
  callback below. In short: what a *resource* declares (its calculations, its
  aggregates, the filters of its own actions) reads what the resource says, and
  an *action* writes what its code writes.
  """

  @typedoc "Whatever the provider uses for a world. The library only hands it back."
  @type world :: term

  @doc """
  The world a `?world=` value names, or why it names none, in words for a person.

  The value is whatever stands in the address. Look the world up here if it can
  be unknown: one that is opened and has no records is an empty plan to its
  reader, not a wrong address.
  """
  @callback parse(ref :: String.t()) :: {:ok, world} | {:error, String.t()}

  @doc """
  What the world is called on the page. Drawn as text. A text that shows nothing
  (blanks, characters with no width) or is not valid UTF-8 refuses the world.
  """
  @callback label(world) :: String.t()

  @doc """
  Whether this is the live world. It is asked once, when the page is opened. `true`
  shows the live records with nothing said, so a world that is not known to be the
  live one is not: raise, or answer `false`.
  """
  @callback live?(world) :: boolean

  @doc """
  The query, narrowed to the rows of this world.

  It is asked for every resource that is read, once for each read, and before
  every action for the action's resource. Yours to see to:

    * **Every resource.** One that you did not think of must come back with no
      rows (`Ash.Query.filter(query, false)`), not as it was given.
    * **What the resource declares.** The query's filter does not reach into the
      resource's own calculations and aggregates, the filters and preparations of
      its read actions, or the join rows of a `many_to_many`. An aggregate over
      live rows is a live figure in the middle of a plan. Hand the resource the
      world through the `:context` of `c:read_options/2`, or do not show the field.
    * **A world that has ended.** The page stays open when a run is deleted. Raise
      here when it is gone: rows that are no longer there look like a plan with
      nothing in it.

  Narrow it by a filter: conditions through a relationship use the filter only, not
  a limit or a sort. The tenant and the instant are `c:read_options/2`'s: a query that
  comes back with either is refused, as the surface's own would take its place.
  """
  @callback prepare_query(query :: Ash.Query.t(), world) :: Ash.Query.t()

  @doc """
  Where the records of this world are, merged over the surface's own options:
  `:tenant`, `:context` (a map; under `shared:` it reaches related reads) and `:as_of`
  (a `DateTime`). Leave out what is as on the live page. A `:tenant` of `nil` is
  refused: it would read every tenant, or none.

  A world that is a tenant names it here, and its actions run there too. `:as_of` is
  for reads only: **an action runs now**, whatever instant the world is read at, so
  refuse it in `c:action_context/2` if the world only looks back.
  """
  @callback read_options(world, opts :: keyword) :: keyword

  @doc """
  What every action run in this world carries in its `context`.

  This is the only thing that stands between an action taken on a plan and the
  live records, and the library cannot see whether it is heeded. The action's code
  must look at it: in the records it creates (those of the world, not live ones), in
  the related records it writes, and in what it does outside the database. An
  action that does not look must be refused, by raising for its `:resource` and
  `:action`. Raise too when the world has ended.
  """
  @callback action_context(world, opts :: keyword) :: map
end
