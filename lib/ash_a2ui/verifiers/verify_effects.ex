defmodule AshA2ui.Verifiers.VerifyEffects do
  @moduledoc """
  Verifies at compile time that a surface can show the preview that an `action`
  declares with `effects` (see `AshA2ui.Effects`):

    * a row action, a `header_action` or an `act` of `pinned_acts` runs the action,
      as no other button asks before it does,
    * the action has no `prompt_fields`, whose prompt is the confirmation,
    * the preview is a calculation of the resource of each of these buttons,
    * which is not computed from a field of another record that a field policy can
      hide, because nothing then says whether the reader may know it. A field policy
      on the calculation itself settles that.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.Verifiers.VerifyRefusals
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    target = Verifier.get_option(dsl_state, [:a2ui], :for_resource) || dsl_state

    declared =
      for %AshA2ui.Action{effects: name} = each when not is_nil(name) <- entities, do: each

    case declared != [] && problem(declared, VerifyRefusals.offered(entities, target)) do
      {action, why} ->
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :action, action.name, :effects],
           message:
             "action #{inspect(action.name)} declares effects #{inspect(action.effects)}, " <> why
         )}

      _none ->
        :ok
    end
  end

  defp problem(declared, offered) do
    Enum.find_value(declared, fn action ->
      resources = for {_path, resource, name} <- offered, name == action.name, do: resource
      why = why(action, Enum.uniq(resources))
      why && {action, why}
    end)
  end

  defp why(%{prompt_fields: [_ | _]}, _resources) do
    "and prompt_fields. The prompt is the action's confirmation, and it is open before " <>
      "there is anything to preview: drop one of them"
  end

  defp why(_action, []) do
    "but no button that asks runs it: a row action's, a header_action's or that of an act " <>
      "of pinned_acts"
  end

  defp why(%{effects: name}, resources) do
    Enum.find_value(resources, fn resource ->
      VerifyRefusals.readable?(resource) && unreadable(resource, name)
    end)
  end

  defp unreadable(resource, name) do
    if is_nil(ResourceInfo.calculation(resource, name)),
      do: "which is not a calculation of the resource that a button of it runs on",
      else: VerifyRefusals.unsettled(resource, name)
  end
end
