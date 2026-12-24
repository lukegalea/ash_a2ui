defmodule AshA2ui.Verifiers.VerifyActionConfirmation do
  @moduledoc """
  Verifies at compile time an action's words that name its record and a
  badge help's values (admin catalog 3.104, `AshA2ui.ActionConfirmation`):

    * an `action` with a `confirmation`, a `success_message` or `style` is
      run by a button that draws them: one of a table's `row_actions`, or a
      field's `field_action` that is a button (not a `:switch`);
    * a `confirmation` has a title that is not blank, and is not declared
      with `prompt_fields` (the prompt is the confirmation), `effects` (its
      dialog asks already) or `optimistic` (nothing is shown before it is
      confirmed);
    * each `%{name}` of the confirmation's title and body and of the
      success message is a public attribute, calculation or aggregate of
      every resource the action runs on: the surface's for a row action,
      the table's for a field action in a table, the context's for one on
      a `:detail` card;
    * a `badge_help_values` entry (on a `row_layout`, or a field drawn as a
      badge) has a `{name}` in a `badge_help` text, every `{name}` of those
      texts has an entry, and each entry names a public attribute,
      calculation or aggregate of the table's resource (of each `:detail`
      card's context resource drawing the field).

  A resource that cannot be read at compile time (a standalone module
  whose `for_resource` is not compiled yet) is not checked.
  """

  use Spark.Dsl.Verifier

  alias AshA2ui.{ActionConfirmation, Component, FormSubmit, RowLayout}
  alias AshA2ui.Verifiers.VerifyRefusals
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    target = Verifier.get_option(dsl_state, [:a2ui], :for_resource) || dsl_state
    module = Verifier.get_persisted(dsl_state, :module)

    problem =
      action_problem(entities, target) || plain_table_problem(entities) ||
        layout_problem(entities, target) ||
        field_badge_problem(entities)

    case problem do
      nil ->
        :ok

      {path, message} ->
        {:error, DslError.exception(module: module, path: path, message: message)}
    end
  end

  # --- actions -------------------------------------------------------------------

  # Only the admin data grid draws a row action that asks or is a link. A
  # table drawn another way (a board, a calendar, a timeline, a matrix,
  # sections, an editable table) draws its row actions as plain buttons,
  # so one that asks would run unasked.
  defp plain_table_problem(entities) do
    actions = for %AshA2ui.Action{} = action <- entities, into: %{}, do: {action.name, action}

    Enum.find_value(entities, fn
      %Component{name: :table} = table ->
        if plain_table?(table) do
          Enum.find_value(table.row_actions, &plain_row_action(table, actions[&1]))
        end

      _other ->
        nil
    end)
  end

  defp plain_table?(table) do
    table.display in [:board, :calendar, :timeline, :matrix] or not is_nil(table.sections) or
      not is_nil(table.editable)
  end

  defp plain_row_action(_table, nil), do: nil

  defp plain_row_action(table, action) do
    case Enum.filter(declared(action), &(&1 in [:confirmation, :style])) do
      [] ->
        nil

      [option | _] ->
        {[:a2ui, :action, action.name, option],
         "action #{inspect(action.name)} declares #{option}, but table " <>
           "#{inspect(Component.key(table))} draws its row actions as plain " <>
           "buttons (display #{inspect(table.display)}, sections or editable): it would run " <>
           "unasked. Declare it on a table drawn as a list of rows"}
    end
  end

  defp action_problem(entities, target) do
    users = users(entities, target)

    Enum.find_value(entities, fn
      %AshA2ui.Action{} = action ->
        declared = declared(action)

        if declared != [] do
          path = [:a2ui, :action, action.name, hd(declared)]
          why = why(action, declared, Map.get(users, action.name, []))
          why && {path, "action #{inspect(action.name)} declares #{hd(declared)} " <> why}
        end

      _other ->
        nil
    end)
  end

  defp declared(action) do
    for {option, set?} <- [
          confirmation: not is_nil(action.confirmation),
          success_message: not is_nil(action.success_message),
          style: action.style == :link
        ],
        set?,
        do: option
  end

  defp why(_action, _declared, []) do
    "but no button that draws it runs the action: list it in a table's row_actions, or " <>
      "name it in a field's field_action that is not a :switch"
  end

  defp why(%{confirmation: %{title: title}} = action, _declared, users) do
    cond do
      String.trim(title) == "" ->
        "with a blank title"

      action.prompt_fields != [] ->
        "and prompt_fields: the prompt is the action's confirmation, drop one of them"

      not is_nil(action.effects) ->
        "and effects: their dialog asks before the action runs already, drop one of them"

      not is_nil(action.optimistic) ->
        "and optimistic: nothing is shown before the person confirms, drop one of them"

      true ->
        unknown_placeholder(action, users)
    end
  end

  defp why(action, _declared, users), do: unknown_placeholder(action, users)

  defp unknown_placeholder(action, users) do
    for {option, text} <- ActionConfirmation.texts(action),
        name <- FormSubmit.placeholders(text),
        resource <- users,
        VerifyRefusals.readable?(resource),
        not Enum.any?(ActionConfirmation.public_fields(resource), &(Atom.to_string(&1) == name)) do
      "whose #{option} names %{#{name}}, which is not a public attribute, calculation or " <>
        "aggregate of #{describe(resource)}, a resource the action runs on"
    end
    |> List.first()
  end

  defp describe(resource) when is_atom(resource), do: inspect(resource)
  defp describe(_dsl_state), do: "the surface's resource"

  # The resources each action is run on by a button that draws its words, by name.
  defp users(entities, target) do
    contexts =
      for %AshA2ui.Context{} = each <- entities, into: %{}, do: {each.name, each.resource}

    fields = for %AshA2ui.Field{} = each <- entities, into: %{}, do: {each.name, each}

    rows =
      for %Component{name: :table, row_actions: actions} <- entities,
          action <- actions,
          do: {action, target}

    field_buttons =
      for %Component{name: name, fields: [_ | _] = names} = component <- entities,
          name in [:table, :detail],
          field_name <- names,
          %AshA2ui.Field{field_action: action} = field <- [fields[field_name]],
          action,
          not AshA2ui.Switch.toggle?(field),
          resource = component_resource(component, contexts, target),
          do: {action, resource}

    (rows ++ field_buttons)
    |> Enum.uniq()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp component_resource(%Component{name: :table} = table, _contexts, target),
    do: Component.resource(table, target)

  defp component_resource(%Component{name: :detail, context: context}, contexts, _target),
    do: contexts[context]

  # --- badge help values -----------------------------------------------------------

  defp layout_problem(entities, target) do
    Enum.find_value(entities, fn
      %Component{name: :table, row_layout: %RowLayout{badge_help_values: [_ | _]} = layout} =
          table ->
        values_problem(
          layout.badge_help,
          layout.badge_help_values,
          [Component.resource(table, target)]
        )
        |> at([:a2ui, :component, Component.key(table), :row_layout, :badge_help_values])

      _other ->
        nil
    end)
  end

  defp field_badge_problem(entities) do
    contexts =
      for %AshA2ui.Context{} = each <- entities, into: %{}, do: {each.name, each.resource}

    Enum.find_value(entities, fn
      %AshA2ui.Field{badge_help_values: [_ | _]} = field ->
        resources =
          for %Component{name: :detail, fields: [_ | _] = names, context: context} <- entities,
              field.name in names,
              resource = contexts[context],
              do: resource

        values_problem(field.badge_help, field.badge_help_values, resources)
        |> at([:a2ui, :field, field.name, :badge_help_values])

      _other ->
        nil
    end)
  end

  defp at(nil, _path), do: nil
  defp at(message, path), do: {path, message}

  defp values_problem(helps, values, resources) do
    used = helps |> Enum.flat_map(fn {_value, text} -> RowLayout.value_names(text) end)
    names = Enum.map(values, fn {name, _field} -> Atom.to_string(name) end)

    cond do
      name = Enum.find(names, &(&1 not in used)) ->
        "badge_help_values names #{name}, but no badge_help text has {#{name}}"

      name = Enum.find(used, &(&1 not in names)) ->
        "a badge_help text has {#{name}}, but badge_help_values gives it no value"

      true ->
        unknown_value_field(values, resources)
    end
  end

  defp unknown_value_field(values, resources) do
    for {name, field} <- values,
        resource <- resources,
        VerifyRefusals.readable?(resource),
        not ActionConfirmation.field?(resource, field) do
      "badge_help_values #{name}: #{inspect(field)} is not a public attribute, calculation " <>
        "or aggregate of #{describe(resource)}"
    end
    |> List.first()
  end
end
