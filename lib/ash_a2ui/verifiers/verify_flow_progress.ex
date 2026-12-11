defmodule AshA2ui.Verifiers.VerifyFlowProgress do
  @moduledoc """
  Verifies a `flow_progress` (admin catalog 3.23):

    * it declares at least one `flow_step`, each under a name unique in the
      flow;
    * `current` names one of its steps;
    * the current step declares no `skip_when_page`: the page a person is
      on is never skipped;
    * a `back_link` sits in the top bar (`placement :top_bar`, 3.29) and
      has an address (`href` or `page`).
  """

  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    case Enum.find(
           Verifier.get_entities(dsl_state, [:a2ui]),
           &is_struct(&1, AshA2ui.FlowProgress)
         ) do
      nil -> :ok
      flow -> flow_error(flow, Verifier.get_persisted(dsl_state, :module))
    end
  end

  defp flow_error(flow, module) do
    names = Enum.map(flow.steps, & &1.name)
    duplicate = names |> Enum.frequencies() |> Enum.find(fn {_name, count} -> count > 1 end)
    current = Enum.find(flow.steps, &(&1.name == flow.current))

    cond do
      names == [] ->
        error(module, [:a2ui, :flow_progress], "flow_progress declares no flow_step")

      duplicate ->
        {name, _count} = duplicate

        error(
          module,
          [:a2ui, :flow_progress, :flow_step, name],
          "flow_step #{inspect(name)} is declared twice"
        )

      is_nil(current) ->
        error(
          module,
          [:a2ui, :flow_progress, :current],
          "flow_progress current #{inspect(flow.current)} is not one of its steps " <>
            "(one of: #{Enum.map_join(names, ", ", &inspect/1)})"
        )

      not is_nil(current.skip_when_page) ->
        error(
          module,
          [:a2ui, :flow_progress, :flow_step, current.name, :skip_when_page],
          "flow_step #{inspect(current.name)} is the current step and cannot be skipped; " <>
            "remove its skip_when_page"
        )

      true ->
        back_link_error(flow, module)
    end
  end

  defp back_link_error(%{back_link: nil}, _module), do: :ok

  defp back_link_error(%{placement: placement}, module) when placement != :top_bar do
    error(
      module,
      [:a2ui, :flow_progress, :back_link],
      "back_link is drawn in the top bar; add placement :top_bar to the flow_progress"
    )
  end

  defp back_link_error(%{back_link: %{href: nil, page: nil}}, module) do
    error(
      module,
      [:a2ui, :flow_progress, :back_link],
      "back_link needs an address: give it href or page"
    )
  end

  defp back_link_error(_flow, _module), do: :ok

  defp error(module, path, message) do
    {:error, DslError.exception(module: module, path: path, message: message)}
  end
end
