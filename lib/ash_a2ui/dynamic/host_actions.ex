defmodule AshA2ui.Dynamic.HostActions do
  @moduledoc """
  The host's word on the actions of a composed surface: `actions_from:` of
  `AshA2ui.Dynamic.resolve/2`.

      AshA2ui.Dynamic.resolve(spec, allowlist: allowlist, actions_from: MyApp.CustomerUI)

  A spec may be written by a model, so it cannot say that an action asks first, is
  drawn in red, or runs something else. The host says so where it always does, in the
  `action` entities of a declared surface, and names that surface here.

  ## What a spec may then do

  A spec says *that* an action is offered and where. Everything the buttons say and do
  comes from the host's `action` entity: `label`, `icon`, `tone`, `confirm`, `effects`,
  `prompt_fields`, `prompt_title`, `prompt_options`, `visible_when` and `via`. An action
  that the host's surface offers without an entity is drawn as it is there: with its
  humanized name, and nothing else.

  Refused, each with its path:

    * an action that no named surface of its resource **offers**. The host has said
      nothing of it, and to draw a button that the host may well have wanted to ask
      first, as if it were harmless, would be a guess. So the named surfaces are also the
      list of the actions a spec may offer;
    * words of the spec's own for an action: a `label` that is not the host's, for
      example. It may repeat what the host says, as an imported spec does;
    * an action in a place that cannot carry what the host says of it: one with `confirm`
      as a button of the page header, which does not ask, or one with `prompt_fields` as a
      button of the page header on a context of another resource than the spec's, whose
      prompt could not be read there (`AshA2ui.PageHeader.prompt/3`). `row_actions`
      carries all of it;
    * two entries for one action, and one name for actions of two resources.

  The entry of an action may say `refreshes`, since that names the tables of the spec.
  The host's own `refreshes` and `key` are of its own page and are not taken over.

  ## Several surfaces

  A list is asked in order: the first surface of the action's resource that has an `action`
  entity for it has the word. The inputs of its prompt are the same surface's as well (its
  `argument`, or what its `field` says of the label, the widget and the options), and the
  spec cannot give them other words.

  ## What it does not cover

  A spec still writes the titles and the headings around a button, and chooses which of the
  offered actions are there. What may not happen at all belongs in the policies and the
  validations of the action, which hold whatever a page says.
  """

  alias AshA2ui.{Action, Argument, Component, Context, Field, Info, PageHeader}
  alias AshA2ui.Dynamic.Error
  alias AshA2ui.Verifiers.VerifyComponents
  alias Spark.Dsl.Extension

  @typedoc "A module with an `a2ui` section, or several in the order they are asked."
  @type t :: module | [module]

  # What the host can say of an action that its buttons in a place do not carry. A button of
  # a page header is shown by its own `visible` and by the action's `visible_when`, as in the
  # DSL, and asks for the `prompt_fields` of its action only on a context of the spec's own
  # resource.
  @not_carried %{
    row: [],
    header: [:confirm, :via],
    header_elsewhere: [:confirm, :prompt_fields, :via],
    field: [:confirm, :effects, :prompt_fields, :visible_when, :via],
    form: [:confirm, :effects, :prompt_fields, :visible_when, :via]
  }

  @places %{
    header: "a button of the page header",
    header_elsewhere: "a button of the page header on a context of another resource",
    field: "the button beside a field",
    form: "the submit of a form"
  }

  # What a spec's entry for an action could say, and the host does.
  @said [
    :label,
    :icon,
    :prompt_fields,
    :prompt_title,
    :visible_when,
    :via,
    :optimistic,
    :on_failure
  ]

  # What a prompt reads of the `field` of an input.
  @input_options [:label, :widget, :format, :relationship, :option_label, :option_value] ++
                   [:option_sort, :option_limit, :option_search]

  defguardp is_input(entity) when is_struct(entity, Field) or is_struct(entity, Argument)

  @doc """
  The `entities` of a spec over `resource` with the host's word on every action they
  offer. Raises when a named module has no surface, which is the host's mistake.
  """
  @spec apply([struct], module, t | nil) :: {:ok, [struct]} | {:error, [Error.t()]}
  def apply(entities, _resource, nil), do: {:ok, entities}

  def apply(entities, resource, from) do
    surfaces = from |> List.wrap() |> Enum.map(&surface!/1)
    buttons = buttons(entities, resource)

    words =
      for {_path, _place, resource, name} <- buttons,
          into: %{},
          do: {{resource, name}, word(surfaces, resource, name)}

    case Enum.uniq(button_errors(buttons, words, surfaces) ++ entry_errors(entities, words)) do
      [] -> {:ok, with_words(entities, words)}
      errors -> {:error, errors}
    end
  end

  @doc false
  # What the host says on a resolved `surface`, for its source: the `action` entities and
  # the inputs of their prompts, with what the spec says beside it. `nil` when the spec says it.
  def said(%{actions_from: nil}), do: nil

  def said(%{dsl_state: dsl_state}) do
    entities = Extension.get_entities(dsl_state, [:a2ui])
    actions = for %Action{} = each <- entities, do: each
    prompted = Enum.flat_map(actions, & &1.prompt_fields)

    inputs =
      Enum.filter(entities, fn
        %Argument{} -> true
        %Field{name: name} -> name in prompted
        _other -> false
      end)

    inputs ++ Enum.reject(actions, &(&1 == %Action{name: &1.name}))
  end

  # --- what the host says ---------------------------------------------------------

  defp surface!(module) do
    if not (Code.ensure_loaded?(module) and function_exported?(module, :spark_dsl_config, 0) and
              AshA2ui in Spark.extensions(module)),
       do: raise(ArgumentError, "actions_from: #{inspect(module)} declares no AshA2ui surface")

    resource = Info.resource!(module)
    entities = Extension.get_entities(module, [:a2ui])
    run = for {_path, _place, resource, name} <- buttons(entities, resource), do: {resource, name}
    names = Enum.map(run, &elem(&1, 1))

    # One that no button runs, as the update an editable table commits through.
    said = for %Action{name: name} <- entities, name not in names, do: {resource, name}

    %{entities: entities, offered: MapSet.new(run ++ said)}
  end

  # The host's `action` entity and the entities beside it; an action without one is as an
  # empty one. `nil` when no surface offers it.
  defp word(surfaces, resource, name) do
    offering = Enum.filter(surfaces, &MapSet.member?(&1.offered, {resource, name}))

    Enum.find_value(offering, fn %{entities: entities} ->
      action = Enum.find(entities, &match?(%Action{name: ^name}, &1))
      action && {action, entities}
    end) ||
      case offering do
        [%{entities: entities} | _rest] -> {%Action{name: name}, entities}
        [] -> nil
      end
  end

  # `{path, place, resource, name}` of each button that runs an action.
  defp buttons(entities, target) do
    contexts = for %Context{} = each <- entities, into: %{}, do: {each.name, each.resource}
    components = for %Component{} = each <- entities, do: each

    rows =
      for {%{name: :table} = table, index} <- Enum.with_index(components),
          name <- table.row_actions ++ table.bulk_actions,
          do: {"components[#{index}].row_actions", :row, Component.resource(table, target), name}

    form = Enum.find_index(components, &(&1.name == :form))

    submits =
      for name <- VerifyComponents.form_actions(components, target),
          do: {"components[#{form}]", :form, target, name}

    rows ++
      submits ++
      field_buttons(entities, components, contexts, target) ++
      header_buttons(entities, contexts, target)
  end

  defp field_buttons(entities, components, contexts, target) do
    fields = for %Field{} = each <- entities, do: each

    for {%{field_action: name, name: field}, index} when not is_nil(name) <-
          Enum.with_index(fields),
        component <- components,
        component.name in [:table, :detail],
        # Without a list of them, a spec's component shows the fields of its resource.
        is_nil(component.fields) or field in component.fields do
      resource =
        if component.name == :detail,
          do: contexts[component.context],
          else: Component.resource(component, target)

      {"fields[#{index}].field_action", :field, resource, name}
    end
  end

  defp header_buttons(entities, contexts, target) do
    for %kind{actions: acts, context: context}
        when kind in [PageHeader, AshA2ui.PinnedActs] <- entities,
        {%{run: name}, index} when not is_nil(name) <- Enum.with_index(acts),
        do:
          {"page_header.actions[#{index}].run", header_place(contexts[context], target),
           contexts[context], name}
  end

  defp header_place(target, target), do: :header
  defp header_place(_resource, _target), do: :header_elsewhere

  # --- what is refused ------------------------------------------------------------

  defp button_errors(buttons, words, surfaces) do
    for {path, _place, _resource, _name} = button <- buttons,
        message = wrong(button, words, surfaces),
        do: Error.new(path, message)
  end

  defp wrong({_path, place, resource, name}, words, surfaces) do
    case words[{resource, name}] do
      nil -> not_offered(name, resource, surfaces)
      {action, _beside} -> not_carried(action, place) || of_two(name, resource, words)
    end
  end

  defp not_offered(name, resource, surfaces) do
    offered = for %{offered: pairs} <- surfaces, {^resource, offered} <- pairs, do: offered

    "the host's surfaces do not offer #{inspect(name)} of #{inspect(resource)}, so nothing " <>
      "says how it may be drawn. " <>
      case offered |> Enum.uniq() |> Enum.sort() do
        [] -> "They offer no action of that resource"
        names -> "They offer: #{Enum.map_join(names, ", ", &inspect/1)}"
      end
  end

  defp not_carried(action, place) do
    case Enum.filter(@not_carried[place], &(Map.fetch!(action, &1) not in [nil, []])) do
      [] ->
        nil

      options ->
        "the host's surface declares #{Enum.map_join(options, ", ", &"`#{&1}`")} for " <>
          "#{inspect(action.name)}, which #{@places[place]} does not carry: offer it in the " <>
          "`row_actions` of a table"
    end
  end

  # A surface has one word per name of an action, whatever it runs on.
  defp of_two(name, resource, words) do
    other = for {{other, ^name}, _word} <- words, other != resource, do: other

    if other != [] do
      "#{inspect(name)} is an action of #{inspect(resource)} and of #{inspect(hd(other))} on " <>
        "this surface, which can say only one thing of it: offer one of them"
    end
  end

  # Errors of what the spec itself says of an action that it offers.
  defp entry_errors(entities, words) do
    said = for {{_resource, name}, {action, _beside}} <- words, into: %{}, do: {name, action}
    entries = for %Action{} = each <- entities, do: each

    of_entries =
      for {entry, index} <- Enum.with_index(entries),
          action = said[entry.name],
          error <- [second(entry, index, entries) | own_words(entry, action, index)],
          error,
          do: error

    of_entries ++
      header_words(entities, said, header_said(words)) ++ input_words(entities, inputs(words))
  end

  # A prompt asks in the host's words: one for a reason is not one for a nickname.
  defp input_words(entities, inputs) do
    fields = for %Field{} = each <- entities, do: each

    for {%{name: name} = field, index} when is_map_key(inputs, name) <- Enum.with_index(fields),
        error <- input_errors(field, inputs[name], "fields[#{index}]"),
        do: error
  end

  defp input_errors(field, %Argument{}, path) do
    [
      Error.new(
        path,
        "#{inspect(field.name)} is an input that the host's surface declares: leave it out"
      )
    ]
  end

  defp input_errors(field, declared, path) do
    declared = declared || %Field{name: field.name}

    for option <- @input_options,
        value = said_of(field, option),
        not same?(value, Map.fetch!(declared, option)),
        do: Error.new("#{path}.#{option}", hosts(option, declared))
  end

  defp second(entry, index, entries) do
    if entries |> Enum.take(index) |> Enum.any?(&(&1.name == entry.name)),
      do: Error.new("actions[#{index}]", "#{inspect(entry.name)} has an entry already")
  end

  defp own_words(entry, action, index) do
    for option <- @said,
        value = Map.fetch!(entry, option),
        value not in [nil, []] and not same?(value, Map.fetch!(action, option)),
        do: Error.new("actions[#{index}].#{option}", hosts(option, action))
  end

  # What the host's own page headers say on the buttons of an action: `{name, option} => [value]`.
  defp header_said(words) do
    for {{_resource, name}, {_action, beside}} <- words,
        %PageHeader{actions: acts} <- beside,
        %{run: ^name} = act <- acts,
        option <- [:label, :title],
        value = Map.fetch!(act, option),
        is_binary(value),
        reduce: %{},
        do: (said -> Map.update(said, {name, option}, [value], &[value | &1]))
  end

  defp header_words(entities, said, headers) do
    for %PageHeader{actions: acts} <- entities,
        {%{run: run} = act, index} when not is_nil(run) <- Enum.with_index(acts),
        action = said[run],
        option <- [:label, :title],
        value = Map.fetch!(act, option),
        value not in Map.get(headers, {run, option}, []),
        option == :title or value != action.label,
        do: Error.new("page_header.actions[#{index}].#{option}", hosts(option, action))
  end

  # A spec has text where a declaration has atoms, and its objects in order of their keys.
  defp same?(spec, declared), do: plain(spec) == plain(declared)

  defp plain(value) when is_boolean(value) or is_nil(value), do: value
  defp plain(value) when is_atom(value), do: Atom.to_string(value)
  defp plain(value) when is_tuple(value), do: value |> Tuple.to_list() |> plain()

  defp plain(value) when is_list(value) do
    plain = Enum.map(value, &plain/1)
    if value != [] and Keyword.keyword?(value), do: Enum.sort(plain), else: plain
  end

  defp plain(value), do: value

  defp hosts(option, action) do
    declared = Map.get(action, option)

    "the host's surface has the word on #{inspect(action.name)}: leave `#{option}` out" <>
      if declared in [nil, []], do: "", else: ", or give it as #{inspect(declared)}"
  end

  # --- the words, in place of the spec's ------------------------------------------

  defp with_words(entities, words) do
    own = for %Action{} = each <- entities, into: %{}, do: {each.name, each.refreshes}
    names = Map.new(words, fn {{_resource, name}, _word} -> {name, true} end)
    inputs = inputs(words)

    actions =
      for {{_resource, name}, {action, _beside}} <- Enum.sort(words),
          said?(action, own),
          do: %{action | refreshes: own[name], key: nil}

    rest =
      for entity <- entities,
          not (is_struct(entity, Action) and is_map_key(names, entity.name)) do
        case entity do
          %Field{name: name} when is_map_key(inputs, name) -> struct(entity, input(inputs[name]))
          _other -> entity
        end
      end

    there = for %Field{name: name} <- rest, do: name
    added = for {name, input} <- Enum.sort(inputs), input, name not in there, do: drawn(input)
    rest ++ added ++ actions
  end

  # An action that has no entity here or there has nothing to be said of it.
  defp said?(%Action{name: name} = action, own),
    do: action != %Action{name: name} or is_map_key(own, name)

  # What the host says of each input of a prompt: its `argument`, its `field`, or `nil`.
  defp inputs(words) do
    for {_key, {%{prompt_fields: names}, beside}} <- Enum.sort(words, :desc),
        name <- names,
        into: %{} do
      {name, Enum.find(beside, &(is_input(&1) and &1.name == name))}
    end
  end

  defp drawn(%Argument{} = argument), do: argument
  defp drawn(%Field{name: name} = field), do: struct(%Field{name: name}, input(field))

  # What the host's field says of an input.
  defp input(%Field{} = field),
    do: for(option <- @input_options, value = said_of(field, option), do: {option, value})

  defp input(nil), do: []

  defp said_of(field, option) do
    value = Map.fetch!(field, option)
    if value != Map.fetch!(%Field{}, option), do: value
  end
end
