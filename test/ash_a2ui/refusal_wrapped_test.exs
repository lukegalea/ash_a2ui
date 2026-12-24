defmodule AshA2ui.RefusalWrappedTest do
  @moduledoc """
  An `AshA2ui.Refusal` rule that an extension has wrapped in a change that runs it (AshEvents
  wraps every validation of an action it tracks: a change whose options carry the validation
  as `validation:`) is still the action's rule: a surface reads it for its words, a header
  button and a link that leads to the action are drawn refused, and the action is refused.
  """

  # Not async: the catalog is application config.
  use ExUnit.Case, async: false

  alias Ash.DataLayer.Ets
  alias AshA2ui.Info
  alias AshA2ui.Refusal
  alias AshA2ui.Test.{SchemaHelper, WrappedCrate, WrappedCratesUI}

  setup do
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)

    on_exit(fn ->
      Application.put_env(:ash_a2ui, :catalog, :basic)
      Ets.stop(WrappedCrate)
    end)
  end

  test "the action's rule is a change that carries it, not a validation" do
    action = Ash.Resource.Info.action(WrappedCrate, :ship)

    refute Enum.any?(action.changes, &match?(%Ash.Resource.Validation{}, &1))

    assert Enum.any?(
             action.changes,
             &match?(
               %Ash.Resource.Change{
                 change:
                   {_, [validation: %Ash.Resource.Validation{validation: {Refusal, _}}] ++ _}
               },
               &1
             )
           )
  end

  test "it is read through the change that carries it" do
    assert Refusal.rules(WrappedCrate, :ship) == [:ship_reasons]
    assert [{[], [reasons: :ship_reasons]}] = Refusal.validations(WrappedCrate, :ship)
  end

  test "a change whose options carry no validation is not read as one" do
    assert Refusal.rules(WrappedCrate, :stamp) == []
  end

  test "a header button and a link that leads to the action are drawn refused, with the words" do
    crate = Ash.create!(WrappedCrate, %{name: "Crate 1"}, authorize?: false)
    selected = %{"crate" => %{"search" => "", "value" => crate.id}}

    [%{"createSurface" => surface} = message] =
      Info.build_surface(WrappedCratesUI, context_state: selected)

    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())

    actions =
      surface["components"]
      |> Enum.find_value(&get_in(&1, ["header", "actions"]))
      |> Map.new(&{&1["name"], &1})

    assert %{"path" => "_refused_ship"} = actions["ship"]["refusal"]
    assert %{"path" => "_refused_ship"} = actions["ship_page"]["refusal"]
    assert surface["dataModel"]["detail"]["crate"]["_refused_ship"] == ["The crate is held."]
  end

  # The fixture's wrapper runs the rule, as AshEvents' does: what the surface says is what
  # the action does.
  test "the fixture is faithful: the action is refused, with the same words" do
    crate = Ash.create!(WrappedCrate, %{name: "Crate 2"}, authorize?: false)

    assert {:error, error} =
             crate |> Ash.Changeset.for_update(:ship, %{}) |> Ash.update(authorize?: false)

    assert Exception.message(error) =~ "The crate is held."

    released = Ash.create!(WrappedCrate, %{name: "Crate 3", held: false}, authorize?: false)
    assert %{shipped: true} = released |> Ash.Changeset.for_update(:ship, %{}) |> Ash.update!()
  end
end
