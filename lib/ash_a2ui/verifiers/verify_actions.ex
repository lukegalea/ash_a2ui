defmodule AshA2ui.Verifiers.VerifyActions do
  @moduledoc """
  Verifies at compile time that every action referenced by a component exists
  on the resolved resource with a compatible type:

    * `read_action` must exist and be of type `:read`,
    * `create_action` must exist and be of type `:create`,
    * `update_action` must exist and be of type `:update`,
    * every entry in `row_actions` must exist (any type — destroy and generic
      actions are allowed),

  and that `action` entity metadata is sound against the resource:

    * `prompt_fields` may only be declared on actions that a button asks
      for them before: a table's `row_actions` or `bulk_actions`, or the
      `run` of a `header_action` or of an `act` of `pinned_acts`, which then
      runs it on a record of the surface's resource. Every entry must be an
      argument or accepted attribute of the Ash action (the prompt values
      are cast against them),
    * `visible_when` may only be declared on row or bulk actions; its keys must be
      public attributes or public expression calculations, and its values
      must cast to the field's type (`nil` and per-member list values
      included),
    * `via` (host-delegated dispatch) may only be declared on row or bulk
      actions,
      and is mutually exclusive with `prompt_fields` — the prompt collects
      values cast against the direct Ash action, which `via` bypasses,
    * `confirm` may only be declared on row actions, and not with
      `prompt_fields`: the prompt is that action's confirmation,
    * `tone` may only be declared on an action that a button drawn in a
      tone runs (a row, bulk, field or page header one, or the form's
      submit). The submit is one button for creating and editing, so an
      action that only the submit runs has the tone when both do,
    * every `prompt_options` scope names one of the action's
      `prompt_fields` that is a relationship select (an explicit
      `relationship` on its `field` entity, or a `belongs_to`
      `source_attribute`), its `read_action` is a read action of the
      relationship's destination, and its `record_argument` is an argument
      of that action — at most one scope per field, on a resource with a
      single-attribute primary key (the row's key is the argument's value).

  Raises `Spark.Error.DslError` (surfaced by Spark as a compile-time
  diagnostic) on failure. Skipped when no resource can be resolved (standalone
  UI module without `for_resource`) — `AshA2ui.Info.resource!/1` reports that
  at runtime.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias AshA2ui.Verifiers.{VerifyComponents, VerifyRefusals}
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @typed_options [read_action: :read, create_action: :create, update_action: :update]

  @impl true
  def verify(dsl_state) do
    case target_resource(dsl_state) do
      nil ->
        :ok

      target ->
        module = Verifier.get_persisted(dsl_state, :module)

        with :ok <- verify_components(dsl_state, target, module) do
          verify_action_settings(dsl_state, target, module)
        end
    end
  end

  defp verify_components(dsl_state, target, module) do
    dsl_state
    |> components()
    |> Enum.reduce_while(:ok, fn component, :ok ->
      case verify_component(component, target, module) do
        :ok -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp verify_component(component, target, module) do
    # A related table's read_action belongs to its own resource (it has no
    # row actions: VerifyComponents).
    target = AshA2ui.Component.resource(component, target)

    with :ok <- verify_typed_actions(component, target, module) do
      verify_row_actions(component, target, module)
    end
  end

  defp verify_typed_actions(component, target, module) do
    Enum.reduce_while(@typed_options, :ok, fn {option, type}, :ok ->
      case verify_typed_action(component, Map.fetch!(component, option), option, type,
             target: target,
             module: module
           ) do
        :ok -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp verify_typed_action(_component, nil, _option, _type, _ctx), do: :ok

  defp verify_typed_action(component, name, option, type, ctx) do
    case Info.action(ctx[:target], name) do
      nil ->
        {:error,
         DslError.exception(
           module: ctx[:module],
           path: [:a2ui, :component, component.name, option],
           message: "#{option} #{inspect(name)} does not exist on #{inspect(resource_name(ctx))}"
         )}

      %{type: ^type} ->
        :ok

      %{type: actual} ->
        {:error,
         DslError.exception(
           module: ctx[:module],
           path: [:a2ui, :component, component.name, option],
           message:
             "#{option} #{inspect(name)} must be of type #{inspect(type)}, " <>
               "but it is a #{inspect(actual)} action"
         )}
    end
  end

  defp verify_row_actions(component, target, module) do
    case Enum.find(component.row_actions, &is_nil(Info.action(target, &1))) do
      nil ->
        :ok

      missing ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :component, component.name, :row_actions],
           message:
             "row action #{inspect(missing)} does not exist on " <>
               inspect(resource_name(target: target, module: module))
         )}
    end
  end

  # --- action entity metadata (prompt_fields / visible_when) -----------------

  defp verify_action_settings(dsl_state, target, module) do
    row_action_names =
      dsl_state
      |> components()
      |> Enum.flat_map(& &1.row_actions)
      |> MapSet.new()

    # Bulk actions take visible_when and via per record, and prompt_fields
    # as one prompt for the whole run (VerifyBulkActions refuses a field
    # scoped per row on them).
    per_record_names =
      dsl_state
      |> components()
      |> Enum.flat_map(& &1.bulk_actions)
      |> MapSet.new()
      |> MapSet.union(row_action_names)

    # A button of the page header or of the pinned acts shows by the conditions of its
    # action on its record (`AshA2ui.PageHeader.offered?/3`), as a row's does.
    shown_names = MapSet.union(per_record_names, page_act_runs(dsl_state))

    painted = painted_names(dsl_state, per_record_names)
    submits = VerifyComponents.form_actions(components(dsl_state), target)
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    # A header_action or an act of pinned_acts that runs the action asks for
    # its prompt_fields as a row asks.
    prompted = MapSet.union(per_record_names, page_act_runs(dsl_state, :run))

    toned =
      for %AshA2ui.Action{tone: tone, name: name} <- entities,
          tone,
          do: name

    declared =
      entities
      |> Enum.filter(&is_struct(&1, AshA2ui.Field))
      |> Map.new(&{&1.name, &1})

    acts = VerifyRefusals.offered(entities, target)

    entities
    |> Enum.filter(&is_struct(&1, AshA2ui.Action))
    |> Enum.reduce_while(:ok, fn setting, :ok ->
      with :ok <-
             verify_action_setting(
               setting,
               {row_action_names, per_record_names, prompted, shown_names},
               {target, declared},
               module
             ),
           :ok <- verify_prompt_resource(setting, acts, {target, per_record_names}, module),
           :ok <- verify_tone(setting, painted, submits -- toned, {submits, module}) do
        {:cont, :ok}
      else
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  # A prompt's inputs are those of the surface's resource (its arguments and
  # accepted attributes, read and cast there), so a header_action or an act
  # that asks for them runs the action on a record of that resource. Where a row
  # or bulk action asks for them, an act on a context of another resource runs
  # the action with no input, as it did before acts asked.
  defp verify_prompt_resource(%{prompt_fields: []}, _acts, _context, _module), do: :ok

  defp verify_prompt_resource(setting, acts, {target, per_record_names}, module) do
    asked? = MapSet.member?(per_record_names, setting.name)

    case Enum.find(acts, fn {_path, resource, name} ->
           not asked? and name == setting.name and resource != target
         end) do
      nil ->
        :ok

      {[:a2ui, place, act], resource, _name} ->
        kind = if place == :pinned_acts, do: "act", else: "header_action"

        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, setting.name, :prompt_fields],
           message:
             "action #{inspect(setting.name)} declares prompt_fields, and #{kind} " <>
               "#{inspect(act)} runs it on a record of #{inspect(resource)}. A prompt asks " <>
               "for the arguments of the surface's #{inspect(target)}: run it on a context " <>
               "of that resource"
         )}
    end
  end

  # The actions the buttons of the page header and the pinned acts run, and with `:act`
  # those a link of them leads to (3.102), which is offered by its conditions too but
  # asks for nothing: only a button that runs the action prompts.
  defp page_act_runs(dsl_state, which \\ :act) do
    for %place{actions: acts} <- Verifier.get_entities(dsl_state, [:a2ui]),
        place in [AshA2ui.PageHeader, AshA2ui.PinnedActs],
        act <- acts,
        run = if(which == :run, do: act.run, else: AshA2ui.PageHeader.Action.act(act)),
        run,
        into: MapSet.new(),
        do: run
  end

  # The actions with a button of their own: each of them is drawn in its tone.
  defp painted_names(dsl_state, per_record_names) do
    entities = Verifier.get_entities(dsl_state, [:a2ui])

    entities
    |> VerifyComponents.field_actions(components(dsl_state))
    |> Enum.concat(VerifyComponents.header_actions(entities))
    |> MapSet.new()
    |> MapSet.union(per_record_names)
  end

  defp verify_tone(%{tone: nil}, _painted, _untoned, _context), do: :ok

  defp verify_tone(setting, painted, untoned, {submits, module}) do
    cond do
      MapSet.member?(painted, setting.name) ->
        :ok

      setting.name not in submits ->
        tone_error(
          setting,
          module,
          "none of the buttons drawn in a tone runs it: a row, bulk or field action's, a " <>
            "page header's, or the form's submit"
        )

      untoned != [] ->
        tone_error(
          setting,
          module,
          "the form's one submit button also runs #{Enum.map_join(untoned, ", ", &inspect/1)}, " <>
            "which does not: declare the tone on every action the submit runs, or on none"
        )

      true ->
        :ok
    end
  end

  defp tone_error(setting, module, why) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :action, setting.name, :tone],
       message:
         "action #{inspect(setting.name)} declares tone #{inspect(setting.tone)}, but " <> why
     )}
  end

  defp verify_action_setting(
         setting,
         {row_action_names, per_record_names, prompted, shown_names},
         {target, declared},
         module
       ) do
    with :ok <- verify_prompted(setting, prompted, module),
         :ok <- verify_row_action_only(setting, :visible_when, shown_names, module),
         :ok <- verify_row_action_only(setting, :via, per_record_names, module),
         :ok <- verify_via_exclusivity(setting, module),
         # The prompt of an act is its confirmation as a row's is: said before
         # that an act has no confirm of its own.
         :ok <- verify_confirm_exclusivity(setting, module),
         :ok <- verify_row_action_only(setting, :confirm, row_action_names, module),
         :ok <- verify_prompt_fields(setting, target, module),
         :ok <- verify_prompt_options(setting, target, declared, module) do
      verify_visible_when(setting, target, module)
    end
  end

  defp verify_prompted(%{prompt_fields: []}, _prompted, _module), do: :ok

  defp verify_prompted(setting, prompted, module) do
    if MapSet.member?(prompted, setting.name) do
      :ok
    else
      {:error,
       DslError.exception(
         module: module,
         path: [:a2ui, :action, setting.name, :prompt_fields],
         message:
           "action #{inspect(setting.name)} declares prompt_fields, but no button asks for " <>
             "them: it is not listed in any table's row_actions or bulk_actions, and no " <>
             "header_action or act of pinned_acts runs it"
       )}
    end
  end

  # prompt_options scopes a relationship prompt field's options per row
  # through a destination read action that receives the row's primary key.
  defp verify_prompt_options(%{prompt_options: scopes} = setting, target, declared, module)
       when is_list(scopes) and scopes != [] do
    Enum.reduce_while(scopes, :ok, fn scope, :ok ->
      case verify_prompt_option(setting, scope, target, declared) do
        :ok ->
          {:cont, :ok}

        {:error, message} ->
          {:halt,
           {:error,
            DslError.exception(
              module: module,
              path: [:a2ui, :action, setting.name, :prompt_options, scope.field],
              message: message
            )}}
      end
    end)
  end

  defp verify_prompt_options(_setting, _target, _declared, _module), do: :ok

  defp verify_prompt_option(setting, scope, target, declared) do
    name = inspect(scope.field)

    with :ok <-
           check(scope.field in setting.prompt_fields, fn ->
             "prompt_options #{name} is not one of the prompt_fields of action " <>
               "#{inspect(setting.name)} (#{inspect(setting.prompt_fields)})"
           end),
         :ok <-
           check(Enum.count(setting.prompt_options, &(&1.field == scope.field)) == 1, fn ->
             "prompt_options #{name} is declared more than once on action #{inspect(setting.name)}"
           end),
         :ok <-
           check(match?([_key], Info.primary_key(target)), fn ->
             "prompt_options #{name}: #{inspect(target)} has a composite primary key; " <>
               "record_argument receives a single key value"
           end),
         {:ok, destination} <- prompt_destination(target, declared, scope.field),
         {:ok, read} <- scope_read_action(destination, scope.read_action),
         :ok <-
           check(Enum.any?(read.arguments, &(&1.name == scope.record_argument)), fn ->
             "prompt_options #{name}: record_argument #{inspect(scope.record_argument)} is not an " <>
               "argument of read action #{inspect(scope.read_action)} on #{inspect(destination)} " <>
               "(arguments: #{inspect(Enum.map(read.arguments, & &1.name))})"
           end) do
      # The scope read receives record_argument and nothing else, so any
      # other argument it requires would fail every prompt on the field.
      required =
        for %{allow_nil?: false, default: nil, name: arg} <- read.arguments,
            arg != scope.record_argument,
            do: arg

      check(required == [], fn ->
        "prompt_options #{name}: read action #{inspect(scope.read_action)} on " <>
          "#{inspect(destination)} has other required arguments #{inspect(required)}; the " <>
          "scope read passes only record_argument #{inspect(scope.record_argument)}, so give " <>
          "them a default or allow_nil? true"
      end)
    end
  end

  defp check(true, _message), do: :ok
  defp check(false, message), do: {:error, message.()}

  # The destination of a prompt field's relationship select: the field
  # entity's explicit `relationship`, else the belongs_to whose
  # source_attribute it is (the rule ResolvedView applies).
  defp prompt_destination(target, declared, field) do
    relationship =
      case declared[field] do
        %{relationship: relationship} when not is_nil(relationship) ->
          Info.relationship(target, relationship)

        _inferred ->
          target
          |> Info.relationships()
          |> Enum.find(&(&1.type == :belongs_to and &1.source_attribute == field))
      end

    case relationship do
      %{destination: destination} ->
        {:ok, destination}

      nil ->
        {:error,
         "prompt_options #{inspect(field)} is not a relationship prompt field: name a " <>
           "belongs_to source_attribute or give its field entity a `relationship`"}
    end
  end

  defp scope_read_action(destination, name) do
    case Info.action(destination, name) do
      %{type: :read} = read ->
        {:ok, read}

      _missing_or_other_type ->
        {:error,
         "prompt_options read_action #{inspect(name)} is not a read action of " <>
           inspect(destination)}
    end
  end

  defp verify_row_action_only(setting, option, row_action_names, module) do
    if Map.fetch!(setting, option) in [nil, []] or MapSet.member?(row_action_names, setting.name) do
      :ok
    else
      {:error,
       DslError.exception(
         module: module,
         path: [:a2ui, :action, setting.name, option],
         message:
           "action #{inspect(setting.name)} declares #{option}, but it is not listed in " <>
             "any table's row_actions" <> only(option)
       )}
    end
  end

  defp only(:visible_when),
    do:
      " nor run by a button of the page header or of the pinned acts — visible_when only " <>
        "applies to those"

  defp only(option), do: " — #{option} only applies to row actions"

  # `via` reroutes the dispatch away from the direct Ash invocation;
  # prompt_fields configures exactly that invocation (its Modal values are
  # cast against the Ash action), so the two cannot coexist.
  defp verify_via_exclusivity(%{via: nil}, _module), do: :ok

  defp verify_via_exclusivity(%{prompt_fields: []}, _module), do: :ok

  defp verify_via_exclusivity(setting, module) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :action, setting.name, :via],
       message:
         "action #{inspect(setting.name)} declares both via and prompt_fields — they are " <>
           "mutually exclusive: prompt_fields collects values for the direct Ash action, " <>
           "which via bypasses"
     )}
  end

  # A prompt already stands between the click and the invocation, and its
  # confirm control is what invokes; a second dialog would ask twice.
  defp verify_confirm_exclusivity(%{confirm: nil}, _module), do: :ok

  defp verify_confirm_exclusivity(%{prompt_fields: []}, _module), do: :ok

  defp verify_confirm_exclusivity(setting, module) do
    {:error,
     DslError.exception(
       module: module,
       path: [:a2ui, :action, setting.name, :confirm],
       message:
         "action #{inspect(setting.name)} declares both confirm and prompt_fields — the " <>
           "prompt is the action's confirmation, so drop confirm"
     )}
  end

  # Prompt values are cast against the Ash action's arguments and accepted
  # attributes, so every prompt field must be one of them.
  defp verify_prompt_fields(%{prompt_fields: []}, _target, _module), do: :ok

  defp verify_prompt_fields(setting, target, module) do
    case Info.action(target, setting.name) do
      nil ->
        # Missing actions are reported by verify_row_actions.
        :ok

      action ->
        known =
          MapSet.new(Enum.map(action.arguments, & &1.name) ++ List.wrap(Map.get(action, :accept)))

        case Enum.find(setting.prompt_fields, &(not MapSet.member?(known, &1))) do
          nil ->
            :ok

          unknown ->
            {:error,
             DslError.exception(
               module: module,
               path: [:a2ui, :action, setting.name, :prompt_fields],
               message:
                 "prompt field #{inspect(unknown)} is neither an argument nor an accepted " <>
                   "attribute of action #{inspect(setting.name)} " <>
                   "(known: #{inspect(MapSet.to_list(known))})"
             )}
        end
    end
  end

  defp verify_visible_when(%{visible_when: []}, _target, _module), do: :ok

  defp verify_visible_when(setting, target, module) do
    Enum.reduce_while(setting.visible_when, :ok, fn {key, value}, :ok ->
      case verify_condition(setting, key, value, target, module) do
        :ok -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  # visible_when keys follow the same rules as query filters: public
  # attributes or expression-backed public calculations (the calc must be
  # loadable to evaluate the condition on fetched records).
  defp verify_condition(setting, key, value, target, module) do
    field =
      public_attribute(target, key) ||
        (expression_calculation?(target, key) && Info.public_calculation(target, key))

    cond do
      !field ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, setting.name, :visible_when],
           message:
             "visible_when key #{inspect(key)} on action #{inspect(setting.name)} must be " <>
               "a public attribute or an expression-backed public calculation of the resource"
         )}

      not castable_condition?(field, value) ->
        {:error,
         DslError.exception(
           module: module,
           path: [:a2ui, :action, setting.name, :visible_when],
           message:
             "visible_when value #{inspect(value)} for #{inspect(key)} on action " <>
               "#{inspect(setting.name)} does not cast to the field's type"
         )}

      true ->
        :ok
    end
  end

  defp public_attribute(target, key) do
    case Info.attribute(target, key) do
      %{public?: true} = attribute -> attribute
      _private_or_missing -> nil
    end
  end

  # The same expression-backed requirement generic sorting has, so
  # `sortable?/3` doubles as the check.
  defp expression_calculation?(target, key) do
    not is_nil(Info.public_calculation(target, key)) and
      Info.sortable?(target, key, include_private?: false)
  end

  defp castable_condition?(_field, nil), do: true

  defp castable_condition?(field, values) when is_list(values) do
    Enum.all?(values, &castable_condition?(field, &1))
  end

  defp castable_condition?(field, value) do
    with {:ok, cast} <- Ash.Type.cast_input(field.type, value, field.constraints),
         {:ok, _cast} <- Ash.Type.apply_constraints(field.type, cast, field.constraints) do
      true
    else
      _error -> false
    end
  end

  # For on-resource mode the target is the DSL state map; name the module
  # being compiled instead.
  defp resource_name(ctx) do
    case ctx[:target] do
      target when is_atom(target) -> target
      _dsl_state -> ctx[:module]
    end
  end

  defp components(dsl_state) do
    dsl_state
    |> Verifier.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Component))
  end

  defp target_resource(dsl_state) do
    case Verifier.get_option(dsl_state, [:a2ui], :for_resource) do
      nil ->
        if Ash.Resource.Dsl in Verifier.get_persisted(dsl_state, :extensions, []),
          do: dsl_state

      resource ->
        if Code.ensure_loaded?(resource) and Info.resource?(resource), do: resource
    end
  end
end
