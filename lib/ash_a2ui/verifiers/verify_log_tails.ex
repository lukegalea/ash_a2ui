defmodule AshA2ui.Verifiers.VerifyLogTails do
  @moduledoc """
  Verifies at compile time that `:log_tail` components (see
  `AshA2ui.LogTail`) are sound:

    * a log tail names a `source` that exports `tail/2` and `topic/2` (the
      `AshA2ui.LogTail.Source` callbacks),
    * its `context`, when it has one, is declared,
    * its `limit` is at most `AshA2ui.LogTail.max_limit/0`,
    * its name is a lowercase identifier (it appears in `/log_tail/<name>`
      and in component ids),
    * it takes no option that only other components read, and no other
      component takes `limit` or `follow`.

  The source is not checked when it cannot be loaded yet (cross-module
  compile ordering), as in the other verifiers.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.{Component, LogTail}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/

  @log_only ~w(limit follow)a
  @allowed @log_only ++
             ~w(source context name as label section __struct__ __spark_metadata__ world)a

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    contexts = for %AshA2ui.Context{name: name} <- entities, do: name

    entities
    |> Enum.filter(&is_struct(&1, Component))
    |> Enum.find_value(:ok, fn component ->
      if message = problem(component, contexts) do
        {:error,
         DslError.exception(
           module: Verifier.get_persisted(dsl_state, :module),
           path: [:a2ui, :component, Component.key(component)],
           message: message
         )}
      end
    end)
  end

  defp problem(%{name: :log_tail} = tail, contexts) do
    option = Component.set_option(tail, Map.keys(%Component{}) -- @allowed)

    cond do
      not Regex.match?(@name, to_string(Component.key(tail))) ->
        "the name of a :log_tail must be a lowercase identifier ([a-z][a-z0-9_]*)"

      option ->
        "`#{option}` is not an option of a :log_tail component"

      tail.context && tail.context not in contexts ->
        "context #{inspect(tail.context)} is not a declared context"

      (tail.limit || 0) > LogTail.max_limit() ->
        "a :log_tail keeps at most #{LogTail.max_limit()} lines, got `limit #{tail.limit}`"

      true ->
        source_problem(tail.source)
    end
  end

  defp problem(component, _contexts) do
    if option = Component.set_option(component, @log_only),
      do: "`#{option}` is an option of :log_tail components only"
  end

  defp source_problem(nil),
    do: "a :log_tail component must declare a `source` (see AshA2ui.LogTail.Source)"

  defp source_problem(source) do
    missing =
      if Code.ensure_loaded?(source),
        do: Enum.find([:tail, :topic], &(not function_exported?(source, &1, 2)))

    if missing,
      do:
        "the source #{inspect(source)} does not export #{missing}/2 " <>
          "(implement AshA2ui.LogTail.Source)"
  end
end
