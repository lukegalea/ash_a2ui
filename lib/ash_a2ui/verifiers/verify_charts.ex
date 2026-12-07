defmodule AshA2ui.Verifiers.VerifyCharts do
  @moduledoc """
  Verifies at compile time that `:chart` components are sound: an `action`,
  a `type`, an `x` and at least one `y`; `params` among the action's
  arguments; `band` on `:line` charts only, two entries of one kind; no
  table- or form-only options on a chart.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Dsl
  alias Ash.Resource.Info
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @table_or_form_only ~w(row_actions bulk_actions display date_field end_date_field row_field
                         column_field cell_field granularity granularities create_action
                         update_action read_action resource)a

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    resource = target_resource(dsl_state)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    charts = Enum.filter(entities, &match?(%AshA2ui.Component{name: :chart}, &1))

    case Enum.find_value(charts, fn chart ->
           chart_error(chart, resource, module) || options_error(chart, module)
         end) do
      nil -> :ok
      %DslError{} = e -> {:error, e}
    end
  end

  defp chart_error(chart, resource, module) do
    cond do
      is_nil(chart.action) ->
        error(module, chart, "a :chart component must declare an `action`")

      is_nil(chart.type) ->
        error(module, chart, "a :chart component must declare a `type` (:line or :stacked_bar)")

      is_nil(chart.x) ->
        error(module, chart, "a :chart component must declare `x`")

      chart.y in [nil, []] ->
        error(module, chart, "a :chart component must declare `y` (at least one series)")

      true ->
        band_error(chart, resource, module)
    end
  end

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
          "#{inspect(option)} #{inspect(value)} is a table or form option; a :chart carries an `action`, `params`, `type`, `x`, `y` and optionally `band`"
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
