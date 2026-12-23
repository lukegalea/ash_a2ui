defmodule AshA2ui.Verifiers.VerifyStepBar do
  @moduledoc """
  Verifies a surface's selectable tables and its `step_bar` (admin catalog
  3.37):

    * `select_row` is only on a `:table`, not drawn as a board, and not
      with `select_context` or `primary_action` (each gives the row its own
      button);
    * a surface declares at most one `step_bar`, and its actions' names are
      unique in it;
    * a step action is a navigation (`href`, `page` or `href_field`) or an
      action (`run`), not both and not neither;
    * `selection` names a `:table` declared `select_row true`, and
      `href_field` and `run` need one; `run` is one of that table's
      `row_actions`;
    * `when_selected` follows a `:table` declared `select_row true` (its
      own `selection:`, else the action's), and `until_selected :hidden`
      needs a `selection`.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.Component
  alias AshA2ui.StepBar.Action
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    components = for %Component{} = component <- entities, do: component

    with :ok <- select_row_error(components, module) do
      case Enum.filter(entities, &is_struct(&1, AshA2ui.StepBar)) do
        [] ->
          :ok

        [bar] ->
          bar_error(bar, components, module)

        [_first, _second | _rest] ->
          error(module, [:a2ui, :step_bar], "step_bar is declared more than once")
      end
    end
  end

  defp select_row_error(components, module) do
    Enum.find_value(components, :ok, fn
      %{select_row: true} = component -> select_row_conflict(component, module)
      _component -> nil
    end)
  end

  defp select_row_conflict(component, module) do
    key = Component.key(component)
    path = [:a2ui, :component, key, :select_row]

    cond do
      component.name != :table ->
        error(module, path, "select_row is for :table components only")

      Map.get(component, :display) == :board ->
        error(
          module,
          path,
          "select_row is not drawn on a board; remove display :board or select_row"
        )

      component.select_context ->
        error(module, path, "#{inspect(key)} declares select_context and select_row; pick one")

      component.primary_action ->
        error(module, path, "#{inspect(key)} declares primary_action and select_row; pick one")

      true ->
        nil
    end
  end

  defp bar_error(bar, components, module) do
    duplicate =
      bar.actions
      |> Enum.frequencies_by(& &1.name)
      |> Enum.find(fn {_name, count} -> count > 1 end)

    case duplicate do
      {name, _count} ->
        error(
          module,
          [:a2ui, :step_bar, :step_action, name],
          "step_action #{inspect(name)} is declared twice"
        )

      nil ->
        tables =
          for %{name: :table, select_row: true} = component <- components,
              into: %{},
              do: {Component.key(component), component}

        Enum.find_value(bar.actions, :ok, &action_error(&1, tables, module))
    end
  end

  defp action_error(action, tables, module) do
    path = [:a2ui, :step_bar, :step_action, action.name]

    problem =
      shape_problem(action) || selection_problem(action, tables) ||
        follow_problem(action, tables)

    case problem do
      nil -> nil
      message -> error(module, path, "step_action #{inspect(action.name)} #{message}")
    end
  end

  # A navigation or an action, not both and not neither.
  defp shape_problem(action) do
    navigation? = not is_nil(action.href || action.page || action.href_field)

    cond do
      action.run && navigation? ->
        "declares both `run` and an address; pick one"

      is_nil(action.run) and not navigation? ->
        "needs an address (`href`, `page` or `href_field`) or `run`"

      true ->
        nil
    end
  end

  defp selection_problem(%{selection: nil} = action, _tables) do
    if action.run || action.href_field,
      do: "reads the selected row: give it `selection`, a table declared select_row true"
  end

  defp selection_problem(%{selection: selection} = action, tables) do
    case tables[selection] do
      nil ->
        "selection #{inspect(selection)} is not a :table declared select_row true" <>
          known(tables)

      table ->
        if action.run && action.run not in table.row_actions,
          do:
            "runs #{inspect(action.run)}, which is not one of #{inspect(selection)}'s row_actions"
    end
  end

  # when_selected follows a select_row table; until_selected waits for one.
  defp follow_problem(action, tables) do
    followed = Action.variant_selection(action)

    cond do
      action.until_selected == :hidden and is_nil(action.selection) ->
        "is hidden until a row is selected: give it `selection`, a table declared select_row true"

      is_nil(action.when_selected) ->
        nil

      is_nil(followed) ->
        "follows a selection with when_selected: name the table (`selection:`) " <>
          "or give the action `selection`"

      is_nil(tables[followed]) ->
        "when_selected follows #{inspect(followed)}, which is not a :table declared " <>
          "select_row true" <> known(tables)

      true ->
        nil
    end
  end

  defp known(tables) when map_size(tables) == 0, do: ""

  defp known(tables),
    do: " (one of: #{tables |> Map.keys() |> Enum.sort() |> Enum.map_join(", ", &inspect/1)})"

  defp error(module, path, message),
    do: {:error, DslError.exception(module: module, path: path, message: message)}
end
