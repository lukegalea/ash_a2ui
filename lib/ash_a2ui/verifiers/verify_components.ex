defmodule AshA2ui.Verifiers.VerifyComponents do
  @moduledoc """
  Verifies at compile time that the surface's component set is sound:

    * component keys (`as` name, or the kind for unnamed components) are
      unique — in particular, at most one `:table` and one `:detail` may
      omit their names,
    * at most one `:form` component is declared,
    * `success_from` and `success_messages` come together, on a `:form`,
    * only `:table` and `:detail` components may carry an `as` name,
    * only `:table` components may name a `resource` (a related table), it
      must be an Ash resource, and a related table is read-only — no
      `row_actions`, `editable` or `sections`,

  and that `action` entities (per-action refresh metadata) are sound:

    * action names are unique,
    * every `action` names an action reachable from the surface (listed in a
      table's `row_actions` or `bulk_actions`, or the form's create/update
      action),
    * every `refreshes` entry names a declared `:table` component key.

  Raises `Spark.Error.DslError` (surfaced by Spark as a compile-time
  diagnostic) on failure. Unlike the other verifiers this one needs no
  resolved resource — it checks the DSL section against itself.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.Component
  alias AshA2ui.World.Fork
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    components = entities(dsl_state, AshA2ui.Component)
    actions = entities(dsl_state, AshA2ui.Action)

    with :ok <- verify_named_tables_only(components, module),
         :ok <- verify_related_tables(components, target_resource(dsl_state), module),
         :ok <- verify_unique_keys(components, module),
         :ok <- verify_single_form(components, module),
         :ok <- verify_success_messages(components, module),
         :ok <- verify_unique_action_names(actions, module),
         :ok <- verify_action_references(actions, components, dsl_state, module) do
      verify_refresh_targets(actions, components, target_resource(dsl_state), module)
    end
  end

  defp verify_named_tables_only(components, module) do
    case Enum.find(
           components,
           &(&1.name not in [
               :table,
               :detail,
               :report,
               :chart,
               :tape,
               :receipt,
               :log_tail,
               :tree,
               :diff,
               :graph
             ] and
               not is_nil(&1.as))
         ) do
      nil ->
        :ok

      component ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :component, component.name],
           message:
             "component #{inspect(component.name)} cannot be named #{inspect(component.as)}: " <>
               "only :table, :detail, :report, :chart, :tape, :receipt, :log_tail, :tree, :diff and :graph components " <>
               "may carry a distinguishing name"
         )}
    end
  end

  # A related table reads another resource as the surface's actor; it shows
  # rows, it does not act on them (row actions, inline edits and sections are
  # all dispatched against the surface resource).
  defp verify_related_tables(components, target, module) do
    Enum.reduce_while(components, :ok, fn component, :ok ->
      case verify_related_table(component, target, module) do
        :ok -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp verify_related_table(%Component{resource: nil}, _target, _module), do: :ok

  defp verify_related_table(%Component{name: name} = component, _target, module)
       when name != :table do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :component, Component.key(component), :resource],
       message:
         "component #{inspect(name)} cannot name a resource: only :table components " <>
           "may read another resource (a related table)"
     )}
  end

  defp verify_related_table(%Component{resource: resource} = component, target, module) do
    key = Component.key(component)

    cond do
      not (Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource)) ->
        related_error(module, key, :resource, "#{inspect(resource)} is not an Ash resource")

      resource == target ->
        :ok

      component.row_actions != [] ->
        related_error(
          module,
          key,
          :row_actions,
          "a related table is read-only: row_actions are dispatched against the surface " <>
            "resource, not #{inspect(resource)}"
        )

      not is_nil(component.editable) ->
        related_error(module, key, :editable, "a related table is read-only: no editable block")

      not is_nil(component.sections) ->
        related_error(module, key, :sections, "a related table cannot declare sections")

      true ->
        :ok
    end
  end

  defp related_error(module, key, option, detail) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :component, key, option],
       message: "related table #{inspect(key)}: #{detail}"
     )}
  end

  defp verify_unique_keys(components, module) do
    components
    |> Enum.frequencies_by(&Component.key/1)
    |> Enum.find(fn {_key, count} -> count > 1 end)
    |> case do
      nil ->
        :ok

      {key, _count} ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :component, key],
           message:
             "duplicate component name #{inspect(key)}: component names must be unique — " <>
               "give each additional :table a distinguishing name " <>
               "(`component :table, :my_name do ... end`)"
         )}
    end
  end

  defp verify_single_form(components, module) do
    if Enum.count(components, &(&1.name == :form)) > 1 do
      {:error,
       DslError.exception(
         module: module,
         path: [:a2ui, :component, :form],
         message: "at most one :form component may be declared per surface"
       )}
    else
      :ok
    end
  end

  defp verify_success_messages(components, module) do
    Enum.reduce_while(components, :ok, fn component, :ok ->
      case success_problem(component) do
        nil ->
          {:cont, :ok}

        {option, message} ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: [:a2ui, :component, component.name, option],
              message: message
            )}}
      end
    end)
  end

  defp success_problem(%{success_from: nil, success_messages: []}), do: nil

  defp success_problem(%{name: name}) when name != :form,
    do: {:success_from, "success_from and success_messages are only valid on a :form component"}

  defp success_problem(%{success_from: nil}),
    do: {:success_messages, "success_messages needs success_from: the result's key they follow"}

  defp success_problem(%{success_messages: []}),
    do: {:success_from, "success_from needs success_messages: the words for each value"}

  defp success_problem(_form), do: nil

  defp verify_unique_action_names(actions, module) do
    actions
    |> Enum.frequencies_by(& &1.name)
    |> Enum.find(fn {_name, count} -> count > 1 end)
    |> case do
      nil ->
        :ok

      {name, _count} ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, name],
           message: "duplicate action entity #{inspect(name)}: action names must be unique"
         )}
    end
  end

  # An `action` entity is refresh metadata for a client-reachable action:
  # a row action of some table, a detail field's field_action, a table's
  # editable update_action (inline cell editing), or the form's create/update action (including the
  # primary-action defaults a form or editable block falls back to, when
  # the resource is resolvable).
  defp verify_action_references(actions, components, dsl_state, module) do
    reachable = reachable_actions(components, dsl_state)

    # `action :fork_world` is a button of the surface itself: see VerifyWorlds.
    reached? = &(MapSet.member?(reachable, &1.name) or &1.name == Fork.action())

    case Enum.reject(actions, reached?) |> List.first() do
      nil ->
        :ok

      action ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, action.name],
           message: """
           action #{inspect(action.name)} is not reachable from any component.

           `action` entities attach refresh metadata to a table's row_actions entry, \
           a detail field's field_action, a page header's header_action, an act of pinned_acts or the form's \
           create/update action. \
           Reachable actions: #{inspect(MapSet.to_list(reachable))}
           """
         )}
    end
  end

  @doc false
  def reachable_actions(components, dsl_state) do
    target = target_resource(dsl_state)
    form = Enum.find(components, &(&1.name == :form))

    components
    |> Enum.flat_map(fn component ->
      component.row_actions ++
        component.bulk_actions ++
        Enum.reject([component.create_action, component.update_action], &is_nil/1)
    end)
    |> Enum.concat(form_defaults(form, target))
    |> Enum.concat(editable_actions(components, target))
    |> Enum.concat(field_actions(Verifier.get_entities(dsl_state, [:a2ui]), components))
    |> Enum.concat(header_actions(Verifier.get_entities(dsl_state, [:a2ui])))
    |> Enum.concat(save_bar_actions(Verifier.get_entities(dsl_state, [:a2ui])))
    |> MapSet.new()
  end

  # The actions a save bar's confirm runs after a save (catalog 3.11), and
  # those it chooses per record (3.105).
  defp save_bar_actions(entities) do
    for %AshA2ui.SaveBar{confirm: %{then_action: action} = confirm} <- entities,
        action,
        chosen <- [action | Keyword.values(confirm.then_action_when || [])],
        do: chosen
  end

  @doc false
  # The actions a page header's buttons run (catalog 3.5), and the pinned acts (3.73),
  # or that a link of them leads to (3.102).
  def header_actions(entities) do
    for %kind{actions: actions} when kind in [AshA2ui.PageHeader, AshA2ui.PinnedActs] <- entities,
        act <- actions,
        run = AshA2ui.PageHeader.Action.act(act),
        run,
        do: run
  end

  @doc false
  # The field actions of the fields a `:detail` card (catalog 3.2) or a
  # table's rows (3.9) show.
  # `alternatives?: false` leaves out the actions a field chooses per record
  # (`field_action_when`, 3.105), which a dynamic spec does not carry.
  def field_actions(entities, components, alternatives? \\ true) do
    shown =
      for %Component{name: name, fields: fields} when name in [:detail, :table] <- components,
          field <- fields || [],
          into: MapSet.new(),
          do: field

    for %AshA2ui.Field{field_action: action, name: name} = field <- entities,
        action && MapSet.member?(shown, name),
        chosen <- [
          action | if(alternatives?, do: Keyword.values(field.field_action_when || []), else: [])
        ],
        uniq: true,
        do: chosen
  end

  # The update actions editable blocks commit through (declared, or the
  # primary update they fall back to when the resource is resolvable, and
  # the actions of their `update_action_when`).
  defp editable_actions(components, target) do
    components
    |> Enum.filter(& &1.editable)
    |> Enum.flat_map(fn %{editable: editable} ->
      editable_action(editable.update_action, target) ++
        Keyword.values(editable.update_action_when || [])
    end)
  end

  defp editable_action(nil, nil), do: []

  defp editable_action(nil, target) do
    case ResourceInfo.primary_action(target, :update) do
      %{name: name} -> [name]
      nil -> []
    end
  end

  defp editable_action(declared, _target), do: [declared]

  @doc false
  # Every action the form's one submit button runs (ResolvedView's rule: a
  # form bound to a context only edits).
  def form_actions(components, target) do
    case Enum.find(components, &(&1.name == :form)) do
      nil -> []
      %{context: context} = form when not is_nil(context) -> List.wrap(form.update_action)
      form -> declared_form_actions(form) ++ form_defaults(form, target)
    end
  end

  defp declared_form_actions(form),
    do: Enum.reject([form.create_action, form.update_action], &is_nil/1)

  # The primary create/update actions a form falls back to when it omits
  # create_action/update_action.
  defp form_defaults(nil, _target), do: []
  defp form_defaults(_form, nil), do: []

  defp form_defaults(form, target) do
    [{form.create_action, :create}, {form.update_action, :update}]
    |> Enum.filter(fn {declared, _type} -> is_nil(declared) end)
    |> Enum.flat_map(fn {_declared, type} ->
      case ResourceInfo.primary_action(target, type) do
        %{name: name} -> [name]
        nil -> []
      end
    end)
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and ResourceInfo.resource?(resource), do: resource
    end
  end

  defp verify_refresh_targets(actions, components, resource, module) do
    tables =
      for %{name: :table} = component <- components,
          into: %{},
          do: {Component.key(component), component}

    with :ok <- verify_refresh_tables(actions, tables, module) do
      verify_refresh_sections(actions, tables, resource, module)
    end
  end

  # `refreshes board: [:open]` names lanes: only a set whose sections are
  # enumerated has names to check, and each must be one of its values.
  defp verify_refresh_sections(actions, tables, resource, module) do
    problem =
      for(
        %{refreshes: [_ | _] = targets} = action <- actions,
        {key, values} <- targets,
        do: {action, key, refresh_sections_problem(tables[key], values, resource)}
      )
      |> Enum.find(&elem(&1, 2))

    case problem do
      nil ->
        :ok

      {action, key, text} ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, action.name, :refreshes],
           message:
             "action #{inspect(action.name)} refreshes sections of #{inspect(key)}: #{text}"
         )}
    end
  end

  defp refresh_sections_problem(_table, [], _resource),
    do: "name at least one of them, or leave the table out to refresh none"

  defp refresh_sections_problem(
         %{sections: %{source: nil, from_rows?: false} = sections},
         values,
         resource
       ) do
    with resource when not is_nil(resource) <- resource,
         {:ok, all} <- AshA2ui.Board.enumerated_values(resource, sections.scope_by),
         shown = sections.values || all,
         unknown when not is_nil(unknown) <-
           Enum.find(values, &is_nil(AshA2ui.Board.match_value(&1, shown))) do
      "#{inspect(unknown)} is not one of its sections (#{Enum.map_join(shown, ", ", &inspect/1)})"
    else
      _sound_or_not_checkable -> nil
    end
  end

  defp refresh_sections_problem(_table, _values, _resource),
    do: "its sections are not the enumerated values of an attribute; name the table alone"

  defp verify_refresh_tables(actions, tables, module) do
    Enum.reduce_while(actions, :ok, fn action, :ok ->
      targets = action.refreshes |> List.wrap() |> Enum.map(&refresh_table/1)

      case Enum.find(targets, &(not is_map_key(tables, &1))) do
        nil ->
          {:cont, :ok}

        unknown ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: [:a2ui, :action, action.name, :refreshes],
              message: """
              action #{inspect(action.name)} refreshes unknown table component #{inspect(unknown)}.

              Every refreshes entry must name a declared :table component (the unnamed table \
              is :table). Declared tables: #{inspect(Map.keys(tables))}
              """
            )}}
      end
    end)
  end

  defp refresh_table({key, _sections}), do: key
  defp refresh_table(key), do: key

  defp entities(dsl_state, struct_module) do
    dsl_state
    |> Verifier.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, struct_module))
  end
end
