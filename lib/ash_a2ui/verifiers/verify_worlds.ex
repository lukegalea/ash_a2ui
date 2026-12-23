defmodule AshA2ui.Verifiers.VerifyWorlds do
  @moduledoc """
  Verifies at compile time that a component that declares `world :live`, or
  stands in a layout column that does (see `AshA2ui.World`), shows and does not
  act: it is no `:form`, takes no actions, editable fields or `lead`, and shows
  no field with a `field_action`.

  What it verifies is also stripped from such a component when the surface is
  resolved, so one that gets this far all the same cannot act either.

  Also verifies that a surface that declares `action :fork_world` has a generic
  action a world can be made with: see `AshA2ui.World`. Without one it offers
  none. Where a component runs `:fork_world` it is that component's, and not
  checked.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.{Action, Component, Field, Layout}
  alias AshA2ui.Verifiers.VerifyComponents
  alias AshA2ui.World.Fork
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @acting ~w(create_action update_action row_actions bulk_actions primary_action editable
             context_record review_summary lead)a

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    layout = Enum.find(entities, &is_struct(&1, Layout))

    acting =
      for %Field{name: name, field_action: action} when not is_nil(action) <- entities, do: name

    components = Enum.filter(entities, &is_struct(&1, Component))

    with :ok <- verify_fork(dsl_state, entities, components) do
      verify_live(dsl_state, components, layout, acting)
    end
  end

  defp verify_fork(dsl_state, entities, components) do
    name = Fork.action()

    declared? = Enum.any?(entities, &match?(%Action{name: ^name}, &1))

    with true <- declared?,
         false <- name in VerifyComponents.reachable_actions(components, dsl_state),
         target when not is_nil(target) <- target_resource(dsl_state),
         problem when is_binary(problem) <- target |> Info.action(name) |> Fork.problem() do
      {:error,
       DslError.exception(
         module: Verifier.get_persisted(dsl_state, :module),
         path: [:a2ui, :action, name],
         message: "`action #{inspect(name)}` makes a new world, and cannot: " <> problem
       )}
    else
      _none_or_sound -> :ok
    end
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil -> dsl_state
      resource -> if Code.ensure_loaded?(resource) and Info.resource?(resource), do: resource
    end
  end

  defp verify_live(dsl_state, components, layout, acting) do
    components
    |> Layout.put_worlds(layout)
    |> Enum.filter(&(&1.world == :live))
    |> Enum.find_value(:ok, fn component ->
      if problem = problem(component, acting) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :component, Component.key(component), :world],
           message:
             "a component with `world :live` shows the live records and does not act on them: " <>
               problem
         )}
      end
    end)
  end

  defp problem(%{name: :form}, _acting), do: "it cannot be a :form"

  defp problem(component, acting) do
    option = Component.set_option(component, @acting)
    field = Enum.find(component.fields || [], &(&1 in acting))

    cond do
      option -> "it takes no `#{option}`"
      field -> "it cannot show #{inspect(field)}, which declares a `field_action`"
      true -> nil
    end
  end
end
