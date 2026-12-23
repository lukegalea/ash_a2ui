defmodule AshA2ui.Verifiers.VerifyCharts do
  @moduledoc """
  Verifies at compile time that `:chart` components are sound: an `action`,
  a `type`, an `x` and at least one `y`; `params` among the action's
  arguments; `band` on `:line` charts only, two entries of one kind;
  `events` on `:line` and `:dots`; `rules` on `:calibration`, which has one
  `y` and says whether its set is `synthetic`; no table- or form-only options on a chart, and no chart-only option
  on another component, where `simulated` or `synthetic` would say nothing.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Dsl
  alias Ash.Resource.Info
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @table_or_form_only ~w(row_actions bulk_actions display date_field end_date_field row_field
                         column_field cell_field cell_mark cell_evidence cell_assurance
                         cell_disagreement cell_receipt cell_sign granularity granularities create_action
                         update_action read_action resource)a

  @chart_only ~w(rules events simulated synthetic)a

  @undeclared_set "a :calibration chart must declare `synthetic true` or `synthetic false`. " <>
                    "A calibration says how often something is right, and without a label a " <>
                    "made-up set is read as a real result. `synthetic true` draws the " <>
                    "\"Synthetic set\" banner; `synthetic false` states that the rows are " <>
                    "predictions and outcomes that really happened"

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    resource = target_resource(dsl_state)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    charts = Enum.filter(entities, &match?(%AshA2ui.Component{name: :chart}, &1))

    others = Enum.filter(entities, &(is_struct(&1, AshA2ui.Component) and &1.name != :chart))

    problem =
      Enum.find_value(others, &misplaced_error(&1, module)) ||
        Enum.find_value(charts, fn chart ->
          chart_error(chart, resource, module) || options_error(chart, module)
        end)

    case problem do
      nil -> :ok
      %DslError{} = e -> {:error, e}
    end
  end

  defp chart_error(chart, resource, module) do
    cond do
      is_nil(chart.action) ->
        error(module, chart, "a :chart component must declare an `action`")

      is_nil(chart.type) ->
        error(module, chart, "a :chart component must declare a `type` (#{types()})")

      is_nil(chart.x) ->
        error(module, chart, "a :chart component must declare `x`")

      chart.y in [nil, []] ->
        error(module, chart, "a :chart component must declare `y` (at least one series)")

      true ->
        shape_error(chart, module) || band_error(chart, resource, module) ||
          undeclared_set_error(chart, module)
    end
  end

  defp shape_error(chart, module) do
    cond do
      chart.type == :calibration and length(chart.y) != 1 ->
        error(module, chart, "a :calibration chart has one `y`, the observed share")

      chart.rules not in [nil, []] and chart.type != :calibration ->
        error(module, chart, "`rules` is `:calibration` only")

      not is_nil(chart.events) and chart.type not in [:line, :dots] ->
        error(module, chart, "`events` is `:line` and `:dots` only")

      true ->
        nil
    end
  end

  defp undeclared_set_error(%{type: :calibration, synthetic: nil} = chart, module),
    do: error(module, chart, @undeclared_set)

  defp undeclared_set_error(_chart, _module), do: nil

  defp misplaced_error(component, module) do
    if option = Enum.find(@chart_only, &declared?(component, &1)) do
      error(module, component, "`#{option}` is a :chart option")
    end
  end

  # `synthetic false` is a statement about a chart's rows, so it is as wrong as
  # `true` on a component that has none.
  defp declared?(component, :synthetic), do: not is_nil(component.synthetic)
  defp declared?(component, option), do: Map.get(component, option) not in [nil, false, []]

  defp types, do: Enum.map_join(AshA2ui.Chart.types(), ", ", &inspect/1)

  defp band_error(chart, resource, module) do
    cond do
      is_nil(chart.band) ->
        params_error(chart, resource, module)

      chart.type != :line ->
        error(module, chart, "`band` is `:line` only")

      not band_same_kind?(List.wrap(chart.band)) ->
        error(
          module,
          chart,
          "`band` takes two numbers or two row-key atoms, never one of each"
        )

      true ->
        params_error(chart, resource, module)
    end
  end

  defp band_same_kind?(band) do
    match?([low, high] when is_number(low) and is_number(high), band) or
      match?([low, high] when is_atom(low) and is_atom(high), band)
  end

  defp params_error(_chart, resource, _module) when not is_atom(resource), do: nil

  defp params_error(_chart, nil, _module), do: nil

  defp params_error(chart, resource, module) when is_atom(resource) do
    case resource && Info.action(resource, chart.action) do
      %{arguments: arguments} ->
        known = Enum.map(arguments, & &1.name)
        unknown = Enum.uniq((chart.params || []) -- known)

        if unknown == [] do
          nil
        else
          error(
            module,
            chart,
            "params #{inspect(unknown)} are not arguments of action #{inspect(chart.action)}"
          )
        end

      _not_found ->
        error(
          module,
          chart,
          "action #{inspect(chart.action)} is not an action of #{inspect(resource)}"
        )
    end
  end

  defp options_error(chart, module) do
    taken = Enum.map(@table_or_form_only, &{&1, Map.get(chart, &1)})

    case Enum.find(taken, fn {option, value} ->
           value not in [nil, false, []] and not (option == :display and value == :list)
         end) do
      nil ->
        nil

      {option, value} ->
        error(
          module,
          chart,
          "#{inspect(option)} #{inspect(value)} is a table or form option; a :chart carries an `action`, `params`, `type`, `x`, `y` and optionally `band`, `rules`, `events`, `simulated` and `synthetic`"
        )
    end
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and Info.resource?(resource), do: resource
    end
  end

  defp error(module, entity, message) do
    key = AshA2ui.Component.key(entity)

    DslError.exception(
      module: module,
      path: [:a2ui, :component, key],
      message: message
    )
  end
end
