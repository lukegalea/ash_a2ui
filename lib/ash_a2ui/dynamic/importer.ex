defmodule AshA2ui.Dynamic.Importer do
  @moduledoc """
  Declared surface → dynamic surface spec: the composer's **Import**.

  Reads the `a2ui` section of a resource or `AshA2ui.Standalone` UI module
  through `AshA2ui.Info` and emits the equivalent `AshA2ui.Dynamic` spec
  map — the same vocabulary `AshA2ui.Dynamic.resolve/2` parses, so an
  imported spec resolves to a surface that renders like the declared one.

  Contexts (pickers, `select_context`, `context_filter`, `require_context`,
  details), related tables (`resource` on a `:table`) and reference links
  (`link` / `links` / `link_label`) are spec vocabulary and import as such.

  A chart, a report or a component with a `source` is carried by the name the
  host gives what it reads (`sources:`), since a spec names no module and no
  action of its own.

  Import is honest about the spec's boundaries: whatever is declared and has no
  spec vocabulary (inline editing, file export, bulk actions, the options that
  live outside the spec such as `surface_id`) becomes a **visible rejection**
  carrying the reason, never a silent drop. Every entity and every option of the
  DSL is either carried or reported. The composer shows rejections in the
  inspector; the spec itself contains exactly what the dynamic stack can honor.

  The inverse direction (spec → DSL source) is
  `AshA2ui.Dynamic.to_dsl_source/2`.
  """

  defmodule Rejection do
    @moduledoc """
    One declared feature the spec vocabulary cannot represent.

    * `path` — where the feature was declared (e.g. `"components[0].sections"`).
    * `feature` — the DSL option or entity that was dropped.
    * `reason` — why the spec vocabulary cannot carry it (and, where one
      exists, what to use instead).
    """

    @derive {Jason.Encoder, only: [:path, :feature, :reason]}
    defstruct [:path, :feature, :reason]

    @type t :: %__MODULE__{path: String.t(), feature: String.t(), reason: String.t()}

    @doc false
    def new(path, feature, reason), do: %__MODULE__{path: path, feature: feature, reason: reason}

    @doc """
    One `"path (feature): reason"` line per rejection — the plain-text
    rendering the inspector shows.
    """
    @spec messages([t()]) :: [String.t()]
    def messages(rejections) do
      Enum.map(rejections, fn %__MODULE__{path: path, feature: feature, reason: reason} ->
        "#{path} (#{feature}): #{reason}"
      end)
    end
  end

  alias AshA2ui.Component
  alias AshA2ui.Dynamic.Parser
  alias AshA2ui.Dynamic.Sources
  alias AshA2ui.Verifiers.VerifyComponents
  alias Spark.Dsl.Extension

  @doc """
  Imports `resource_or_ui_module`'s declared `a2ui` section into a spec.

  Returns `{:ok, spec, rejections}` — the spec plus every feature that could
  not be represented — or `{:error, rejection}` when the module has no `a2ui`
  section at all (there is nothing to import, not merely something to drop).

  `sources:` is what `AshA2ui.Dynamic.resolve/2` will be given: a component that
  reads something else is rejected.
  """
  @spec import(module, keyword) :: {:ok, map, [Rejection.t()]} | {:error, Rejection.t()}
  def import(resource_or_ui_module, opts \\ []) do
    sources = Sources.new!(Keyword.validate!(opts, sources: %{})[:sources])
    loaded? = Code.ensure_loaded?(resource_or_ui_module)

    # `spark_dsl_config/0` is the callback every Spark DSL module carries;
    # guarding on it keeps `Spark.extensions/1` off plain modules.
    surface? =
      loaded? and function_exported?(resource_or_ui_module, :spark_dsl_config, 0) and
        AshA2ui in Spark.extensions(resource_or_ui_module)

    if surface? do
      {spec, rejections} = build_spec(resource_or_ui_module, sources)
      {:ok, spec, rejections}
    else
      {:error,
       Rejection.new(
         "",
         "a2ui",
         "#{inspect(resource_or_ui_module)} declares no AshA2ui surface — nothing to import"
       )}
    end
  end

  # --- spec assembly -----------------------------------------------------------------

  defp build_spec(module, sources) do
    resource = AshA2ui.Info.resource!(module)

    {components, carried, component_rejections} = component_specs(module, resource, sources)
    receipts? = Enum.any?(carried, &(&1.name == :receipt))
    {components, layout_receipts} = without_receipts(components, "components", receipts?)
    {fields, field_receipts} = without_receipts(field_specs(module), "fields", receipts?)
    {components, layout_marks} = without_foreign_marks(components, "components")
    {fields, field_marks} = without_foreign_marks(fields, "fields")
    {actions, action_rejections} = action_specs(module, resource, carried)
    {layout, layout_rejections} = layout_spec(module, carried)
    {pane, pane_rejections} = document_pane_spec(module, carried)
    {header, header_rejections} = page_header_spec(module)

    spec =
      %{"resource" => short_name(resource)}
      |> put_title(module)
      |> put_entities("components", components)
      |> put_entities("queries", query_specs(module))
      |> put_entities("fields", fields)
      |> put_entities("actions", actions)
      |> put_entities("contexts", context_specs(module))
      |> put_value("layout", layout)
      |> put_value("document_pane", pane)
      |> put_value("page_header", header)

    rejections =
      section_rejections(module) ++
        entity_rejections(module) ++
        layout_rejections ++
        pane_rejections ++
        header_rejections ++
        component_rejections ++
        layout_receipts ++
        layout_marks ++
        leftovers(AshA2ui.Info.queries(module), :query, "queries") ++
        leftovers(AshA2ui.Info.fields(module), :field, "fields") ++
        read_empty_texts(module) ++
        field_receipts ++
        field_marks ++
        action_rejections ++ leftovers(AshA2ui.Info.contexts(module), :context, "contexts")

    {spec, beyond} = within_bounds(spec, nil, "")
    {spec, rejections ++ beyond}
  end

  # The lists and objects of a spec that hold entities, and of which kind.
  @held %{
    {nil, "components"} => :component,
    {nil, "queries"} => :query,
    {nil, "fields"} => :field,
    {nil, "contexts"} => :context,
    {nil, "layout"} => :layout,
    {:layout, "columns"} => :layout_column,
    {:component, "row_layout"} => :row_layout,
    {:component, "groups"} => :group,
    {:component, "nested_forms"} => :nested_form,
    {:component, "sections"} => :sections,
    {:query, "presets"} => :preset
  }

  # A declared surface may ask for more than a spec may (a page of 250 rows): the number is
  # left out, so that the default applies, and reported.
  defp within_bounds(entry, kind, path) do
    ranges = Map.get(Parser.bounds(), kind, %{})

    Enum.reduce(Enum.sort(entry), {entry, []}, fn {key, value}, {entry, rejections} ->
      at = if path == "", do: key, else: "#{path}.#{key}"
      range = ranges[key]
      held = @held[{kind, key}]

      cond do
        range && is_integer(value) && value not in range ->
          note =
            "declared as #{value}, and a spec may ask for #{range.first} to #{range.last} — " <>
              "the default applies"

          {Map.delete(entry, key), rejections ++ [Rejection.new(at, key, note)]}

        held ->
          {value, beyond} = held_within_bounds(value, held, at)
          {Map.put(entry, key, value), rejections ++ beyond}

        true ->
          {entry, rejections}
      end
    end)
  end

  defp held_within_bounds(entry, kind, path) when is_map(entry),
    do: within_bounds(entry, kind, path)

  defp held_within_bounds(entries, kind, path) do
    entries
    |> Enum.with_index()
    |> Enum.map_reduce([], fn {entry, index}, rejections ->
      {entry, beyond} = within_bounds(entry, kind, "#{path}[#{index}]")
      {entry, rejections ++ beyond}
    end)
  end

  # --- what a spec has no word for ---------------------------------------------------

  @elsewhere "has no spec vocabulary — keep it in the declared surface"

  @host_word "keep it in the declared surface, and name that one in `actions_from:`"

  # Why, for what a person is likely to look for. Everything else says `@elsewhere`.
  @reasons %{
    {:component, :editable} => "inline cell editing has no spec vocabulary",
    {:component, :export} =>
      "file export has no spec vocabulary — keep it in the declared surface",
    {:component, :action} => "generic-action tables have no spec vocabulary",
    {:component, :params} => "generic-action tables have no spec vocabulary",
    {:component, :bulk_actions} =>
      "bulk actions have no spec vocabulary — keep them in the declared surface",
    {:component, :steps} =>
      "wizard steps have no spec vocabulary — keep them in the declared surface",
    {:sections, :from_rows?} =>
      "grouping a table by its own rows has no spec vocabulary — keep it in the declared surface",
    {:sections, :counts_source} =>
      "a spec cannot name a module of the host; without it each cell is counted on its own " <>
        "— keep it in the declared surface",
    {:action, :confirm} => "the host says which actions ask first — " <> @host_word,
    {:action, :tone} => "the host says which actions refuse, remove or stop — " <> @host_word,
    {:action, :effects} => "the host says what an action will do — " <> @host_word,
    {:action, :prompt_options} =>
      "the host says which options a prompt has for a record — " <> @host_word,
    {:header_action, :tone} =>
      "the host says which actions refuse, remove or stop — " <> @host_word,
    {:header_action, :href} =>
      "a button that is a link has no spec vocabulary — keep it in the declared surface",
    {:header_action, :leads_to} =>
      "a button that is a link has no spec vocabulary — keep it in the declared surface",
    {:document_pane, :url_param} =>
      "the address of a page is the host's, so a spec's pane uses its own name"
  }

  # What a spec says under another key than the DSL.
  @same_by_another_name %{component: ["as", "live_end?"]}

  # The entities a spec has, by their name in the DSL.
  @carried_entities [
    AshA2ui.Component,
    AshA2ui.Query,
    AshA2ui.Field,
    AshA2ui.Action,
    AshA2ui.Context,
    AshA2ui.Layout,
    AshA2ui.DocumentPane,
    AshA2ui.PageHeader
  ]

  # A step bar, a diagram, a save bar: what stands on a declared surface and in no spec.
  defp entity_rejections(module) do
    [section] = AshA2ui.sections()
    names = Map.new(section.entities, &{&1.target, Atom.to_string(&1.name)})

    for %target{} = entity <- Extension.get_entities(module, [:a2ui]),
        target not in @carried_entities do
      name = Map.get(names, target, inspect(target))

      path =
        case Map.get(entity, :name) do
          nil -> name
          own -> "#{name}.#{own}"
        end

      Rejection.new(path, name, "declared on this surface — #{@elsewhere}")
    end
  end

  # A spec has an `empty_text`, and only as words.
  defp read_empty_texts(module) do
    for {%{empty_text: {:calc, _name}}, index} <- Enum.with_index(AshA2ui.Info.fields(module)),
        do:
          Rejection.new(
            "fields[#{index}].empty_text",
            "empty_text",
            "words that each record has of its own have no spec vocabulary — keep them in the " <>
              "declared surface"
          )
  end

  defp leftovers(entities, name, path) do
    [section] = AshA2ui.sections()
    definition = Enum.find(section.entities, &(&1.name == name))

    entities
    |> Enum.with_index()
    |> Enum.flat_map(fn {entity, index} -> left_out(entity, definition, "#{path}[#{index}]") end)
  end

  # Every option and nested entity of `definition` that is declared on `entity` and that the
  # spec's vocabulary has no key for, at any depth.
  defp left_out(entity, definition, path, kind \\ nil) do
    kind = kind || definition.name
    carried = Map.get(Parser.vocabulary(), kind, []) ++ Map.get(@same_by_another_name, kind, [])

    options =
      for {option, schema} <- definition.schema,
          to_string(option) not in carried,
          Map.get(entity, option) not in [nil, [], Keyword.get(schema, :default, false)],
          do: left_out_option(kind, option, path)

    nested =
      for {option, definitions} <- definition.entities,
          value = List.wrap(Map.get(entity, option)),
          value != [] do
        if to_string(option) in carried,
          do: nested_left_out(value, hd(List.wrap(definitions)), option, path),
          else: [left_out_option(kind, option, path)]
      end

    options ++ List.flatten(nested)
  end

  # `row_layout` and the other single ones are addressed without a number, as in a spec.
  defp nested_left_out([entity], definition, option, path)
       when option in [:row_layout, :sections, :primary_action],
       do: left_out(entity, definition, "#{path}.#{option}")

  defp nested_left_out(entities, definition, option, path) do
    entities
    |> Enum.with_index()
    |> Enum.flat_map(fn {entity, index} ->
      left_out(entity, definition, "#{path}.#{option}[#{index}]")
    end)
  end

  defp left_out_option(kind, option, path) do
    reason = Map.get(@reasons, {kind, option}, @elsewhere)
    Rejection.new("#{path}.#{option}", to_string(option), "declared here — #{reason}")
  end

  # Section options: the spec carries only the title. Everything else that
  # shapes a declared surface lives outside the spec vocabulary — named
  # visibly, with where it belongs instead.
  defp put_title(spec, module) do
    case Extension.get_opt(module, [:a2ui], :title, nil) do
      title when is_binary(title) -> Map.put(spec, "title", title)
      _ -> spec
    end
  end

  defp section_rejections(module) do
    # Section options live outside the spec vocabulary.
    notes = [
      {:surface_id, Extension.get_opt(module, [:a2ui], :surface_id, nil),
       "surface ids are resolve/deploy metadata — pass it as the resolve :surface_id option"},
      {:record_label, Extension.get_opt(module, [:a2ui], :record_label, nil),
       "record labels drive the task-panel labels and have no spec key — keep them in the promoted module"},
      {:component_order, Extension.get_opt(module, [:a2ui], :component_order, :kind),
       "the admin catalog's section order has no spec key — keep it in the promoted module"}
    ]

    other =
      for {option, schema} <- hd(AshA2ui.sections()).schema,
          option not in [:title, :for_resource | Enum.map(notes, &elem(&1, 0))],
          value = Extension.get_opt(module, [:a2ui], option, nil),
          value not in [nil, [], Keyword.get(schema, :default, false)],
          do: {option, value, @elsewhere}

    for {option, value, note} <- notes ++ other,
        not is_nil(value),
        {option, value} != {:component_order, :kind} do
      Rejection.new(
        "a2ui.#{option}",
        to_string(option),
        "declared #{inspect(value)} — #{note}"
      )
    end
  end

  defp put_entities(spec, _key, []), do: spec
  defp put_entities(spec, key, entities), do: Map.put(spec, key, entities)

  # --- components --------------------------------------------------------------------

  # `{specs, the components they carry, rejections}`
  defp component_specs(module, surface_resource, sources) do
    [section] = AshA2ui.sections()
    definition = Enum.find(section.entities, &(&1.name == :component))
    components = AshA2ui.Info.components(module)
    live = live_keys(module, components)

    results =
      for {component, index} <- Enum.with_index(components) do
        path = "components[#{index}]"

        case component_source(component, surface_resource, sources, live) do
          {:ok, source} ->
            {spec, undrawn} =
              component |> component_entry(surface_resource, source) |> drawn(component, path)

            rejections =
              undrawn ++
                (component |> beside_source(source) |> left_out(definition, path)) ++
                undeclared_params(component, source, path)

            {[spec], [component], rejections}

          {:rejected, reason} ->
            {[], [], [Rejection.new(path, to_string(component.name), reason)]}
        end
      end

    {Enum.flat_map(results, &elem(&1, 0)), Enum.flat_map(results, &elem(&1, 1)),
     Enum.flat_map(results, &elem(&1, 2))}
  end

  # The components that read the live records beside another world, by their own word or
  # their layout column's.
  defp live_keys(module, components) do
    for component <- AshA2ui.Layout.put_worlds(components, AshA2ui.Layout.layout(module)),
        component.world == :live,
        do: Component.key(component)
  end

  defp component_source(component, surface_resource, sources, live) do
    cond do
      Component.key(component) in live ->
        {:rejected,
         "reads the live records beside another world, and the host chooses the world a spec " <>
           "is shown in — keep it in the declared surface"}

      component.fields == [] ->
        {:rejected,
         "shows no field, only what has no spec vocabulary — keep it in the declared surface"}

      component.name not in Sources.kinds() ->
        {:ok, nil}

      name = Sources.name_of(sources, component, surface_resource) ->
        {:ok, {name, sources[name]}}

      true ->
        {:rejected,
         "what it reads is not one of the sources the host offers to specs — offer it " <>
           "under a name, or keep this one in the declared surface"}
    end
  end

  # The name of a source says which action it is, and what its rows are.
  defp beside_source(component, {_name, %{action: _action}}),
    do: %{component | action: nil, simulated: false, synthetic: nil}

  defp beside_source(component, _source), do: component

  # A key that this kind of component does not draw is refused in a spec, where the DSL
  # takes it and draws nothing.
  defp drawn(spec, component, path) do
    {drawn, undrawn} = Map.split(spec, Parser.kind_keys(component.name))

    {drawn,
     for(
       {key, _value} <- Enum.sort(undrawn),
       do:
         Rejection.new(
           "#{path}.#{key}",
           key,
           "declared here, and a #{component.name} does not draw it"
         )
     )}
  end

  # An argument that is not public is the host's own, which a spec's reader is not asked for.
  defp undeclared_params(component, {_name, %{action: action} = grant}, path) do
    declared = component.params || Enum.map(action.arguments, & &1.name)

    for name <- declared -- Sources.params(grant) do
      Rejection.new(
        "#{path}.params",
        to_string(name),
        "this argument is not public, so a spec does not ask for it"
      )
    end
  end

  defp undeclared_params(_component, _source, _path), do: []

  defp component_entry(%Component{} = component, surface_resource, source) do
    %{"kind" => to_string(component.name)}
    |> put_component_name(component)
    |> put_opt("label", component.label)
    |> put_opt("section", component.section)
    |> put_opt("section_note", component.section_note)
    |> put_opt("heading", component.heading)
    |> put_opt("description", component.description)
    |> put_opt("footer_note", component.footer_note)
    |> put_keyword("footer_link", component.footer_link, :raw)
    |> put_list("hide_empty", component.hide_empty)
    |> put_related_resource(component.resource, surface_resource)
    |> put_list("fields", component.fields)
    |> put_opt("read_action", component.read_action)
    |> put_opt("create_action", component.create_action)
    |> put_opt("update_action", component.update_action)
    |> put_list("row_actions", component.row_actions)
    |> put_opt("query", component.query)
    |> put_keyword("context_filter", component.context_filter, :name)
    |> put_list("require_context", component.require_context)
    |> put_opt("select_context", component.select_context)
    |> put_opt("context", component.context)
    |> put_display(component)
    |> put_row_layout(component.row_layout)
    |> put_columns(component.columns)
    |> put_groups(component.groups)
    |> put_nested_forms(component.nested_forms)
    |> put_sections(component.sections)
    |> put_primary_action(component.primary_action)
    |> put_source(source, component)
  end

  defp put_source(spec, nil, _component), do: spec

  defp put_source(spec, {name, %{module: _module}}, component) do
    window =
      case component.window do
        {unit, count} -> %{"unit" => to_string(unit), "count" => count}
        nil -> nil
      end

    spec
    |> Map.put("source", name)
    |> put_value("limit", component.limit)
    |> put_value("follow", component.follow)
    |> put_value("window", window)
    |> put_value("live_end", if(component.live_end?, do: true))
  end

  defp put_source(spec, {name, grant}, component) do
    params = component.params && Enum.filter(component.params, &(&1 in Sources.params(grant)))

    spec
    |> Map.put("source", name)
    |> put_opt("type", component.type)
    |> put_opt("x", component.x)
    |> put_list("y", component.y)
    |> put_value("band", band(component.band))
    |> put_list("rules", component.rules)
    |> put_opt("events", component.events)
    |> put_value("params", params && Enum.map(params, &to_string/1))
    |> put_keyword("param_placeholders", component.param_placeholders, :raw)
  end

  defp band([low, _high] = band) when is_atom(low), do: Enum.map(band, &to_string/1)
  defp band(band), do: band

  # A board, calendar, timeline or matrix carries its display (`:list` is
  # the default and is left out), and the options that go with it.
  defp put_display(spec, %{display: :calendar} = component) do
    spec
    |> Map.put("display", "calendar")
    |> put_opt("date_field", component.date_field)
    |> put_opt("end_date_field", component.end_date_field)
    |> put_opt("granularity", component.granularity)
    |> put_values("granularities", component.granularities)
  end

  defp put_display(spec, %{display: :board}), do: Map.put(spec, "display", "board")
  defp put_display(spec, %{display: :rows}), do: Map.put(spec, "display", "rows")
  defp put_display(spec, %{display: :cards}), do: Map.put(spec, "display", "cards")
  defp put_display(spec, %{display: :compact}), do: Map.put(spec, "display", "compact")

  defp put_display(spec, %{display: :timeline} = component) do
    spec
    |> Map.put("display", "timeline")
    |> put_opt("date_field", component.date_field)
  end

  defp put_display(spec, %{display: :matrix} = component) do
    spec
    |> Map.put("display", "matrix")
    |> put_opt("row_field", component.row_field)
    |> put_opt("column_field", component.column_field)
    |> put_opt("cell_field", component.cell_field)
    |> put_calc("cell_mark", component.cell_mark)
    |> put_calc("cell_evidence", component.cell_evidence)
    |> put_calc("cell_assurance", component.cell_assurance)
    |> put_calc("cell_disagreement", component.cell_disagreement)
    |> put_calc("cell_receipt", component.cell_receipt)
    |> put_opt("cell_sign", component.cell_sign)
  end

  defp put_display(spec, _component), do: spec

  # A form is unique by its kind, and the resolver rejects a named one. `as:` is the DSL's
  # distinguishing name; the kind stands in when it is absent.
  defp put_component_name(spec, %Component{name: :form}), do: spec

  defp put_component_name(spec, component),
    do: Map.put(spec, "name", to_string(Component.key(component)))

  # A related table names its resource by allowlist name; the surface's own
  # resource is the default and stays unspoken.
  defp put_related_resource(spec, nil, _surface_resource), do: spec
  defp put_related_resource(spec, resource, resource), do: spec

  defp put_related_resource(spec, resource, _surface_resource),
    do: Map.put(spec, "resource", short_name(resource))

  defp put_row_layout(spec, nil), do: spec

  defp put_row_layout(spec, layout) do
    row_layout =
      %{}
      |> put_opt("title", layout.title)
      |> put_opt("badge", layout.badge)
      |> put_keyword("badge_text", layout.badge_text, :raw)
      |> put_keyword("badge_tones", layout.badge_tones, :name)
      |> put_keyword("badge_help", Map.get(layout, :badge_help, []), :raw)
      |> put_list("meta", layout.meta)
      |> put_list("trailing", layout.trailing)
      |> put_list("expand", layout.expand)
      |> put_opt("leading", layout.leading)
      |> put_opt("expand_label", layout.expand_label)
      |> put_opt("group_by", layout.group_by)
      |> put_opt("group_subtitle", layout.group_subtitle)
      |> put_opt("group_icon", layout.group_icon)
      |> put_value("columns", layout.columns)
      |> put_calc("receipt", layout.receipt)
      |> put_calc("mark", layout.mark)
      |> put_calc("evidence", layout.evidence)
      |> put_calc("assurance", layout.assurance)
      |> put_calc("disagreement", layout.disagreement)

    Map.put(spec, "row_layout", row_layout)
  end

  # An option that may read another field of the record: its name, `true`, or a mark.
  defp put_calc(spec, key, {:calc, name}), do: Map.put(spec, key, %{"calc" => to_string(name)})
  defp put_calc(spec, key, true), do: Map.put(spec, key, true)
  defp put_calc(spec, key, value), do: put_opt(spec, key, value)

  # A receipt opens the surface's `:receipt` component, so it goes where that one goes.
  defp without_receipts(entries, _path, true), do: {entries, []}

  defp without_receipts(entries, path, false) do
    without_options(entries, path, ~w(receipt cell_receipt), fn _entry, _option ->
      "the :receipt component it opens is not carried to the spec"
    end)
  end

  # A spec shows a value under the mark or the evidence that the record gives that
  # value, from `<field>_mark`, and under no other (`AshA2ui.Dynamic.Parser`).
  defp without_foreign_marks(entries, path) do
    own = ~w(mark evidence assurance disagreement)
    without_options(entries, path, own ++ Enum.map(own, &("cell_" <> &1)), &foreign/2)
  end

  defp foreign(entry, "cell_" <> option = key),
    do: foreign(entry[key], entry["cell_field"], option)

  defp foreign(entry, option),
    do: foreign(entry[option], entry["name"] || entry["title"], option)

  defp foreign(source, field, option) do
    own = "#{field}_#{option}"

    if source != %{"calc" => own},
      do: "a spec can only show the value's own #{option}, from #{own}"
  end

  defp without_options(entries, path, options, why) do
    Enum.reduce(options, {entries, []}, fn option, {entries, rejections} ->
      {entries, rejected} = without_option(entries, path, option, &why.(&1, option))
      {entries, rejections ++ rejected}
    end)
  end

  # The fields, or the components with a row layout, without `option` where
  # `why` gives a reason to leave it out.
  defp without_option(entries, path, option, why) do
    entries
    |> Enum.with_index()
    |> Enum.map_reduce([], fn {entry, index}, rejections ->
      at = "#{path}[#{index}]"

      case entry do
        %{^option => _value} ->
          {entry, rejected} = drop_option(entry, at, option, why)
          {entry, rejections ++ rejected}

        %{"row_layout" => %{^option => _value} = layout} ->
          {layout, rejected} = drop_option(layout, "#{at}.row_layout", option, why)
          {%{entry | "row_layout" => layout}, rejections ++ rejected}

        _none ->
          {entry, rejections}
      end
    end)
  end

  defp drop_option(entry, at, option, why) do
    case why.(entry) do
      nil -> {entry, []}
      reason -> {Map.delete(entry, option), [Rejection.new("#{at}.#{option}", option, reason)]}
    end
  end

  # --- the layout and the document pane --------------------------------------------------

  # A layout places every component it names, so it is carried whole or not at all.
  defp layout_spec(module, carried) do
    case AshA2ui.Layout.layout(module) do
      nil ->
        {nil, []}

      layout ->
        placed = Enum.flat_map(layout.columns, & &1.components)

        case placed -- Enum.map(carried, &Component.key/1) do
          [] ->
            {layout_entry(layout), []}

          missing ->
            {nil,
             [
               Rejection.new(
                 "layout",
                 "layout",
                 "places #{Enum.map_join(missing, ", ", &inspect/1)}, which the spec does not " <>
                   "carry — keep it in the declared surface"
               )
             ]}
        end
    end
  end

  # Defaults stay unspoken.
  defp layout_entry(layout) do
    %{"name" => to_string(layout.name), "columns" => Enum.map(layout.columns, &column_entry/1)}
  end

  defp column_entry(column) do
    %{"name" => to_string(column.name)}
    |> put_value("label", column.label)
    |> put_value("row", if(column.row != 1, do: column.row))
    |> put_value("weight", if(column.weight != 1, do: column.weight))
    |> put_value("min", if(column.min != 0, do: column.min))
    |> put_value("expanded", if(column.expanded, do: true))
    |> put_value("collapse", if(column.collapse, do: true))
    |> put_list("components", column.components)
    |> put_list("contexts", column.contexts)
    |> put_value("preset", column.preset && to_string(column.preset))
    |> put_value(
      "context",
      column.preset && length(column.contexts) == 1 && to_string(hd(column.contexts))
    )
  end

  # Its links, the breadcrumb and the buttons with an address, are left out and reported.
  defp page_header_spec(module) do
    case AshA2ui.Info.page_header(module) do
      nil ->
        {nil, []}

      header ->
        [section] = AshA2ui.sections()
        definition = Enum.find(section.entities, &(&1.name == :page_header))

        entry =
          %{"context" => to_string(header.context), "title" => to_string(header.title)}
          |> put_value("eyebrow", header.eyebrow)
          |> put_entities("tags", Enum.map(header.tags, &header_item/1))
          |> put_entities("meta", Enum.map(header.meta, &header_item/1))
          |> put_entities(
            "actions",
            for(%{run: run} = act when not is_nil(run) <- header.actions, do: header_action(act))
          )

        {entry, left_out(header, definition, "page_header")}
    end
  end

  defp header_item(item) do
    %{"field" => to_string(item.field)}
    |> put_opt("tone", item.tone)
    |> put_value("icon", item.icon)
    |> put_opt("icon_field", item.icon_field)
    |> put_value("help", item.help)
    |> put_opt("help_field", item.help_field)
    |> put_value("help_label", item.help_label)
  end

  # The actions the header's buttons that a spec carries run: a link, and so an action
  # it only leads to (3.102), is not carried.
  defp header_runs(nil), do: []
  defp header_runs(header), do: for(%{run: run} <- header.actions, run, do: run)

  defp header_action(act) do
    %{"name" => to_string(act.name), "run" => to_string(act.run)}
    |> put_value("label", act.label)
    |> put_opt("visible", act.visible)
    |> put_opt("variant", if(act.variant != :secondary, do: act.variant))
    |> put_value("title", act.title)
  end

  defp document_pane_spec(module, carried) do
    [section] = AshA2ui.sections()
    definition = Enum.find(section.entities, &(&1.name == :document_pane))
    drawn = for %{name: :detail, context: context} <- carried, do: context

    case Enum.filter(
           Extension.get_entities(module, [:a2ui]),
           &is_struct(&1, AshA2ui.DocumentPane)
         ) do
      [] ->
        {nil, []}

      [pane | _] ->
        if pane.context in drawn do
          entry =
            %{
              "name" => to_string(pane.name),
              "context" => to_string(pane.context),
              "source" => to_string(pane.source)
            }
            |> put_opt("regions", pane.regions)
            |> put_opt("shown_when", pane.shown_when)
            |> put_value("label", pane.label)
            |> put_value("description", pane.description)

          {entry, left_out(pane, definition, "document_pane")}
        else
          {nil,
           [
             Rejection.new(
               "document_pane",
               "document_pane",
               "no detail the spec carries renders its context — keep it in the declared surface"
             )
           ]}
        end
    end
  end

  defp put_columns(spec, []), do: spec

  defp put_columns(spec, columns) do
    entries =
      Enum.map(columns, fn column ->
        %{"name" => to_string(column.name)}
        |> put_opt("subtitle", column.subtitle)
        |> put_opt("icon", column.icon)
        |> put_keyword("icon_names", column.icon_names, :name)
        |> put_keyword("icon_tones", column.icon_tones, :name)
        |> put_keyword("icon_labels", column.icon_labels, :raw)
        |> put_opt("more", column.more)
        |> put_opt("detail", column.detail)
        |> put_opt("detail_date", column.detail_date)
        |> put_opt("detail_value", column.detail_value)
        |> put_keyword("detail_text", column.detail_text, :raw)
        |> put_keyword("detail_icon_names", column.detail_icon_names, :name)
        |> put_keyword("detail_icon_tones", column.detail_icon_tones, :name)
      end)

    Map.put(spec, "columns", entries)
  end

  defp put_primary_action(spec, nil), do: spec

  # `variant` is left out at its default, so specs without one stay as they
  # were written.
  defp put_primary_action(spec, action) do
    primary_action =
      %{}
      |> put_opt("label_from", action.label_from)
      |> put_keyword("labels", action.labels, :raw)
      |> put_keyword("variants", action.variants, :name)
      |> put_value("label", action.label)
      |> put_value("variant", if(action.variant != :default, do: to_string(action.variant)))

    Map.put(spec, "primary_action", primary_action)
  end

  defp put_groups(spec, []), do: spec

  defp put_groups(spec, groups) do
    entries =
      Enum.map(groups, fn group ->
        %{"name" => to_string(group.name)}
        |> put_value("label", group.label)
        |> put_value("columns", group.columns)
        |> put_list("fields", group.fields)
      end)

    Map.put(spec, "groups", entries)
  end

  # Nested relationship sub-forms: `name` is the managed action argument;
  # the other keys mirror the field entity's option vocabulary. Defaults
  # (option_limit) stay unspoken — silence is the default, like the DSL.
  defp put_nested_forms(spec, []), do: spec

  defp put_nested_forms(spec, nested_forms) do
    entries =
      Enum.map(nested_forms, fn nested ->
        %{"name" => to_string(nested.name)}
        |> put_value("label", nested.label)
        |> put_list("fields", nested.fields)
        |> put_opt("option_label", nested.option_label)
        |> put_opt("option_value", nested.option_value)
        |> put_opt("option_sort", nested.option_sort)
        |> put_value("option_limit", if(nested.option_limit != 100, do: nested.option_limit))
        |> put_list("option_search", nested.option_search)
      end)

    Map.put(spec, "nested_forms", entries)
  end

  # Sectioned tables carry their dynamic-section config verbatim — the
  # faithful representation (the runtime expansion yields a dynamic number
  # of tables, so a per-section unrolling cannot round-trip). The source is
  # named by its allowlist name; defaults (limit) stay unspoken.
  defp put_sections(spec, nil), do: spec

  # Groups over the table's own rows have no spec vocabulary: rejected in
  # `component_rejections/2`, never carried as a board.
  defp put_sections(spec, %{from_rows?: true}), do: spec

  # Source-less sections (a board's enumerated lanes, optionally swimlaned).
  defp put_sections(spec, %{source: nil} = sections) do
    section =
      %{"scope_by" => to_string(sections.scope_by)}
      |> put_values("values", sections.values)
      |> put_text_keyword("labels", sections.labels)
      |> put_opt("swimlanes_by", sections.swimlanes_by)
      |> put_values("swimlane_values", sections.swimlane_values)
      |> put_text_keyword("swimlane_labels", sections.swimlane_labels)
      |> put_keyword("swimlane_tones", sections.swimlane_tones, :name)
      |> put_value("limit", if(sections.limit == 50, do: nil, else: sections.limit))

    Map.put(spec, "sections", section)
  end

  defp put_sections(spec, sections) do
    section =
      %{"source" => short_name(sections.source), "scope_by" => to_string(sections.scope_by)}
      |> put_opt("label", sections.label)
      |> put_opt("value", sections.value)
      |> put_opt("read_action", sections.read_action)
      |> put_opt("sort", sections.sort)
      |> put_value("limit", if(sections.limit == 50, do: nil, else: sections.limit))

    Map.put(spec, "sections", section)
  end

  # --- queries -----------------------------------------------------------------------

  defp query_specs(module) do
    Enum.map(AshA2ui.Info.queries(module), fn query ->
      %{"name" => to_string(query.name)}
      |> put_list("search_fields", query.search_fields)
      |> put_list("sortable", query.sortable)
      |> put_list("filters", query.filters)
      |> put_list("hidden_filters", query.hidden_filters)
      |> put_list("range_filters", query.range_filters)
      |> put_default_sort(query.default_sort)
      |> put_opt("default_preset", query.default_preset)
      |> put_value("preset_picker", if(query.preset_picker == false, do: false))
      |> put_value("apply_on_change", if(query.apply_on_change == true, do: true))
      |> put_value("page_size", query.page_size)
      |> put_value("max_page_size", query.max_page_size)
      |> put_presets(query.presets)
    end)
  end

  defp put_presets(spec, []), do: spec

  defp put_presets(spec, presets) do
    entries =
      Enum.map(presets, fn preset ->
        %{"name" => to_string(preset.name)}
        |> put_keyword("filter", preset.filter, :raw)
        |> put_opt("read_action", preset.read_action)
        |> put_value("calendar_anchor", preset.calendar_anchor)
      end)

    Map.put(spec, "presets", entries)
  end

  # --- fields ------------------------------------------------------------------------

  defp field_specs(module) do
    Enum.map(AshA2ui.Info.fields(module), fn field ->
      %{"name" => to_string(field.name)}
      |> put_value("label", field.label)
      |> put_opt("widget", field.widget)
      |> put_opt("format", field.format)
      |> put_value("order", field.order)
      |> put_value("hidden", field.hidden)
      |> put_list("source", field.source)
      |> put_opt("relationship", field.relationship)
      |> put_opt("option_label", field.option_label)
      |> put_opt("option_value", field.option_value)
      |> put_opt("option_sort", field.option_sort)
      |> put_value("option_limit", field.option_limit)
      |> put_list("option_search", field.option_search)
      |> put_link(field.link)
      |> put_opt("links", field.links)
      |> put_opt("link_label", field.link_label)
      |> put_opt("link_url", field.link_url)
      |> put_value("download", field.download)
      |> put_value("pairs", field.pairs)
      |> put_value("steps", field.steps)
      |> put_opt("review", field.review)
      |> put_calc("receipt", field.receipt)
      |> put_calc("mark", field.mark)
      |> put_calc("evidence", field.evidence)
      |> put_calc("assurance", field.assurance)
      |> put_calc("disagreement", field.disagreement)
      |> put_opt("field_action", field.field_action)
      |> put_opt("field_action_visible", field.field_action_visible)
      |> put_value("note", field.note)
      |> put_value("help", field.help)
      |> put_value("max_length", field.max_length)
      |> put_value("hide_label", field.hide_label)
      |> put_value("required", field.required)
      |> put_opt("default_from", field.default_from)
      |> put_value("empty_text", if(is_binary(field.empty_text), do: field.empty_text))
      |> put_keyword("badge_text", field.badge_text, :raw)
      |> put_keyword("badge_tones", field.badge_tones, :name)
      |> put_keyword("badge_help", field.badge_help, :raw)
    end)
  end

  # `link :relationship` is a name; `link {surface, id_path}` the explicit
  # {"surface", "path"} object (the surface key as a string, the path as a
  # name list — a bare atom path is the one-step list).
  defp put_link(spec, nil), do: spec
  defp put_link(spec, name) when is_atom(name), do: Map.put(spec, "link", to_string(name))

  defp put_link(spec, {surface, path}) do
    Map.put(spec, "link", %{
      "surface" => to_string(surface),
      "path" => path |> List.wrap() |> Enum.map(&to_string/1)
    })
  end

  # --- actions -----------------------------------------------------------------------

  defp action_specs(module, resource, components) do
    [section] = AshA2ui.sections()
    definition = Enum.find(section.entities, &(&1.name == :action))

    # The actions a spec can reach: row actions, those of the page header, the
    # form's create/update (including primary defaults). An `action` entity
    # reachable ONLY through a rejected feature (inline editing commits
    # through its update_action) would make the spec unresolvable — it is
    # rejected visibly alongside the feature that carried it.
    reachable =
      components
      |> reachable_from_spec(resource)
      |> Enum.concat(
        VerifyComponents.field_actions(AshA2ui.Info.fields(module), components, false)
      )
      |> Enum.concat(header_runs(AshA2ui.Info.page_header(module)))
      |> MapSet.new()

    AshA2ui.Info.action_settings(module)
    |> Enum.with_index()
    |> Enum.flat_map_reduce([], fn {action, index}, acc ->
      path = "actions[#{index}]"

      if MapSet.member?(reachable, action.name) do
        spec =
          %{"name" => to_string(action.name)}
          |> put_value("label", action.label)
          |> put_value("icon", action.icon)
          |> put_value("refreshes", refresh_tables(action.refreshes))
          |> put_list("prompt_fields", action.prompt_fields)
          |> put_value("prompt_title", action.prompt_title)
          |> put_keyword("visible_when", action.visible_when, :raw)
          |> put_via(Map.get(action, :via))
          |> put_optimistic(Map.get(action, :optimistic), action)

        {[spec], acc ++ refresh_rejections(action, path) ++ left_out(action, definition, path)}
      else
        # A compile-verified declared surface only carries reachable actions,
        # so this can only be an action whose reachability rode on a rejected
        # feature: the editable block's update_action, a bulk action.
        {[],
         acc ++
           [
             Rejection.new(
               path,
               to_string(action.name),
               "action #{inspect(action.name)} is only reachable through what the spec does " <>
                 "not carry (an editable block, bulk actions, a field's field_action_when) — " <>
                 "the action's metadata is " <>
                 "rejected with it, or the spec would not resolve"
             )
           ]}
      end
    end)
  end

  # A spec's `refreshes` names tables only: sections of one are carried as
  # the whole table, and the narrowing is reported.
  defp refresh_tables(nil), do: nil

  defp refresh_tables(targets) do
    targets
    |> Enum.map(fn
      {table, _sections} -> to_string(table)
      table -> to_string(table)
    end)
    |> Enum.uniq()
  end

  defp refresh_rejections(action, path) do
    for {table, _sections} <- List.wrap(action.refreshes) do
      Rejection.new(
        "#{path}.refreshes",
        "refreshes",
        "names sections of #{inspect(table)} — a spec refreshes whole tables, so the " <>
          "composed surface refreshes all of #{inspect(table)}"
      )
    end
  end

  # The action names a spec-declared component can reach: every component's
  # row actions and typed actions, plus the primary create/update the form
  # falls back to.
  defp reachable_from_spec(components, resource) do
    Enum.flat_map(components, fn component ->
      component.row_actions ++
        Enum.reject([component.create_action, component.update_action], &is_nil/1)
    end)
    |> Enum.concat(primary_action_names(resource))
    |> Enum.uniq()
  end

  defp primary_action_names(resource) do
    [:create, :update]
    |> Enum.map(fn type ->
      case Ash.Resource.Info.primary_action(resource, type) do
        %{name: name} -> name
        nil -> nil
      end
    end)
    |> Enum.reject(&is_nil/1)
  end

  # `via` re-points a row action at a host-provided MFA. The spec carries it
  # as "Mod.fun/arity" (the delegate's full arity — the handler prepends the
  # dispatch context to the extra args) plus the args array. Resolving the
  # spec requires the module in the host's :via_allowlist, so a stored spec
  # never silently re-points an action at code the host has not sanctioned.
  # Catalog 3.86: the overlay the browser shows the moment the action
  # dispatches, and what happens when it fails.
  defp put_optimistic(spec, :remove, %{on_failure: :restore}),
    do: Map.put(spec, "optimistic", "remove") |> Map.put("on_failure", "restore")

  defp put_optimistic(spec, {:set, field, from: prompt}, %{on_failure: :restore}),
    do:
      Map.put(spec, "optimistic", %{
        "set" => to_string(field),
        "from" => to_string(prompt)
      })
      |> Map.put("on_failure", "restore")

  defp put_optimistic(spec, _optimistic, _action), do: spec

  defp put_via(spec, nil), do: spec

  defp put_via(spec, {module, function, args}) do
    arity = 1 + length(args)

    Map.put(spec, "via", %{
      "mfa" => "#{inspect(module)}.#{function}/#{arity}",
      "args" => args
    })
  end

  # --- contexts ----------------------------------------------------------------------

  defp context_specs(module) do
    Enum.map(AshA2ui.Info.contexts(module), fn context ->
      %{"name" => to_string(context.name), "resource" => short_name(context.resource)}
      |> put_value("label", context.label)
      |> put_opt("option_label", context.option_label)
      |> put_opt("option_value", context.option_value)
      |> put_opt("option_sort", context.option_sort)
      |> put_value("option_limit", context.option_limit)
      |> put_list("option_search", context.option_search)
      |> put_opt("depends_on", context.depends_on)
      |> put_list("depends_on_path", context.depends_on_path)
      |> put_value("auto_select_single", context.auto_select_single)
      |> put_value("picker", context.picker)
    end)
  end

  # --- value conversion --------------------------------------------------------------

  defp short_name(module), do: module |> Module.split() |> List.last()

  defp put_opt(spec, _key, nil), do: spec
  defp put_opt(spec, key, name) when is_atom(name), do: Map.put(spec, key, to_string(name))
  defp put_opt(spec, key, name) when is_binary(name), do: Map.put(spec, key, name)

  defp put_values(spec, _key, nil), do: spec
  defp put_values(spec, key, values), do: Map.put(spec, key, Enum.map(values, &to_string/1))

  defp put_text_keyword(spec, _key, []), do: spec

  defp put_text_keyword(spec, key, keyword),
    do: Map.put(spec, key, Map.new(keyword, fn {k, v} -> {to_string(k), to_string(v)} end))

  defp put_value(spec, _key, nil), do: spec
  defp put_value(spec, key, value), do: Map.put(spec, key, value)

  defp put_list(spec, _key, nil), do: spec
  defp put_list(spec, _key, []), do: spec
  defp put_list(spec, key, names), do: Map.put(spec, key, Enum.map(names, &entry_name/1))

  defp entry_name(name) when is_atom(name), do: to_string(name)
  defp entry_name(path) when is_list(path), do: Enum.map(path, &to_string/1)
  defp entry_name(name) when is_binary(name), do: name

  # DSL keyword shapes → JSON objects with string keys (the parser's
  # `:raw_keyword` / `:string_keyword` / `:name_keyword` input shape).
  defp put_keyword(spec, _key, nil, _mode), do: spec
  defp put_keyword(spec, _key, [], _mode), do: spec

  defp put_keyword(spec, key, keyword, mode) when is_list(keyword) do
    object =
      Map.new(keyword, fn {keyword_key, value} ->
        value =
          case mode do
            :name -> entry_name(value)
            :raw -> value
          end

        {keyword_key(keyword_key), value}
      end)

    Map.put(spec, key, object)
  end

  defp keyword_key(key) when is_atom(key), do: to_string(key)
  defp keyword_key(key) when is_binary(key), do: key

  defp put_default_sort(spec, []), do: spec

  defp put_default_sort(spec, sort) when is_list(sort) do
    entries =
      Enum.map(sort, fn {field, direction} ->
        %{"field" => to_string(field), "direction" => to_string(direction)}
      end)

    Map.put(spec, "default_sort", entries)
  end
end
