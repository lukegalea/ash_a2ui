defmodule AshA2ui.Verifiers.VerifyActKeys do
  @moduledoc """
  Verifies at compile time the keys that the acts of a surface declare (see
  `AshA2ui.Keys`):

    * each is a letter that nothing else needs,
    * two acts of the surface do not have the same one, a row's and a pinned one's
      included, since a person cannot tell which of the two it would run,
    * the key of an `action` is that of an action that a table offers on its rows.
      A `header_action` or an `act` that runs it has buttons of its own, and an `act`
      has a `key` of its own.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.{Action, Component, Keys, PinnedActs}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  # Where the rows of a table have their actions as buttons.
  @displays [:list, :compact, :rows, :cards, :board]

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    acts =
      for(
        %Action{key: key, name: name} when not is_nil(key) <- entities,
        do: {:action, name, key}
      ) ++
        for %PinnedActs{actions: acts} <- entities,
            %{key: key, name: name} when not is_nil(key) <- acts,
            do: {:act, name, key}

    case Enum.find_value(acts, &problem(&1, acts, entities)) do
      nil ->
        :ok

      {{kind, name, _key}, message} ->
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: path(kind, name),
           message: message
         )}
    end
  end

  defp path(:action, name), do: [:a2ui, :action, name, :key]
  defp path(:act, name), do: [:a2ui, :pinned_acts, :act, name, :key]

  defp problem({kind, name, key} = act, acts, entities) do
    message = wrong(key) || claimed(act, acts) || (kind == :action && nowhere(name, entities))
    message && {act, "the key of #{words(act)} #{message}"}
  end

  defp wrong(key) do
    why = Keys.problem(key)
    why && "is #{inspect(key)}, which #{why}. A key is one letter from a to z"
  end

  defp claimed({_kind, _name, key} = act, acts) do
    other = Enum.find(acts, &(elem(&1, 2) == key and &1 != act))

    other &&
      "is #{inspect(key)}, and so is that of #{words(other)}. Both can be on the page at once"
  end

  defp nowhere(name, entities) do
    offered? =
      Enum.any?(entities, fn
        %Component{name: :table, display: display, row_actions: actions} ->
          display in @displays and name in actions

        _other ->
          false
      end)

    if not offered? do
      "would do nothing, because no table offers it in `row_actions` on rows that have buttons. " <>
        "For a button of `pinned_acts`, declare `key` on its `act`"
    end
  end

  defp words({:action, name, _key}), do: "action #{inspect(name)}"
  defp words({:act, name, _key}), do: "act #{inspect(name)} of pinned_acts"
end
