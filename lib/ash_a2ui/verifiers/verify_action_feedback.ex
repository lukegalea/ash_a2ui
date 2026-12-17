defmodule AshA2ui.Verifiers.VerifyActionFeedback do
  @moduledoc """
  Verifies at compile time that `action` entities' feedback metadata is
  sound (catalog 3.86):

    * `optimistic` requires `on_failure :restore` — an overlay without a
      story for its failure is a lie the row tells,
    * `on_failure` without `optimistic` does nothing,
    * a confirmed (`confirm :destructive`), dangerous (`tone :danger`),
      prompted (`prompt_fields`) or host-delegated (`via`) action is never
      optimistic: it is answered through a dialog or the host, never an
      overlay,
    * `{:set, field, from: prompt_field}` names a public attribute or public
      calculation of the resource and a `prompt_field` the action declares.
  """

  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)

    actions =
      dsl_state
      |> Verifier.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, AshA2ui.Action))

    fields = public_fields(module)

    Enum.find_value(actions, :ok, fn action ->
      verify_action(module, action, fields)
    end)
  end

  defp verify_action(_module, %{optimistic: nil, on_failure: nil}, _fields), do: :ok

  defp verify_action(module, %{optimistic: nil, on_failure: failure} = action, _fields)
       when not is_nil(failure) do
    {:error, error(module, action, "on_failure without optimistic does nothing")}
  end

  defp verify_action(module, %{optimistic: optimistic, on_failure: nil} = action, _fields)
       when not is_nil(optimistic) do
    {:error,
     error(
       module,
       action,
       "an optimistic action must say what happens when it fails (on_failure: :restore)"
     )}
  end

  defp verify_action(module, %{optimistic: optimistic} = action, fields) do
    cond do
      # A remove-overlay needs no answer from a dialog or the host; a
      # confirmed, dangerous or host-delegated action is answered elsewhere.
      (action.confirm != nil or action.tone != nil or action.via != nil) and
          optimistic != nil ->
        {:error,
         error(
           module,
           action,
           "a confirmed, dangerous or host-delegated action is never optimistic"
         )}

      true ->
        field_issue(module, action, optimistic, fields) || :ok
    end
  end

  defp field_issue(module, action, {:set, field, from: prompt}, fields) do
    cond do
      field not in fields ->
        {:error,
         error(
           module,
           action,
           "optimistic {:set, #{inspect(field)}, from: ...} names a field the resource does not have as a public attribute or calculation"
         )}

      prompt not in action.prompt_fields ->
        {:error,
         error(
           module,
           action,
           "optimistic from: #{inspect(prompt)} is not one of the action's prompt_fields"
         )}

      true ->
        nil
    end
  end

  defp field_issue(_module, _action, _optimistic, _fields), do: nil

  # The resource's public attributes and public calculations: the fields an
  # optimistic {:set, field, from: ...} may carry. The a2ui section lives on
  # the resource module itself; a composed surface (a Dynamic module) has
  # none, and its optimistic fields are checked when the host compiles.
  defp public_fields(module) when is_atom(module) do
    if Code.ensure_loaded?(module) and Ash.Resource.Info.resource?(module) do
      Enum.map(Ash.Resource.Info.attributes(module), & &1.name) ++
        for calc <- Ash.Resource.Info.calculations(module), calc.public?, do: calc.name
    else
      []
    end
  end

  defp public_fields(_other), do: []

  defp error(module, action, message) do
    DslError.exception(
      module: module,
      path: [:a2ui, :actions, action.name],
      message: "action #{action.name}: #{message}"
    )
  end
end
