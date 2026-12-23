defmodule AshA2ui.Verifiers.VerifyGraphs do
  @moduledoc """
  Verifies at compile time that `:graph` components (see `AshA2ui.Graph`) are sound:

    * a graph names a declared `context`, which choosing a node sets, and a `source`
      that exports `graph/2` (the `AshA2ui.Graph.Source` callback),
    * its name is a lowercase identifier (it appears in `/graph/<name>` and in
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
    |> Enum.filter(&match?(%Component{name: :graph}, &1))
    |> Enum.find_value(:ok, fn graph ->
      if message = problem(graph, contexts) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :component, Component.key(graph)],
           message: message
         )}
      end
    end)
  end

  defp problem(graph, contexts) do
    option = Component.set_option(graph, Map.keys(%Component{}) -- @allowed)

    cond do
      not Regex.match?(@name, to_string(Component.key(graph))) ->
        "the name of a :graph must be a lowercase identifier ([a-z][a-z0-9_]*)"

      option ->
        "`#{option}` is not an option of a :graph component"

      is_nil(graph.context) ->
        "a :graph component must declare the `context` that choosing a node selects it in " <>
          "(see AshA2ui.Graph)"

      graph.context not in contexts ->
        "context #{inspect(graph.context)} is not a declared context"

      true ->
        source_problem(graph.source)
    end
  end

  defp source_problem(nil),
    do: "a :graph component must declare a `source` (see AshA2ui.Graph.Source)"

  defp source_problem(source) do
    if Code.ensure_loaded?(source) and not function_exported?(source, :graph, 2),
      do: "the source #{inspect(source)} does not export graph/2 (implement AshA2ui.Graph.Source)"
  end
end
