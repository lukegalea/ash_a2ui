defmodule AshA2ui.Verifiers.VerifyTapes do
  @moduledoc """
  Verifies at compile time that `:tape` components (see `AshA2ui.Tape`) are
  sound:

    * a tape names a `source` that exports `marks/2` (the
      `AshA2ui.Tape.Source` callback),
    * it declares a `window`, or its source exports `window/2`,
    * its name is a lowercase identifier (it appears in `/tape/<name>` and in
      component ids),
    * it takes no option that only other components read, and no other
      component takes a tape's options.

  The source is not checked when it cannot be loaded yet (cross-module
  compile ordering), as in the other verifiers. That the page moves through
  time at all (`time_travel: true`) is checked where it is declared, in
  `AshA2ui.LiveRenderer`.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.Component
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/

  @tape_only ~w(source window live_end?)a
  @allowed @tape_only ++ ~w(name as label section __struct__ __spark_metadata__ world)a

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)

    {tapes, others} =
      dsl_state
      |> Verifier.get_entities([:a2ui])
      |> Enum.filter(&is_struct(&1, Component))
      |> Enum.split_with(&(&1.name == :tape))

    problem =
      Enum.find_value(tapes, &tape_problem/1) || Enum.find_value(others, &misplaced_option/1)

    case problem do
      nil ->
        :ok

      {component, message} ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :component, Component.key(component)],
           message: message
         )}
    end
  end

  defp tape_problem(tape) do
    key = Component.key(tape)
    option = Component.set_option(tape, Map.keys(%Component{}) -- @allowed)

    cond do
      not Regex.match?(@name, to_string(key)) ->
        {tape, "the name of a :tape must be a lowercase identifier ([a-z][a-z0-9_]*)"}

      option ->
        {tape, "`#{option}` is not an option of a :tape component"}

      is_nil(tape.source) ->
        {tape, "a :tape component must declare a `source` (see AshA2ui.Tape.Source)"}

      not Code.ensure_loaded?(tape.source) ->
        nil

      not function_exported?(tape.source, :marks, 2) ->
        {tape,
         "the source #{inspect(tape.source)} does not export marks/2 " <>
           "(implement AshA2ui.Tape.Source)"}

      is_nil(tape.window) and not function_exported?(tape.source, :window, 2) ->
        {tape,
         "a :tape component must declare a `window` (`window {:hours, 24}`), or its source " <>
           "#{inspect(tape.source)} must export window/2"}

      true ->
        nil
    end
  end

  defp misplaced_option(component) do
    # A receipt and a log tail have a source too.
    options =
      if component.name in [:receipt, :log_tail, :tree, :diff, :graph],
        do: @tape_only -- [:source],
        else: @tape_only

    if option = Component.set_option(component, options),
      do: {component, "`#{option}` is an option of :tape components only"}
  end
end
