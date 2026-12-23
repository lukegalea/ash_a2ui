defmodule AshA2ui.Verifiers.VerifyTrees do
  @moduledoc """
  Verifies at compile time that `:tree` components (see `AshA2ui.Tree`) are
  sound:

    * a tree names a declared `context`, which choosing an entry sets, and a
      `source` that exports `roots/1` and `children/2` (the
      `AshA2ui.Tree.Source` callbacks),
    * its name is a lowercase identifier (it appears in `/tree/<name>` and in
      component ids), and it takes no option that only other components read.

  The source is not checked when it cannot be loaded yet (cross-module
  compile ordering), as in the other verifiers.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.Component
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/

  @allowed ~w(source context name as label section __struct__ __spark_metadata__ world)a

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    contexts = for %AshA2ui.Context{name: name} <- entities, do: name

    entities
    |> Enum.filter(&match?(%Component{name: :tree}, &1))
    |> Enum.find_value(:ok, fn tree ->
      if message = problem(tree, contexts) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :component, Component.key(tree)],
           message: message
         )}
      end
    end)
  end

  defp problem(tree, contexts) do
    option = Component.set_option(tree, Map.keys(%Component{}) -- @allowed)

    cond do
      not Regex.match?(@name, to_string(Component.key(tree))) ->
        "the name of a :tree must be a lowercase identifier ([a-z][a-z0-9_]*)"

      option ->
        "`#{option}` is not an option of a :tree component"

      is_nil(tree.context) ->
        "a :tree component must declare the `context` that choosing an entry selects it in " <>
          "(see AshA2ui.Tree)"

      tree.context not in contexts ->
        "context #{inspect(tree.context)} is not a declared context"

      true ->
        source_problem(tree.source)
    end
  end

  defp source_problem(nil),
    do: "a :tree component must declare a `source` (see AshA2ui.Tree.Source)"

  defp source_problem(source) do
    missing =
      if Code.ensure_loaded?(source),
        do:
          Enum.find([roots: 1, children: 2], fn {name, arity} ->
            not function_exported?(source, name, arity)
          end)

    with {name, arity} <- missing do
      "the source #{inspect(source)} does not export #{name}/#{arity} " <>
        "(implement AshA2ui.Tree.Source)"
    end
  end
end
