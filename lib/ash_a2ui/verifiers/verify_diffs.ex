defmodule AshA2ui.Verifiers.VerifyDiffs do
  @moduledoc """
  Verifies at compile time that `:diff` components (see `AshA2ui.Diff`) are sound:

    * a comparison names a declared `context`, whose selection is what is compared, and
      a `source` that exports `load/2` (the `AshA2ui.Diff.Source` callback),
    * its name is a lowercase identifier (it appears in `/diff/<name>` and in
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
    |> Enum.filter(&match?(%Component{name: :diff}, &1))
    |> Enum.find_value(:ok, fn diff ->
      if message = problem(diff, contexts) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :component, Component.key(diff)],
           message: message
         )}
      end
    end)
  end

  defp problem(diff, contexts) do
    option = Component.set_option(diff, Map.keys(%Component{}) -- @allowed)

    cond do
      not Regex.match?(@name, to_string(Component.key(diff))) ->
        "the name of a :diff must be a lowercase identifier ([a-z][a-z0-9_]*)"

      option ->
        "`#{option}` is not an option of a :diff component"

      is_nil(diff.context) ->
        "a :diff component must declare the `context` whose selection is compared " <>
          "(see AshA2ui.Diff)"

      diff.context not in contexts ->
        "context #{inspect(diff.context)} is not a declared context"

      true ->
        source_problem(diff.source)
    end
  end

  defp source_problem(nil),
    do: "a :diff component must declare a `source` (see AshA2ui.Diff.Source)"

  defp source_problem(source) do
    if Code.ensure_loaded?(source) and not function_exported?(source, :load, 2),
      do: "the source #{inspect(source)} does not export load/2 (implement AshA2ui.Diff.Source)"
  end
end
