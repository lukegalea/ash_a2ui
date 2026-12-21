defmodule AshA2ui.Dynamic.Judge do
  @moduledoc """
  The last rung of the ladder a composed surface is evaluated on.

  1. The spec is valid against `AshA2ui.Dynamic.spec_schema/2`.
  2. It can be built: `AshA2ui.Dynamic.resolve/2` takes it, over what the host allows.
  3. It answers what was asked for. No rule can say that, so a judge does, who is the
     host's: a model, or a person.

  This package ships no judge and calls no model. A host configures one:

      config :ash_a2ui, :judge, MyApp.SurfaceJudge

  A judge that is missing, that fails or that answers something else has not judged.
  `judge/2` then says `{:not_judged, reason}`, which is neither a pass nor a fail: count it as
  itself.
  """

  alias AshA2ui.Dynamic.HostCall

  @doc """
  Whether the surface that `spec` describes answers what was asked for, and why.

  `opts` is what the caller of `judge/2` passed, such as the request in the words of the
  person who made it.
  """
  @callback judge(spec :: map, opts :: keyword) :: {:pass, String.t()} | {:fail, String.t()}

  @type verdict :: {:pass, String.t()} | {:fail, String.t()} | {:not_judged, String.t()}

  @doc "The verdict of the configured judge on a spec."
  @spec judge(map, keyword) :: verdict
  def judge(spec, opts \\ []) when is_map(spec) and is_list(opts) do
    case ScopedEnv.get_env(:ash_a2ui, :judge) do
      nil -> {:not_judged, "no judge is configured"}
      judge -> ask(judge, spec, opts)
    end
  end

  defp ask(judge, spec, opts) do
    case HostCall.run("judge #{inspect(judge)}", fn -> judge.judge(spec, opts) end) do
      {:ok, {verdict, reason}} when verdict in [:pass, :fail] and is_binary(reason) ->
        {verdict, reason}

      {:ok, _other} ->
        {:not_judged, "the judge gave no verdict"}

      :failed ->
        {:not_judged, "the judge failed"}
    end
  end
end
