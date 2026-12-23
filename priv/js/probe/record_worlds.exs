# Records the surfaces of AshA2ui.World for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_worlds.exs
#
# (run against a fresh test build: the fixture resources live in private ETS,
# so every record is made in this one process). AshA2ui.Test.WorldBaselineUI,
# which draws a world's orders beside the live ones: in a simulation, in one
# with a long name, and for a reference no world is opened for.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.{WorldBaselineUI, Worlds}
alias AshA2ui.Test.Worlds.{Customer, Order}

defmodule RecordedWorlds do
  # The provider of the tests, for any simulation.
  @behaviour AshA2ui.World.Provider

  @impl true
  def parse("sim:" <> name), do: {:ok, {:sim, name}}
  def parse(_ref), do: {:error, "There is no simulation of that name."}

  @impl true
  defdelegate label(world), to: Worlds
  @impl true
  defdelegate live?(world), to: Worlds
  @impl true
  defdelegate prepare_query(query, world), to: Worlds
  @impl true
  defdelegate read_options(world, opts), to: Worlds
  @impl true
  defdelegate action_context(world, opts), to: Worlds
end

Application.put_env(:ash_a2ui, :world_provider, RecordedWorlds)

long =
  "rerun of *October*, with the second clinic closed and every referral of the last week moved"

create = fn resource, values -> Recording.create!(resource, values) end

[order | _] =
  for {world, customer, titles} <- [
        {"october", "North clinic",
         ["Dressings, 40 boxes", "Gloves, 12 boxes", "Syringes, 6 boxes"]},
        {long, "North clinic", ["Dressings, 40 boxes"]},
        {nil, "South clinic", ["Dressings, 25 boxes", "Gloves, 12 boxes"]}
      ],
      values = if(world, do: %{world: world}, else: %{}),
      customer = create.(Customer, Map.put(values, :name, customer)),
      title <- titles do
    create.(Order, Map.merge(values, %{title: title, customer_id: customer.id}))
  end

record = fn name, ref, selected, catalog ->
  opts = [authorize?: false, catalog: catalog, world: AshA2ui.World.open(ref)]
  state = AshA2ui.Info.context_state_for(WorldBaselineUI, selected, opts)
  messages = AshA2ui.Info.build_surface(WorldBaselineUI, opts ++ [context_state: state])

  Recording.write!("#{name}_payload", %{messages: messages})
end

record.("worlds_admin", "sim:october", %{"order" => order.id}, :admin_v1)
record.("worlds_basic", "sim:october", %{"order" => order.id}, :basic)
record.("worlds_long_admin", "sim:" <> long, %{}, :admin_v1)
record.("worlds_refused_admin", "nope", %{}, :admin_v1)

IO.puts("recorded")
