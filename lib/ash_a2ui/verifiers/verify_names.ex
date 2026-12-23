defmodule AshA2ui.Verifiers.VerifyNames do
  @moduledoc """
  Verifies at compile time that what a surface names can be found again.

  The names of fields, contexts, components and actions become the ids of
  components and the steps of data paths. An id takes any name: a character that
  an identifier cannot hold (the `?` of `:complete?`) is written in another form
  there. A path keeps the name as it is, and `/` and `~` have a meaning in one
  (RFC 6901), so a name that holds either, or is empty, would never show its
  value. It is refused.
  """

  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  # The options that declare a name, or list the names of what a component draws.
  @names ~w(name as argument fields params filters range_filters row_actions bulk_actions
            create_action update_action prompt_fields)a

  @impl true
  def verify(dsl_state) do
    unusable =
      dsl_state
      |> Verifier.get_entities([:a2ui])
      |> names()
      |> List.flatten()
      |> Enum.filter(&unusable?/1)

    case unusable do
      [] ->
        :ok

      [name | _rest] ->
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui],
           message:
             "#{inspect(name)} cannot be shown: a name is a step of a data path, so it is not " <>
               "empty and has no \"/\" or \"~\" in it"
         )}
    end
  end

  defp unusable?(name), do: name == :"" or String.contains?(Atom.to_string(name), ["/", "~"])

  # The names of an entity and of the entities in it (a form's groups and nested
  # forms, a table's columns).
  defp names(%_struct{} = entity) do
    own = for key <- @names, name <- List.wrap(Map.get(entity, key)), is_atom(name), do: name
    [own | for({_key, value} <- Map.from_struct(entity), do: names(value))]
  end

  defp names(list) when is_list(list), do: Enum.map(list, &names/1)
  defp names(_other), do: []
end
