defmodule AshA2ui.Test.CompositionLadder do
  @moduledoc """
  The ladder a composed surface is evaluated on, one rung after the other:

    1. `:schema` — the spec is valid against `AshA2ui.Dynamic.spec_schema/2`;
    2. `:executable` — `AshA2ui.Dynamic.resolve/2` takes it, over what the host allows;
    3. `:judged` — the host's `AshA2ui.Dynamic.Judge` says that it answers the request.

  A rung below one that failed is not climbed. `evaluate/3` says what happened on each, and
  `tally/1` counts. What was not judged is counted as that, and never as a pass.
  """

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.{Error, Judge}
  alias AshA2ui.Test.SchemaHelper

  @type result :: %{
          schema: :pass | {:fail, [String.t()]},
          executable: :pass | {:fail, [String.t()]} | :not_reached,
          judged: Judge.verdict()
        }

  @spec evaluate(map, keyword, keyword) :: result
  def evaluate(spec, host, judge_opts \\ []) do
    with {:schema, :ok} <- {:schema, schema(spec, host)},
         {:executable, {:ok, surface}} <- {:executable, Dynamic.resolve(spec, host)} do
      %{schema: :pass, executable: :pass, judged: Judge.judge(surface.spec, judge_opts)}
    else
      {:schema, {:error, errors}} ->
        %{schema: {:fail, errors}, executable: :not_reached, judged: unreached("schema")}

      {:executable, {:error, errors}} ->
        %{
          schema: :pass,
          executable: {:fail, Error.messages(errors)},
          judged: unreached("executable")
        }
    end
  end

  @spec tally([result]) :: %{atom => non_neg_integer}
  def tally(results) do
    counts = Enum.frequencies_by(results, &outcome/1)

    Map.merge(%{schema: 0, executable: 0, judge: 0, not_judged: 0, pass: 0}, counts)
  end

  # The rung it stopped on, or that it passed them all.
  defp outcome(%{schema: {:fail, _errors}}), do: :schema
  defp outcome(%{executable: {:fail, _errors}}), do: :executable
  defp outcome(%{judged: {:fail, _reason}}), do: :judge
  defp outcome(%{judged: {:not_judged, _reason}}), do: :not_judged
  defp outcome(%{judged: {:pass, _reason}}), do: :pass

  defp unreached(rung), do: {:not_judged, "it failed the rung before: #{rung}"}

  defp schema(spec, host) do
    host[:allowlist]
    |> Dynamic.spec_schema(Keyword.take(host, [:sources]))
    |> SchemaHelper.build_schema()
    |> SchemaHelper.validate(spec)
  end
end
