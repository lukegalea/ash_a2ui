defmodule AshA2ui.Dynamic.Parser do
  @moduledoc """
  Turns a JSON-decoded surface spec (see `AshA2ui.Dynamic`) into the same
  entity structs the `a2ui` DSL compiles to.

  Every entity is built through `Spark.Dsl.Entity.build` with the
  extension's own entity definitions, so Spark's option schemas (types,
  `one_of` values, required options, defaults) apply to dynamic specs exactly
  as they do to DSL blocks. The parser's own job is shape conversion —
  JSON strings/objects/arrays to the atoms, keyword lists, and tuples the
  schemas expect — plus the dynamic-only checks that need spec-level
  context (identifier format, widget/format/tone vocabulary, the link
  shape, resource-allowlist lookups for contexts, related tables and
  section sources).

  Every key that is not of the entity it is given on is an error that names its
  path, and so is one that the component's kind would not draw.

  The names a spec gives its own parts, and the fields and actions it names,
  become atoms (`^[a-zA-Z]\\w*$`, at most 64 bytes). A misspelt one does too, on
  purpose: the shared verifiers then reject it with the compile-time messages that
  list what is available, which is what lets an LLM self-correct. A spec's size
  bounds how many, and a name this node has never seen is refused once half of its
  atom table is in use. The modules, resources and sources of the host are never
  made from a spec's text: they are looked up in what the host allowed, as text.

  A field or an action may have a name that ends in `?`. Such a name is one the
  resource already has or is refused: it never becomes a new atom, and no part of a
  spec is given one.
  """

  alias AshA2ui.Dynamic.{Error, Sources}
  alias Spark.Dsl.Entity
  alias Spark.Options.ValidationError

  @name_regex ~r/\A[a-zA-Z][a-zA-Z0-9_]*\z/
  @predicate_regex ~r/\A[a-zA-Z][a-zA-Z0-9_]*\?\z/
  @max_name_bytes 64
  @max_list_entries 64

  # Every widget the encoder renders / format it applies. Arbitrary atoms
  # would silently fall back to TextField — reject them loudly instead.
  @widgets ~w(text_field text_area check_box switch choice_picker date_time_input)
  @formats ~w(date)
  # Read from the value's own `<field>_<option>`; see own_mark/4.
  @own [:mark, :evidence, :assurance, :disagreement]

  @top_level_keys ~w(resource title components queries fields actions contexts layout
                     document_pane page_header)

  @doc """
  Parses `spec` (a JSON-decoded, string-keyed map) into the `a2ui` section's
  entity structs, in the section's canonical order (contexts, queries,
  components, fields, actions).

  `allowlist` is the `%{"Name" => module}` resource allowlist (used to
  resolve context resources). Returns `{:ok, entities}` or
  `{:error, [%AshA2ui.Dynamic.Error{}]}` with every problem found.

  ## Options

    * `:resource` — the resource the surface renders.
    * `:sources` — what a component's `"source"` may name, as
      `AshA2ui.Dynamic.resolve/2` takes it (default: nothing).
    * `:via_allowlist` — the modules an action's `"via"` may name (default: none).
  """
  @spec parse(map, %{String.t() => module}, keyword) ::
          {:ok, [struct]} | {:error, [Error.t()]}
  def parse(spec, allowlist, opts \\ [])

  def parse(spec, allowlist, opts) when is_map(spec) do
    host = %{
      allowlist: allowlist,
      resource: opts[:resource],
      sources: Sources.new!(opts[:sources] || %{}),
      via: opts[:via_allowlist] || []
    }

    # The names of a resource are there to be looked up once its module is loaded.
    Enum.each([host.resource | Map.values(allowlist)], &(&1 && Code.ensure_loaded(&1)))

    with :ok <- check_unknown_keys(spec) do
      collect_entities(spec, host)
    end
  end

  def parse(_spec, _allowlist, _opts) do
    {:error, [Error.new("", "the surface spec must be a JSON object")]}
  end

  defp collect_entities(spec, host) do
    results = [
      parse_entities(spec, "contexts", &parse_context(&1, &2, host.allowlist)),
      parse_entities(spec, "queries", &parse_query/2),
      parse_entities(spec, "components", &parse_component(&1, &2, host)),
      parse_entities(spec, "fields", &parse_field/2),
      parse_entities(spec, "actions", &parse_action(&1, &2, host.via)),
      parse_one(spec, "layout", &parse_layout/2),
      parse_one(spec, "document_pane", &parse_document_pane/2),
      parse_one(spec, "page_header", &parse_page_header/2)
    ]

    case Enum.flat_map(results, fn {_entities, errors} -> errors end) do
      [] -> {:ok, Enum.flat_map(results, fn {entities, _errors} -> entities end)}
      errors -> {:error, errors}
    end
  end

  # The spec linter: unknown top-level keys are a visible validation error —
  # one per key, sorted for deterministic tool loops — never silently
  # ignored. An LLM that mistyped several keys gets every correction in a
  # single round trip, matching the "every verifier runs" philosophy of
  # resolve/2's validation pipeline.
  defp check_unknown_keys(spec) do
    spec
    |> Map.keys()
    |> Enum.reject(&(&1 in @top_level_keys))
    |> Enum.sort_by(&to_string/1)
    |> case do
      [] ->
        :ok

      unknown ->
        {:error,
         Enum.map(unknown, fn key ->
           Error.new(
             to_string(key),
             "unknown spec key #{inspect(key)} — the spec supports: " <>
               Enum.join(@top_level_keys, ", ")
           )
         end)}
    end
  end

  defp parse_entities(spec, key, parser) do
    case Map.get(spec, key, []) do
      entries when is_list(entries) and length(entries) <= @max_list_entries ->
        entries
        |> Enum.with_index()
        |> Enum.map(fn {entry, index} -> parser.(entry, "#{key}[#{index}]") end)
        |> Enum.reduce({[], []}, fn
          {:ok, entity}, {entities, errors} -> {entities ++ [entity], errors}
          {:error, new_errors}, {entities, errors} -> {entities, errors ++ new_errors}
        end)

      entries when is_list(entries) ->
        {[], [Error.new(key, "at most #{@max_list_entries} #{key} are supported")]}

      _not_a_list ->
        {[], [Error.new(key, "#{inspect(key)} must be an array")]}
    end
  end

  # A surface has at most one of these, so it is an object and not an array.
  defp parse_one(spec, key, parser) do
    case Map.get(spec, key) do
      nil -> {[], []}
      entry when is_map(entry) -> entry |> parser.(key) |> one_result()
      _not_an_object -> {[], [Error.new(key, "#{key} must be a JSON object")]}
    end
  end

  defp one_result({:ok, entity}), do: {[entity], []}
  defp one_result({:error, errors}), do: {[], errors}

  # --- the layout and the document pane -----------------------------------------

  @layout_keys %{"name" => {:name, :own_name}}

  @layout_column_keys %{
    "name" => {:name, :own_name},
    "label" => :label,
    "row" => {:row, {:integer, 1..2}},
    "weight" => {:weight, {:integer, 1..12}},
    "min" => {:min, {:integer, 0..2000}},
    "expanded" => :expanded,
    "collapse" => :collapse,
    "components" => {:components, :name_list},
    "contexts" => {:contexts, :name_list},
    "preset" => {:preset, :existing_name},
    "context" => {:context, :existing_name}
  }

  # How many columns, which is expanded and what stands in them is for the shared
  # verifier (`AshA2ui.Verifiers.VerifySurfaceLayout`).
  defp parse_layout(entry, path) do
    with {:ok, opts} <- convert_options(entry, @layout_keys, ["columns"], path),
         {:ok, columns} <- parse_list(entry, "columns", path, &parse_layout_column/2),
         do: build_entity(:layout, entity_def(:layout), opts, [columns: columns], path)
  end

  defp parse_layout_column(entry, path) do
    [column_def] = entity_def(:layout).entities[:columns]

    with {:ok, opts} <- convert_options(entry, @layout_column_keys, [], path),
         {:ok, opts} <-
           preset_opts(Map.get(entry, "preset"), Map.get(entry, "context"), opts, path),
         do: build_entity(:column, column_def, opts, [], path)
  end

  # `preset` + the context it shows, cast to the DSL's atoms. The entity
  # schema carries no `context` (it is the preset's, on the wire), so it is
  # folded into `contexts` for the column to carry one context exactly.
  defp preset_opts(nil, nil, opts, _path), do: {:ok, opts}
  defp preset_opts(nil, _context, opts, _path), do: {:ok, opts}

  defp preset_opts(preset, context, opts, path) when is_binary(preset) and is_binary(context) do
    # Presets are a fixed set; the context is a declared one. Neither creates
    # an atom: an unknown name is refused, never minted.
    with {:ok, preset} <- known_atom(preset, [:retained_inspector], path, "preset"),
         {:ok, ctx} <- existing_atom(context, path, "context") do
      contexts =
        Keyword.get(opts, :contexts, []) |> List.wrap() |> Enum.uniq() |> Enum.reject(&is_nil/1)

      contexts = if ctx in contexts, do: contexts, else: contexts ++ [ctx]

      {:ok,
       opts
       |> Keyword.delete(:context)
       |> Keyword.merge(preset: preset, contexts: contexts)}
    end
  end

  defp preset_opts(_preset, _context, _opts, path),
    do: {:error, [Error.new(path, "preset must name its context")]}

  defp known_atom(string, allowed, path, what) do
    atom = String.to_existing_atom(string)

    if atom in allowed,
      do: {:ok, atom},
      else: {:error, [Error.new(path, "unknown #{what} #{inspect(string)}")]}
  rescue
    _ -> {:error, [Error.new(path, "unknown #{what} #{inspect(string)}")]}
  end

  defp existing_atom(string, path, what) do
    {:ok, String.to_existing_atom(string)}
  rescue
    _ -> {:error, [Error.new(path, "unknown #{what} #{inspect(string)}")]}
  end

  # The address parameter that opens the pane is the host's, so it is no key.
  @document_pane_keys %{
    "name" => {:name, :own_name},
    "context" => :context,
    "source" => {:source, :existing_name},
    "regions" => {:regions, :existing_name},
    "shown_when" => {:shown_when, :existing_name},
    "label" => :label,
    "description" => :description
  }

  defp parse_document_pane(entry, path) do
    with {:ok, opts} <- convert_options(entry, @document_pane_keys, [], path),
         do: build_entity(:document_pane, entity_def(:document_pane), opts, [], path)
  end

  # --- the page header ------------------------------------------------------------

  # A breadcrumb and a button that is a link go to addresses of the host's pages, and how a
  # button is painted is the host's word, so none of them is a key.
  @page_header_keys %{
    "context" => :context,
    "title" => {:title, :name},
    "eyebrow" => {:eyebrow, :words}
  }

  @header_item_keys %{
    "field" => {:field, :name},
    "tone" => {:tone, :name},
    "icon" => {:icon, :raw},
    "icon_field" => {:icon_field, :name},
    "help" => {:help, :raw},
    "help_field" => {:help_field, :name},
    "help_label" => {:help_label, :raw}
  }

  @header_variants Map.new(~w(primary secondary quiet)a, &{Atom.to_string(&1), &1})

  @header_action_keys %{
    "name" => {:name, :own_name},
    "run" => {:run, :name},
    "label" => :label,
    "visible" => {:visible, :name},
    "variant" => {:variant, {:enum, @header_variants}},
    "title" => {:title, :raw}
  }

  defp parse_page_header(entry, path) do
    lists = [tags: @header_item_keys, meta: @header_item_keys, actions: @header_action_keys]
    nested = Enum.map(Keyword.keys(lists), &to_string/1)

    with {:ok, opts} <- convert_options(entry, @page_header_keys, nested, path),
         {:ok, parts} <- parse_header_parts(entry, lists, path),
         do: build_entity(:page_header, entity_def(:page_header), opts, parts, path)
  end

  defp parse_header_parts(entry, lists, path) do
    results =
      for {list, keys} <- lists do
        {list, parse_list(entry, to_string(list), path, &parse_header_part(list, keys, &1, &2))}
      end

    case Enum.flat_map(results, fn {_list, {_, found}} = each -> refused(each, found) end) do
      [] -> {:ok, Enum.map(results, fn {list, {:ok, parts}} -> {list, parts} end)}
      errors -> {:error, errors}
    end
  end

  defp refused({_list, {:ok, _parts}}, _found), do: []
  defp refused({_list, {:error, _errors}}, errors), do: errors

  defp parse_header_part(:actions, _keys, entry, path) when not is_map_key(entry, "run"),
    do: {:error, [Error.new("#{path}.run", "each button names the action that it runs")]}

  defp parse_header_part(list, keys, entry, path) do
    [definition] = entity_def(:page_header).entities[list]

    with {:ok, opts} <- convert_options(entry, keys, [], path),
         do: build_entity(definition.name, definition, opts, [], path)
  end

  # The entities under `key`, with the problems of every one of them.
  defp parse_list(entry, key, path, parser) do
    case Map.get(entry, key) do
      nil ->
        {:ok, []}

      entries when is_list(entries) and length(entries) <= @max_list_entries ->
        {parsed, errors} =
          entries
          |> Enum.with_index()
          |> Enum.map(fn
            {item, index} when is_map(item) ->
              parser.(item, "#{path}.#{key}[#{index}]")

            {_, index} ->
              {:error, [Error.new("#{path}.#{key}[#{index}]", "must be a JSON object")]}
          end)
          |> Enum.split_with(&match?({:ok, _entity}, &1))

        if errors == [],
          do: {:ok, Enum.map(parsed, &elem(&1, 1))},
          else: {:error, Enum.flat_map(errors, &elem(&1, 1))}

      _not_a_list ->
        {:error,
         [
           Error.new(
             "#{path}.#{key}",
             "#{key} must be an array of at most #{@max_list_entries} objects"
           )
         ]}
    end
  end

  # --- components -------------------------------------------------------------

  @component_keys %{
    "name" => {:as, :own_name},
    "label" => :label,
    "section" => :section,
    "section_note" => :section_note,
    "heading" => :heading,
    "description" => :description,
    "footer_note" => :footer_note,
    "footer_link" => {:footer_link, :site_link},
    "hide_empty" => {:hide_empty, :name_list},
    "fields" => :fields,
    "read_action" => :read_action,
    "create_action" => :create_action,
    "update_action" => :update_action,
    "row_actions" => :row_actions,
    "query" => :query,
    "context_filter" => :context_filter,
    "require_context" => :require_context,
    "select_context" => :select_context,
    "context" => :context,
    "display" => :display,
    "date_field" => :date_field,
    "end_date_field" => :end_date_field,
    "granularity" => :granularity,
    "granularities" => :granularities,
    "row_field" => :row_field,
    "column_field" => :column_field,
    "cell_field" => :cell_field,
    "cell_mark" => {:cell_mark, :mark},
    "cell_evidence" => {:cell_evidence, :evidence},
    "cell_assurance" => {:cell_assurance, :assurance},
    "cell_disagreement" => {:cell_disagreement, :disagreement},
    "cell_receipt" => {:cell_receipt, :address},
    "cell_sign" => {:cell_sign, {:enum, %{"yes_no" => :yes_no}}},
    "type" => {:type, {:enum, Map.new(AshA2ui.Chart.types(), &{Atom.to_string(&1), &1})}},
    "window" => {:window, :window},
    # A tool's parameter names have no "?", so neither does the key.
    "live_end" => :live_end?,
    "limit" => {:limit, {:integer, 1..AshA2ui.LogTail.max_limit()}},
    "follow" => :follow
  }

  # What a chart or a report shows of its source's rows and asks of its action: names the
  # source offers, looked up in it as text.
  @row_keys %{
    chart: ~w(x y band rules events params),
    report: ~w(fields params param_placeholders)
  }
  @source_keys Enum.uniq(List.flatten(Map.values(@row_keys))) -- ["fields"]

  # A hundred years of weeks, which every unit's window is within.
  @max_window_count 5_200

  # Keys a person may well try, with who decides what they ask for.
  @host_keys %{
    "action" => "name a \"source\": the host decides which actions a chart or a report may run",
    "simulated" => "the host says whether the rows of a source are simulated",
    "synthetic" => "the host says whether the rows of a source were made up",
    "confirm" => "the host says which actions ask first",
    "effects" => "the host says what an action will do",
    "tone" => "the host says which actions refuse, remove or stop",
    "world" => "the host chooses the world a surface is shown in"
  }

  # The keys a component of each kind draws. One that another kind draws is refused, where
  # the shared verifiers have nothing to say of it.
  @any_kind ~w(kind)
  @in_section ~w(name label section section_note)
  @kind_keys %{
    table:
      @in_section ++
        ~w(heading description footer_note footer_link fields resource read_action row_actions
           query context_filter require_context select_context display date_field end_date_field
           granularity granularities row_field column_field cell_field cell_mark cell_evidence
           cell_assurance cell_disagreement cell_receipt cell_sign row_layout columns
           sections primary_action hide_empty),
    form: ~w(fields create_action update_action context groups nested_forms),
    detail: @in_section ++ ~w(fields context hide_empty),
    chart: @in_section ++ ~w(source type) ++ @row_keys.chart,
    report: @in_section ++ ~w(source) ++ @row_keys.report,
    tree: @in_section ++ ~w(source context),
    graph: @in_section ++ ~w(source context),
    diff: @in_section ++ ~w(source context),
    log_tail: @in_section ++ ~w(source context limit follow),
    tape: @in_section ++ ~w(source window live_end),
    receipt: @in_section ++ ~w(source context)
  }
  @kinds Map.new(@kind_keys, fn {kind, _keys} -> {Atom.to_string(kind), kind} end)

  @doc false
  def kinds, do: @kinds

  @doc false
  # The keys a component of `kind` draws.
  def kind_keys(kind), do: @any_kind ++ @kind_keys[kind]

  @doc false
  def max_window_count, do: @max_window_count

  # Closed vocabularies, string -> atom by lookup (never created from
  # input).
  @displays %{
    "list" => :list,
    "rows" => :rows,
    "cards" => :cards,
    "compact" => :compact,
    "board" => :board,
    "calendar" => :calendar,
    "timeline" => :timeline,
    "matrix" => :matrix
  }
  @button_variants Map.new(AshA2ui.PrimaryAction.variants(), &{Atom.to_string(&1), &1})
  @window_units Map.new(AshA2ui.Tape.units(), &{Atom.to_string(&1), &1})
  @granularities Map.new(AshA2ui.Calendar.granularities(), &{Atom.to_string(&1), &1})

  @component_nested ~w(row_layout columns groups nested_forms sections primary_action)

  defp component_keys do
    ["kind", "resource", "source"] ++
      Map.keys(@component_keys) ++ @source_keys ++ @component_nested
  end

  defp parse_component(entry, path, host) when is_map(entry) do
    with :ok <- known_keys(entry, component_keys(), path),
         {:ok, kind} <- component_kind(entry, path),
         :ok <- kind_keys(entry, kind, path),
         :ok <- board_without_source(entry, path),
         {:ok, resource} <- component_resource(entry, path, host.allowlist),
         {:ok, grant} <- component_source(entry, kind, path, host),
         {row_entry, entry} = Map.split(entry, Map.get(@row_keys, kind, [])),
         {:ok, opts} <-
           entry
           |> Map.drop(["kind", "resource", "source" | @component_nested])
           |> convert_options(@component_keys, @component_nested, path),
         :ok <- own_mark(opts, opts[:cell_field], path, AshA2ui.Matrix.beside_options()),
         {:ok, source_opts} <- source_options(grant, kind, opts[:type], row_entry, path),
         {:ok, nested} <- parse_component_nested(entry, path, host.allowlist) do
      opts = if resource, do: opts ++ [resource: resource], else: opts

      build_entity(
        :component,
        entity_def(:component),
        [name: kind] ++ opts ++ source_opts,
        nested,
        path
      )
    end
  end

  defp parse_component(_entry, path, _host),
    do: {:error, [Error.new(path, "each component must be a JSON object")]}

  defp component_kind(entry, path) do
    with :ok <- require_kind(entry, path),
         do: convert_enum(:kind, entry["kind"], @kinds, path)
  end

  defp kind_keys(entry, kind, path) do
    drawn = kind_keys(kind)

    case entry |> Map.keys() |> Enum.sort() |> Enum.reject(&(&1 in drawn)) do
      [] ->
        :ok

      keys ->
        {:error,
         for key <- keys do
           Error.new(
             "#{path}.#{key}",
             "a #{kind} does not draw #{inspect(key)} — it takes: #{Enum.join(drawn, ", ")}"
           )
         end}
    end
  end

  # --- sources ---

  # A kind without a source has refused the key already (`kind_keys/3`).
  defp component_source(entry, kind, path, host) do
    if kind in Sources.kinds(),
      do: Sources.fetch(host.sources, entry["source"], kind, host.resource, "#{path}.source"),
      else: {:ok, nil}
  end

  # What the component reads, as the host declared it. Whether a chart's rows are simulated
  # or made up is the host's statement as well: a spec has no key for either.
  defp source_options(nil, _kind, _type, _entry, _path), do: {:ok, []}
  defp source_options(%{module: module}, _kind, _type, _entry, _path), do: {:ok, [source: module]}

  defp source_options(grant, kind, type, entry, path) do
    offered = Sources.params(grant)

    with {:ok, shown} <- row_options(grant, kind, entry, path),
         {:ok, params} <- param_names(entry["params"], offered, path),
         {:ok, placeholders} <- placeholders(entry["param_placeholders"], params, path),
         :ok <- calibration(grant, type, path) do
      {:ok,
       shown ++
         placeholders ++ told(grant, kind) ++ [action: grant.action.name, params: params]}
    end
  end

  defp told(%{synthetic: nil} = grant, :chart), do: [simulated: grant.simulated]

  defp told(grant, :chart),
    do: [simulated: grant.simulated, synthetic: grant.synthetic]

  defp told(_grant, _kind), do: []

  # Without any, the reader is asked for every argument the source offers.
  defp param_names(nil, offered, _path), do: {:ok, offered}
  defp param_names(names, offered, path), do: offered_names(names, offered, :params, path)

  defp placeholders(nil, _params, _path), do: {:ok, []}

  defp placeholders(texts, params, path) when is_map(texts) do
    with {:ok, names} <- offered_names(Map.keys(texts), params, :param_placeholders, path),
         :ok <- placeholder_words(Map.values(texts), path) do
      texts = for name <- names, do: {name, texts[Atom.to_string(name)]}
      {:ok, [param_placeholders: Enum.sort_by(texts, fn {name, _} -> Atom.to_string(name) end)]}
    end
  end

  defp placeholders(_texts, _params, path) do
    {:error,
     [Error.new("#{path}.param_placeholders", "param_placeholders must be a JSON object")]}
  end

  defp placeholder_words(texts, path) do
    if Enum.all?(texts, &words?/1),
      do: :ok,
      else: {:error, [Error.new("#{path}.param_placeholders", "a placeholder is plain words")]}
  end

  # The keys of the rows that the component shows, which are those the host lists.
  @row_options %{
    chart: [x: "x", y: "y", band: "band", rules: "rules", events: "events"],
    report: [fields: "fields"]
  }

  defp row_options(grant, kind, entry, path) do
    @row_options[kind]
    |> Enum.filter(fn {_option, key} -> is_map_key(entry, key) end)
    |> Enum.reduce_while({:ok, []}, fn {option, key}, {:ok, acc} ->
      case row_option(option, entry[key], grant.fields, path) do
        {:ok, converted} -> {:cont, {:ok, [{option, converted} | acc]}}
        error -> {:halt, error}
      end
    end)
  end

  defp row_option(:band, [low, high] = band, _fields, _path)
       when is_number(low) and is_number(high),
       do: {:ok, band}

  defp row_option(option, value, fields, path) when option in [:x, :events] do
    with {:ok, [name]} <- offered_names([value], fields, option, path), do: {:ok, name}
  end

  defp row_option(option, value, fields, path), do: offered_names(value, fields, option, path)

  # Names as the spec gives them against the atoms the host has: none is created.
  defp offered_names(names, offered, option, path) when is_list(names) do
    by_text = Map.new(offered, &{Atom.to_string(&1), &1})

    case Enum.reject(names, &is_map_key(by_text, &1)) do
      [] ->
        {:ok, Enum.map(names, &by_text[&1])}

      [unknown | _more] ->
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{inspect(unknown)} is not one the source offers: " <>
               if(offered == [], do: "it has none", else: Enum.join(offered, ", "))
           )
         ]}
    end
  end

  defp offered_names(_names, _offered, option, path),
    do: {:error, [Error.new("#{path}.#{option}", "#{option} must be an array of names")]}

  defp calibration(grant, type, path) do
    if type == :calibration and is_nil(grant.synthetic) do
      {:error,
       [
         Error.new(
           "#{path}.type",
           "the host does not say whether the rows of this source were made up, so they " <>
             "cannot be drawn as a calibration"
         )
       ]}
    else
      :ok
    end
  end

  # A composed board's lanes are the enumerated values of `scope_by`:
  # resource-sourced lanes are declared in the DSL only.
  defp board_without_source(%{"display" => "board", "sections" => %{"source" => _}}, path) do
    {:error,
     [
       Error.new(
         "#{path}.sections.source",
         ~s(a composed board's lanes are the values of scope_by — drop "source" ) <>
           "(resource-sourced lanes are declared in the DSL only)"
       )
     ]}
  end

  defp board_without_source(_entry, _path), do: :ok

  # A related table's `resource` (a :table reading another resource, scoped
  # by a context): named like a context resource and resolved through the
  # allowlist, so a spec can only read resources the host offers. Whether
  # the component may carry one (tables only, read-only, its fields and
  # context_filter keys on that resource) is the shared verifiers' call.
  defp component_resource(entry, path, allowlist) do
    case Map.fetch(entry, "resource") do
      :error -> {:ok, nil}
      {:ok, name} -> allowlisted_resource(name, "#{path}.resource", allowlist, "resource")
    end
  end

  defp allowlisted_resource(name, path, allowlist, _option) when is_binary(name) do
    case Map.fetch(allowlist, name) do
      {:ok, resource} ->
        {:ok, resource}

      :error ->
        {:error,
         [
           Error.new(
             path,
             "resource #{inspect(name)} is not available to dynamic surfaces — " <>
               "use one of: #{Enum.join(Enum.sort(Map.keys(allowlist)), ", ")}"
           )
         ]}
    end
  end

  defp allowlisted_resource(_name, path, _allowlist, option),
    do: {:error, [Error.new(path, ~s(#{option} must name an allowlisted resource string))]}

  defp require_kind(entry, path) do
    if Map.has_key?(entry, "kind") do
      :ok
    else
      {:error,
       [
         Error.new(
           "#{path}.kind",
           ~s(each component must declare a "kind": ) <>
             (@kinds |> Map.keys() |> Enum.sort() |> Enum.join(", "))
         )
       ]}
    end
  end

  defp parse_component_nested(entry, path, allowlist) do
    component_def = entity_def(:component)
    [row_layout_def] = component_def.entities[:row_layout]
    [column_def] = component_def.entities[:columns]
    [group_def] = component_def.entities[:groups]
    [nested_form_def] = component_def.entities[:nested_forms]
    [sections_def] = component_def.entities[:sections]
    [primary_action_def] = component_def.entities[:primary_action]

    with {:ok, row_layout} <-
           parse_row_layout(Map.get(entry, "row_layout"), row_layout_def, path),
         {:ok, columns} <- parse_columns(Map.get(entry, "columns"), column_def, path),
         {:ok, groups} <- parse_groups(Map.get(entry, "groups"), group_def, path),
         {:ok, nested_forms} <-
           parse_nested_forms(Map.get(entry, "nested_forms"), nested_form_def, path),
         {:ok, sections} <-
           parse_sections(Map.get(entry, "sections"), sections_def, path, allowlist),
         {:ok, primary_action} <-
           parse_primary_action(Map.get(entry, "primary_action"), primary_action_def, path) do
      {:ok,
       [
         row_layout: row_layout,
         columns: columns,
         groups: groups,
         nested_forms: nested_forms,
         sections: sections,
         primary_action: primary_action
       ]}
    end
  end

  @primary_action_keys %{
    "label_from" => :label_from,
    "labels" => :labels,
    "variants" => :variants,
    "label" => :label,
    "variant" => :variant
  }

  defp parse_primary_action(nil, _def, _path), do: {:ok, []}

  defp parse_primary_action(entry, primary_action_def, path) when is_map(entry) do
    path = "#{path}.primary_action"

    with {:ok, opts} <- convert_options(entry, @primary_action_keys, [], path),
         {:ok, action} <- build_entity(:primary_action, primary_action_def, opts, [], path) do
      {:ok, [action]}
    end
  end

  defp parse_primary_action(_entry, _def, path),
    do: {:error, [Error.new("#{path}.primary_action", "primary_action must be a JSON object")]}

  @row_layout_keys %{
    "title" => :title,
    "badge" => :badge,
    "badge_text" => :badge_text,
    "badge_tones" => :badge_tones,
    "badge_help" => :badge_help,
    "meta" => :meta,
    "trailing" => :trailing,
    "expand" => :expand,
    "leading" => :leading,
    "expand_label" => :expand_label,
    "group_by" => :group_by,
    "group_subtitle" => :group_subtitle,
    "group_icon" => :group_icon,
    "receipt" => {:receipt, :receipt},
    "mark" => {:mark, :mark},
    "evidence" => {:evidence, :evidence},
    "assurance" => {:assurance, :assurance},
    "disagreement" => {:disagreement, :disagreement},
    "columns" => {:columns, {:integer, 1..6}}
  }

  # The badge tone vocabulary, string -> atom over AshA2ui.RowLayout.tones/0:
  # a tone is looked up, never created from input.
  @tones Map.new(AshA2ui.RowLayout.tones(), &{Atom.to_string(&1), &1})

  defp parse_row_layout(nil, _def, _path), do: {:ok, []}

  defp parse_row_layout(entry, row_layout_def, path) when is_map(entry) do
    path = "#{path}.row_layout"

    with {:ok, opts} <- convert_options(entry, @row_layout_keys, [], path),
         :ok <- own_mark(opts, opts[:title], path),
         {:ok, layout} <- build_entity(:row_layout, row_layout_def, opts, [], path) do
      {:ok, [layout]}
    end
  end

  defp parse_row_layout(_entry, _def, path),
    do: {:error, [Error.new("#{path}.row_layout", "row_layout must be a JSON object")]}

  @column_keys %{
    "name" => :name,
    "subtitle" => :subtitle,
    "icon" => :icon,
    "icon_names" => :icon_names,
    "icon_tones" => :icon_tones,
    "icon_labels" => :icon_labels,
    "more" => :more,
    "detail" => :detail,
    "detail_date" => :detail_date,
    "detail_value" => :detail_value,
    "detail_text" => :detail_text,
    "detail_icon_names" => :detail_icon_names,
    "detail_icon_tones" => :detail_icon_tones
  }

  # The cell icon vocabulary, string -> atom over AshA2ui.Column.icons/0:
  # an icon is looked up, never created from input.
  @cell_icons Map.new(AshA2ui.Column.icons(), &{Atom.to_string(&1), &1})

  defp parse_columns(nil, _def, _path), do: {:ok, []}

  defp parse_columns(entries, column_def, path)
       when is_list(entries) and length(entries) <= @max_list_entries do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {entry, index}, {:ok, acc} ->
      column_path = "#{path}.columns[#{index}]"

      result =
        with true <- is_map(entry) || {:error, [Error.new(column_path, "must be a JSON object")]},
             {:ok, opts} <- convert_options(entry, @column_keys, [], column_path) do
          build_entity(:column, column_def, opts, [], column_path)
        end

      case result do
        {:ok, column} -> {:cont, {:ok, acc ++ [column]}}
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp parse_columns(_entries, _def, path),
    do:
      {:error,
       [
         Error.new(
           "#{path}.columns",
           "columns must be an array of at most #{@max_list_entries} objects"
         )
       ]}

  @group_keys %{
    "name" => {:name, :own_name},
    "label" => :label,
    "columns" => {:columns, {:integer, 1..6}},
    "fields" => :fields
  }

  defp parse_groups(nil, _def, _path), do: {:ok, []}

  defp parse_groups(entries, group_def, path) when is_list(entries) do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {entry, index}, {:ok, acc} ->
      group_path = "#{path}.groups[#{index}]"

      result =
        with true <- is_map(entry) || {:error, [Error.new(group_path, "must be a JSON object")]},
             {:ok, opts} <- convert_options(entry, @group_keys, [], group_path) do
          build_entity(:group, group_def, opts, [], group_path)
        end

      case result do
        {:ok, group} -> {:cont, {:ok, acc ++ [group]}}
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp parse_groups(_entries, _def, path),
    do: {:error, [Error.new("#{path}.groups", "groups must be an array")]}

  @nested_form_keys %{
    "name" => :name,
    "label" => :label,
    "fields" => :fields,
    "option_label" => :option_label,
    "option_value" => :option_value,
    "option_sort" => :option_sort,
    "option_limit" => {:option_limit, {:integer, 1..500}},
    "option_search" => :option_search
  }

  # Nested relationship sub-forms, named by the action argument a
  # manage_relationship change consumes on the form's actions. All checks
  # that need resource knowledge (the manage_relationship change, the
  # interaction mode, option attributes) stay with VerifyNestedForms, which
  # runs over the resolved entities exactly as it does at compile time.
  defp parse_nested_forms(nil, _def, _path), do: {:ok, []}

  defp parse_nested_forms(entries, nested_form_def, path) when is_list(entries) do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {entry, index}, {:ok, acc} ->
      nested_path = "#{path}.nested_forms[#{index}]"

      result =
        with true <- is_map(entry) || {:error, [Error.new(nested_path, "must be a JSON object")]},
             {:ok, opts} <- convert_options(entry, @nested_form_keys, [], nested_path) do
          build_entity(:nested_form, nested_form_def, opts, [], nested_path)
        end

      case result do
        {:ok, nested_form} -> {:cont, {:ok, acc ++ [nested_form]}}
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp parse_nested_forms(_entries, _def, path),
    do: {:error, [Error.new("#{path}.nested_forms", "nested_forms must be an array")]}

  @section_keys %{
    "scope_by" => :scope_by,
    "value" => :value,
    "read_action" => :read_action,
    "sort" => :sort,
    "limit" => {:limit, {:integer, 1..500}}
  }

  # Sectioned tables: the dynamic-section config that expands a `:table`
  # template into one concrete table per record of its `source` at render
  # time. The source is named like a context resource — resolved through the
  # allowlist, so a spec can only enumerate sections of resources the host
  # offers. ("label" is handled like "resource" below: it names an attribute
  # here, while field/group labels are strings.)
  defp parse_sections(nil, _def, _path, _allowlist), do: {:ok, []}

  @enumerated_section_keys %{
    "scope_by" => :scope_by,
    "values" => :values,
    "labels" => :labels,
    "limit" => {:limit, {:integer, 1..500}},
    "swimlanes_by" => :swimlanes_by,
    "swimlane_values" => :swimlane_values,
    "swimlane_labels" => :swimlane_labels,
    "swimlane_tones" => :swimlane_tones
  }

  # Without a "source", the sections are the enumerated values of
  # `scope_by` (a board's lanes, optionally split by `swimlanes_by`). The
  # shared verifiers check every value and key against the enumeration;
  # AshA2ui.Dynamic additionally caps the cells of a composed board.
  defp parse_sections(entry, sections_def, path, _allowlist)
       when is_map(entry) and not is_map_key(entry, "source") do
    section_path = "#{path}.sections"

    with {:ok, opts} <- convert_options(entry, @enumerated_section_keys, [], section_path) do
      case build_entity(:sections, sections_def, opts, [], section_path) do
        {:ok, sections} -> {:ok, [sections]}
        error -> error
      end
    end
  end

  defp parse_sections(entry, sections_def, path, allowlist) when is_map(entry) do
    section_path = "#{path}.sections"

    with {:ok, source} <- sections_source(entry, section_path, allowlist),
         {:ok, label} <- section_label(entry, section_path),
         entry = Map.delete(entry, "label"),
         {:ok, opts} <-
           convert_options(Map.delete(entry, "source"), @section_keys, [], section_path) do
      opts = if label, do: [{:label, label} | opts], else: opts

      case build_entity(:sections, sections_def, [{:source, source} | opts], [], section_path) do
        {:ok, sections} -> {:ok, [sections]}
        error -> error
      end
    end
  end

  defp parse_sections(_entry, _def, path, _allowlist),
    do: {:error, [Error.new("#{path}.sections", "sections must be a JSON object")]}

  defp sections_source(entry, path, allowlist) do
    case Map.fetch(entry, "source") do
      {:ok, name} when is_binary(name) ->
        case Map.fetch(allowlist, name) do
          {:ok, resource} ->
            {:ok, resource}

          :error ->
            {:error,
             [
               Error.new(
                 "#{path}.source",
                 "resource #{inspect(name)} is not available to dynamic surfaces — " <>
                   "use one of: #{Enum.join(Enum.sort(Map.keys(allowlist)), ", ")}"
               )
             ]}
        end

      _missing_or_not_binary ->
        {:error, [Error.new("#{path}.source", ~s(sections must name a "source" resource string))]}
    end
  end

  defp section_label(%{"label" => label}, path), do: convert_name(:label, label, path)
  defp section_label(_entry, _path), do: {:ok, nil}

  # --- queries ----------------------------------------------------------------

  @query_keys %{
    "name" => {:name, :own_name},
    "search_fields" => :search_fields,
    "sortable" => :sortable,
    "filters" => :filters,
    "hidden_filters" => :hidden_filters,
    "range_filters" => :range_filters,
    "default_sort" => :default_sort,
    "default_preset" => :default_preset,
    "preset_picker" => :preset_picker,
    "apply_on_change" => :apply_on_change,
    "page_size" => {:page_size, {:integer, 1..100}},
    "max_page_size" => {:max_page_size, {:integer, 1..100}}
  }

  defp parse_query(entry, path) when is_map(entry) do
    query_def = entity_def(:query)
    [preset_def] = query_def.entities[:presets]

    with {:ok, opts} <- convert_options(entry, @query_keys, ["presets"], path),
         {:ok, presets} <- parse_presets(Map.get(entry, "presets"), preset_def, path) do
      build_entity(:query, query_def, opts, [presets: presets], path)
    end
  end

  defp parse_query(_entry, path),
    do: {:error, [Error.new(path, "each query must be a JSON object")]}

  @preset_keys %{
    "name" => {:name, :own_name},
    "filter" => :filter,
    "read_action" => :read_action,
    "calendar_anchor" => {:calendar_anchor, {:integer, -366..366}}
  }

  defp parse_presets(nil, _def, _path), do: {:ok, []}

  defp parse_presets(entries, preset_def, path) when is_list(entries) do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {entry, index}, {:ok, acc} ->
      preset_path = "#{path}.presets[#{index}]"

      result =
        with true <- is_map(entry) || {:error, [Error.new(preset_path, "must be a JSON object")]},
             {:ok, opts} <- convert_options(entry, @preset_keys, [], preset_path) do
          build_entity(:preset, preset_def, opts, [], preset_path)
        end

      case result do
        {:ok, preset} -> {:cont, {:ok, acc ++ [preset]}}
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp parse_presets(_entries, _def, path),
    do: {:error, [Error.new("#{path}.presets", "presets must be an array")]}

  # --- fields -------------------------------------------------------------------

  @field_keys %{
    "name" => :name,
    "label" => :label,
    "widget" => :widget,
    "format" => :format,
    "order" => :order,
    "hidden" => :hidden,
    "source" => :source,
    "relationship" => :relationship,
    "option_label" => :option_label,
    "option_value" => :option_value,
    "option_sort" => :option_sort,
    "option_limit" => {:option_limit, {:integer, 1..500}},
    "option_search" => :option_search,
    "link" => :link,
    "links" => :links,
    "link_label" => :link_label,
    "link_url" => :link_url,
    "download" => :download,
    "pairs" => :pairs,
    "steps" => :steps,
    "review" => :review,
    "receipt" => {:receipt, :receipt},
    "mark" => {:mark, :mark},
    "evidence" => {:evidence, :evidence},
    "assurance" => {:assurance, :assurance},
    "disagreement" => {:disagreement, :disagreement},
    "field_action" => :field_action,
    "field_action_visible" => :field_action_visible,
    "note" => :note,
    "help" => :help,
    "max_length" => {:max_length, {:integer, 1..100_000}},
    "hide_label" => :hide_label,
    "required" => :required,
    "default_from" => :default_from,
    "empty_text" => :empty_text,
    "badge_text" => :badge_text,
    "badge_tones" => :badge_tones,
    "badge_help" => :badge_help
  }

  defp parse_field(entry, path) when is_map(entry) do
    with {:ok, opts} <- convert_options(entry, @field_keys, [], path),
         :ok <- own_mark(opts, opts[:name], path),
         :ok <- check_vocabulary(opts, :widget, @widgets, path),
         :ok <- check_vocabulary(opts, :format, @formats, path) do
      build_entity(:field, entity_def(:field), opts, [], path)
    end
  end

  defp parse_field(_entry, path),
    do: {:error, [Error.new(path, "each field must be a JSON object")]}

  # A spec says which of the record's values it shows. What mark a value has is
  # the record's to say, so a spec can neither choose one nor show a value under
  # the mark, or the evidence, of another.
  # `options` is what the entry calls each, where that is not its own name.
  defp own_mark(opts, field, path, options \\ []) do
    foreign =
      for option <- @own,
          key = Keyword.get(options, option, option),
          {:calc, name} <- [opts[key]],
          to_string(name) != "#{field}_#{option}" do
        Error.new(
          "#{path}.#{key}",
          "a spec can only show the value's own #{option}, from #{field}_#{option}"
        )
      end

    if foreign == [], do: :ok, else: {:error, foreign}
  end

  defp check_vocabulary(opts, key, supported, path) do
    case Keyword.get(opts, key) do
      nil ->
        :ok

      value ->
        if to_string(value) in supported do
          :ok
        else
          {:error,
           [
             Error.new(
               "#{path}.#{key}",
               "#{key} #{inspect(to_string(value))} is not supported — " <>
                 "use one of: #{Enum.join(supported, ", ")}"
             )
           ]}
        end
    end
  end

  # --- actions --------------------------------------------------------------------

  @action_keys %{
    "name" => :name,
    "label" => :label,
    "refreshes" => :refreshes,
    "prompt_fields" => :prompt_fields,
    "prompt_title" => :prompt_title,
    "visible_when" => :visible_when
  }

  # `icon` is an icon name (text), not a field: it skips the name
  # conversion other `icon` options take. `optimistic` is cast separately.
  @action_nested ~w(via icon optimistic on_failure)

  defp parse_action(entry, path, via_allowlist) when is_map(entry) do
    optimistic_path = if is_list(path), do: path ++ ["optimistic"], else: "#{path}.optimistic"

    # `on_failure` is a spec-schema word cast here; `optimistic` too.
    with {:ok, opts} <- convert_options(entry, @action_keys, @action_nested, path),
         {:ok, via} <- via_spec(Map.get(entry, "via"), path, via_allowlist),
         {:ok, optimistic} <- optimistic_opts(Map.get(entry, "optimistic"), optimistic_path) do
      opts = if via, do: opts ++ [{:via, via}], else: opts
      opts = if Map.has_key?(entry, "icon"), do: opts ++ [{:icon, entry["icon"]}], else: opts
      opts = Keyword.merge(opts, optimistic ++ on_failure_opts(entry))

      build_entity(:action, entity_def(:action), opts, [], path)
    end
  end

  defp parse_action(_entry, path, _via_allowlist),
    do: {:error, [Error.new(path, "each action must be a JSON object")]}

  # `on_failure`: "restore", the only story an overlay tells.
  defp on_failure_opts(entry) do
    case Map.get(entry, "on_failure") do
      nil -> []
      "restore" -> [on_failure: :restore]
    end
  end

  # "optimistic": "remove" or {"set": <field>, "from": <prompt field>} —
  # the shape the spec schema declares, cast to the DSL's tuple.
  defp optimistic_opts(nil, _path), do: {:ok, []}

  defp optimistic_opts("remove", _path), do: {:ok, [optimistic: :remove]}

  defp optimistic_opts(%{"set" => field, "from" => prompt}, optimistic_path)
       when is_binary(field) and is_binary(prompt) do
    with {:ok, field} <- existing_atom(field, optimistic_path, "field"),
         {:ok, prompt} <- existing_atom(prompt, optimistic_path, "prompt field") do
      {:ok, [optimistic: {:set, field, from: prompt}]}
    end
  end

  defp optimistic_opts(other, path),
    do:
      {:error,
       [
         Error.new(
           path,
           "expected \"remove\" or {\"set\": <field>, \"from\": <prompt field>}, got: #{inspect(other)}"
         )
       ]}

  @via_regex ~r|\A(?<module>[A-Z][A-Za-z0-9_.]*)\.(?<function>[a-zA-Z_][a-zA-Z0-9_?!]*)/(?<arity>\d{1,3})\z|

  # The spec shape of a `via` delegation: {"mfa": "Mod.fun/arity", "args":
  # [...]}. The arity is the delegate's full arity — the handler applies
  # `fun` with the dispatch context prepended to `args`, so arity must be
  # 1 + length(args).
  #
  # A delegate runs host code, so the modules a spec may call are host
  # configuration: the module is looked up by its name among them, and the
  # function among those the module exports. Neither is made from the spec.
  defp via_spec(nil, _path, _allowed), do: {:ok, nil}

  defp via_spec(entry, path, allowed) when is_map(entry) do
    via_path = "#{path}.via"

    with :ok <- known_keys(entry, ~w(mfa args), via_path),
         {:ok, {module, function, arity}} <- via_mfa(entry["mfa"], via_path),
         {:ok, module} <- via_module(module, allowed, via_path),
         {:ok, args} <- via_args(entry, arity, via_path),
         {:ok, function} <- via_function(module, function, arity, via_path) do
      {:ok, {module, function, args}}
    end
  end

  defp via_spec(_entry, path, _allowed) do
    {:error,
     [
       Error.new(
         "#{path}.via",
         ~s(via must be an object with an "mfa" string like "Mod.fun/arity" and optional "args")
       )
     ]}
  end

  # Splits a "Mod.fun/arity" string into its parts, as text (the promoter
  # reuses this to emit the DSL's tuple literal).
  @doc false
  @spec split_mfa_string(String.t()) :: {:ok, {String.t(), String.t(), non_neg_integer}} | :error
  def split_mfa_string(mfa) when is_binary(mfa) do
    case Regex.named_captures(@via_regex, mfa) do
      %{"module" => module, "function" => function, "arity" => arity} ->
        {:ok, {module, function, String.to_integer(arity)}}

      nil ->
        :error
    end
  end

  def split_mfa_string(_mfa), do: :error

  defp via_mfa(mfa, via_path) do
    with :error <- split_mfa_string(mfa) do
      {:error,
       [
         Error.new(
           "#{via_path}.mfa",
           "via #{inspect(mfa)} is not a valid \"Mod.fun/arity\" string — the delegate is " <>
             "called with the dispatch context prepended to \"args\""
         )
       ]}
    end
  end

  defp via_module(name, allowed, via_path) do
    case Enum.find(allowed, &(inspect(&1) == name)) do
      nil ->
        {:error,
         [
           Error.new(
             via_path,
             "module #{name} is not in the resolve's :via_allowlist — " <>
               "via delegates run host code, so the callable modules are host configuration"
           )
         ]}

      module ->
        {:ok, module}
    end
  end

  defp via_args(entry, arity, via_path) do
    args = Map.get(entry, "args", [])

    cond do
      not is_list(args) ->
        {:error, [Error.new("#{via_path}.args", "via args must be an array")]}

      arity < 1 ->
        {:error,
         [
           Error.new(
             "#{via_path}.mfa",
             "via arity must be at least 1 — the delegate receives the dispatch context"
           )
         ]}

      length(args) != arity - 1 ->
        {:error,
         [
           Error.new(
             "#{via_path}.args",
             "via declares arity #{arity} with #{length(args)} args — arity must be " <>
               "1 + length(args) (the dispatch context is prepended)"
           )
         ]}

      true ->
        {:ok, args}
    end
  end

  defp via_function(module, name, arity, via_path) do
    if Code.ensure_loaded?(module) do
      exported =
        for {function, ^arity} <- module.module_info(:exports),
            Atom.to_string(function) == name,
            do: function

      case exported do
        [function] ->
          {:ok, function}

        [] ->
          {:error,
           [
             Error.new(
               "#{via_path}.mfa",
               "#{inspect(module)}.#{name}/#{arity} is not exported — the handler applies " <>
                 "the delegate with the dispatch context prepended to its args"
             )
           ]}
      end
    else
      {:error,
       [
         Error.new(
           "#{via_path}.mfa",
           "module #{inspect(module)} is not loaded — via delegates must already exist " <>
             "in the host runtime"
         )
       ]}
    end
  end

  # --- contexts -------------------------------------------------------------------

  @context_keys %{
    "name" => {:name, :own_name},
    "label" => :label,
    "option_label" => :option_label,
    "option_value" => :option_value,
    "option_sort" => :option_sort,
    "option_limit" => {:option_limit, {:integer, 1..500}},
    "option_search" => :option_search,
    "depends_on" => :depends_on,
    "depends_on_path" => :depends_on_path,
    "auto_select_single" => :auto_select_single,
    "picker" => :picker
  }

  defp parse_context(entry, path, allowlist) when is_map(entry) do
    with {:ok, resource} <- context_resource(entry, path, allowlist),
         {:ok, opts} <- convert_options(Map.delete(entry, "resource"), @context_keys, [], path) do
      build_entity(:context, entity_def(:context), [{:resource, resource} | opts], [], path)
    end
  end

  defp parse_context(_entry, path, _allowlist),
    do: {:error, [Error.new(path, "each context must be a JSON object")]}

  defp context_resource(entry, path, allowlist) do
    case Map.fetch(entry, "resource") do
      {:ok, name} when is_binary(name) ->
        case Map.fetch(allowlist, name) do
          {:ok, resource} ->
            {:ok, resource}

          :error ->
            {:error,
             [
               Error.new(
                 "#{path}.resource",
                 "resource #{inspect(name)} is not available to dynamic surfaces — " <>
                   "use one of: #{Enum.join(Map.keys(allowlist), ", ")}"
               )
             ]}
        end

      _missing_or_not_binary ->
        {:error, [Error.new("#{path}.resource", ~s(each context must name a "resource" string))]}
    end
  end

  # --- generic option conversion ---------------------------------------------------

  # Converts a spec entry's JSON options into the keyword list
  # `Spark.Dsl.Entity.build` expects, using the entity's own Spark schema
  # to pick the target shape per key. Unknown keys are rejected with the
  # supported vocabulary.
  defp convert_options(entry, key_mapping, nested_keys, path) do
    with :ok <- known_keys(entry, Map.keys(key_mapping) ++ nested_keys, path) do
      {converted, refused} =
        entry
        |> Map.drop(nested_keys)
        |> Enum.map(fn {key, value} -> convert_entry_option(key_mapping[key], value, path) end)
        |> Enum.split_with(&match?({:ok, _option}, &1))

      if refused == [],
        do: {:ok, Enum.map(converted, &elem(&1, 1))},
        else: {:error, Enum.flat_map(refused, &elem(&1, 1))}
    end
  end

  # Every key that is not one of `keys`, so that one round trip corrects them all.
  defp known_keys(entry, keys, path) do
    case entry |> Map.keys() |> Enum.sort() |> Enum.reject(&(&1 in keys)) do
      [] -> :ok
      unknown -> {:error, Enum.map(unknown, &unknown_key(&1, keys, path))}
    end
  end

  defp unknown_key(key, keys, path) do
    why =
      case @host_keys do
        %{^key => why} -> why
        _not_the_hosts -> "supported keys: " <> Enum.join(keys, ", ")
      end

    Error.new("#{path}.#{key}", "unknown key #{inspect(key)} — #{why}")
  end

  # A mapping names the DSL option, whose shape `option_shape/1` knows, or gives both.
  defp convert_entry_option({option, shape}, value, path) do
    with {:ok, converted} <- convert_shaped(shape, option, value, path),
         do: {:ok, {option, converted}}
  end

  defp convert_entry_option(option, value, path),
    do: convert_entry_option({option, option_shape(option)}, value, path)

  # Option-shaped conversions. Anything not special-cased passes through for
  # Spark's schema validation to type-check.
  defp convert_shaped({:integer, first..last//_}, option, value, path) do
    if is_integer(value) and value in first..last,
      do: {:ok, value},
      else:
        {:error,
         [Error.new("#{path}.#{option}", "must be a whole number from #{first} to #{last}")]}
  end

  # {"unit": "hours", "count": 24}
  defp convert_shaped(:window, option, value, path) when is_map(value) do
    path = "#{path}.#{option}"

    with :ok <- known_keys(value, ~w(unit count), path),
         {:ok, unit} <- convert_enum(:unit, value["unit"], @window_units, path),
         {:ok, count} <-
           convert_shaped({:integer, 1..@max_window_count}, :count, value["count"], path),
         do: {:ok, {unit, count}}
  end

  # `true`, or {"calc": "<field>"} for an address under another name.
  defp convert_shaped(:receipt, _option, true, _path), do: {:ok, true}

  defp convert_shaped(:receipt, option, value, path) when is_map(value) do
    path = "#{path}.#{option}"

    with :ok <- known_keys(value, ~w(calc), path),
         {:ok, name} <- convert_name(:calc, value["calc"], path),
         do: {:ok, {:calc, name}}
  end

  defp convert_shaped(:address, option, value, path) when is_map(value),
    do: convert_shaped(:receipt, option, value, path)

  # {"calc": "<field>_mark"}; see own_mark/4.
  defp convert_shaped(shape, option, value, path)
       when shape in @own and is_map(value),
       do: convert_shaped(:receipt, option, value, path)

  defp convert_shaped(shape, option, value, path)
       when shape in [:window, :receipt, :address | @own] do
    expected =
      case shape do
        :window -> ~s({"unit": "hours", "count": 24})
        :receipt -> ~s(true, or {"calc": "<field>"})
        :address -> ~s({"calc": "<field>"}, the field that holds the address)
        own -> ~s({"calc": "<field>_#{own}"}, the #{own} that the record gives this value)
      end

    {:error, [Error.new("#{path}.#{option}", "must be #{expected}, got: #{inspect(value)}")]}
  end

  defp convert_shaped(:site_link, option, value, path) when is_map(value) do
    path = "#{path}.#{option}"

    with :ok <- known_keys(value, ~w(href label), path),
         {:ok, href} <- site_address(value["href"], "#{path}.href"),
         {:ok, label} <- convert_string(:label, value["label"], path),
         do: {:ok, [href: href, label: label]}
  end

  defp convert_shaped(:site_link, option, _value, path),
    do: {:error, [Error.new("#{path}.#{option}", "must have an href and a label, both strings")]}

  # What a spec calls a part of its own.
  defp convert_shaped(:own_name, option, value, path) do
    if predicate?(value),
      do:
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{inspect(value)} is not a valid name here: only a field or an action of the " <>
               "resource has a name that ends in \"?\""
           )
         ]},
      else: convert_name(option, value, path)
  end

  defp convert_shaped(:name, option, value, path), do: convert_name(option, value, path)
  defp convert_shaped(:name_list, option, value, path), do: convert_name_list(option, value, path)
  defp convert_shaped(:link, _option, value, path), do: convert_link(value, path)

  defp convert_shaped(:search_fields, _option, value, path),
    do: convert_search_fields(value, path)

  defp convert_shaped(:default_sort, _option, value, path), do: convert_default_sort(value, path)

  defp convert_shaped({:enum, values}, option, value, path),
    do: convert_enum(option, value, values, path)

  defp convert_shaped({:enum_list, values}, option, list, path) when is_list(list) do
    Enum.reduce_while(list, {:ok, []}, fn value, {:ok, acc} ->
      case convert_enum(option, value, values, path) do
        {:ok, atom} -> {:cont, {:ok, acc ++ [atom]}}
        error -> {:halt, error}
      end
    end)
  end

  defp convert_shaped({:enum_list, _values}, option, _value, path),
    do: {:error, [Error.new("#{path}.#{option}", "#{option} must be an array")]}

  defp convert_shaped({:enum_keyword, values}, option, value, path),
    do: convert_keyword(option, value, path, &convert_enum(option, &1, values, path))

  defp convert_shaped(:icon_tone_keyword, option, value, path),
    do: convert_keyword(option, value, path, &convert_tone(&1, "#{path}.#{option}"))

  defp convert_shaped(:existing_name, option, value, path),
    do: convert_existing_name(option, value, path)

  defp convert_shaped(:raw, _option, value, _path), do: {:ok, value}
  defp convert_shaped(:words, option, value, path), do: words(value, "#{path}.#{option}")

  defp convert_shaped(:value_list, option, value, path),
    do: convert_value_list(option, value, path)

  defp convert_shaped(:label_keyword, option, value, path),
    do: convert_value_keyword(option, value, path, &convert_label(option, &1, path))

  defp convert_shaped(:value_tone_keyword, option, value, path),
    do: convert_value_keyword(option, value, path, &convert_tone(&1, "#{path}.#{option}"))

  defp convert_shaped(:variant_keyword, option, value, path),
    do:
      convert_value_keyword(
        option,
        value,
        path,
        &convert_enum(option, &1, @button_variants, path)
      )

  defp convert_shaped(keyword_shape, option, value, path),
    do: convert_keyword(option, value, path, keyword_value(keyword_shape, option, path))

  # The per-value conversion of a keyword-shaped (JSON object) option.
  defp keyword_value(:name_keyword, option, path), do: &convert_name(option, &1, path)
  defp keyword_value(:raw_keyword, _option, _path), do: &{:ok, &1}
  defp keyword_value(:string_keyword, option, path), do: &convert_string(option, &1, path)
  defp keyword_value(:tone_keyword, _option, path), do: &convert_tone(&1, path)

  defp option_shape(option)
       when option in [
              :name,
              :read_action,
              :create_action,
              :update_action,
              :query,
              :select_context,
              :context,
              :widget,
              :format,
              :relationship,
              :option_label,
              :option_value,
              :option_sort,
              :title,
              :badge,
              :depends_on,
              :default_preset,
              :subtitle,
              :icon,
              :more,
              :detail,
              :detail_date,
              :detail_value,
              :label_from,
              :value,
              :sort,
              :links,
              :link_label,
              :link_url,
              :review,
              :field_action,
              :field_action_visible,
              :default_from,
              :group_by,
              :group_subtitle,
              :section_note,
              :leading,
              :footer_note
            ],
       do: :name

  defp option_shape(option)
       when option in [
              :fields,
              :row_actions,
              :require_context,
              :option_search,
              :source,
              :sortable,
              :filters,
              :hidden_filters,
              :range_filters,
              :refreshes,
              :prompt_fields,
              :meta,
              :trailing,
              :expand,
              :depends_on_path
            ],
       do: :name_list

  defp option_shape(:context_filter), do: :name_keyword
  defp option_shape(option) when option in [:visible_when, :filter], do: :raw_keyword

  defp option_shape(option) when option in [:badge_text, :badge_help],
    do: :string_keyword

  defp option_shape(option) when option in [:icon_labels, :detail_text], do: :string_keyword

  defp option_shape(option) when option in [:icon_names, :detail_icon_names],
    do: {:enum_keyword, @cell_icons}

  defp option_shape(option) when option in [:icon_tones, :detail_icon_tones],
    do: :icon_tone_keyword

  defp option_shape(:badge_tones), do: :tone_keyword
  defp option_shape(:link), do: :link
  defp option_shape(:search_fields), do: :search_fields
  defp option_shape(:default_sort), do: :default_sort
  defp option_shape(:display), do: {:enum, @displays}
  defp option_shape(:granularity), do: {:enum, @granularities}
  defp option_shape(:granularities), do: {:enum_list, @granularities}

  defp option_shape(option)
       when option in [
              :date_field,
              :end_date_field,
              :scope_by,
              :swimlanes_by,
              :row_field,
              :column_field,
              :cell_field
            ],
       do: :existing_name

  defp option_shape(option) when option in [:values, :swimlane_values], do: :value_list
  defp option_shape(option) when option in [:labels, :swimlane_labels], do: :label_keyword
  defp option_shape(:variants), do: :variant_keyword
  defp option_shape(:variant), do: {:enum, @button_variants}
  defp option_shape(:swimlane_tones), do: :value_tone_keyword

  defp option_shape(option)
       when option in [
              :label,
              :section,
              :heading,
              :description,
              :expand_label,
              :prompt_title,
              :note,
              :empty_text
            ],
       do: :words

  defp option_shape(_option), do: :raw

  defp convert_enum(option, value, values, path) do
    case is_binary(value) && Map.fetch(values, value) do
      {:ok, atom} ->
        {:ok, atom}

      _unknown ->
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{option} must be one of: #{values |> Map.keys() |> Enum.sort() |> Enum.join(", ")}"
           )
         ]}
    end
  end

  # A calendar date field names an attribute of the resource, and every
  # attribute name is already an atom: an existing-atom lookup only (an
  # unknown name cannot be an attribute). The shared calendar rules then
  # check the attribute's type.
  defp convert_existing_name(option, value, path) do
    with true <- plain_name?(value) or predicate?(value),
         {:ok, atom} <- existing_atom(value) do
      {:ok, atom}
    else
      _unknown ->
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{option} #{inspect(value)} is not an attribute of the resource — name one of " <>
               existing_name_hint(option)
           )
         ]}
    end
  end

  defp existing_name_hint(option) when option in [:date_field, :end_date_field],
    do: "its date or datetime attributes"

  defp existing_name_hint(option) when option in [:row_field, :column_field, :cell_field],
    do: "its public attributes"

  defp existing_name_hint(_option),
    do: "its enumerated attributes (an Ash.Type.Enum or a one_of constraint)"

  defp existing_atom(value) do
    {:ok, String.to_existing_atom(value)}
  rescue
    ArgumentError -> :error
  end

  # Words that are values in Elixir: a part of that name would be a part without one.
  @reserved ~w(nil true false)

  defp convert_name(option, value, path) when value in @reserved,
    do: {:error, [Error.new("#{path}.#{option}", "#{inspect(value)} is not a valid name")]}

  defp convert_name(option, value, path), do: convert_key(option, value, path)

  # A key of a JSON object, which may be one of those words ("true": "Yes").
  defp convert_key(option, value, path) do
    cond do
      plain_name?(value) ->
        name_atom(option, value, path)

      predicate?(value) ->
        predicate_atom(option, value, path)

      true ->
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{inspect(value)} is not a valid name: names are strings of letters, " <>
               "digits and underscores, starting with a letter (at most " <>
               "#{@max_name_bytes} bytes), with a \"?\" at the end where the name of a " <>
               "field or an action has one"
           )
         ]}
    end
  end

  defp plain_name?(value),
    do: is_binary(value) and byte_size(value) <= @max_name_bytes and value =~ @name_regex

  defp predicate?(value),
    do: is_binary(value) and byte_size(value) <= @max_name_bytes and value =~ @predicate_regex

  # A field's name is an atom since its resource was compiled, so one that is no atom is no
  # field. One that is an atom of something else is refused by the shared verifiers.
  defp predicate_atom(option, value, path) do
    with :error <- existing_atom(value) do
      {:error,
       [
         Error.new(
           "#{path}.#{option}",
           "#{inspect(value)} is not the name of a field or an action of the resource"
         )
       ]}
    end
  end

  # See the moduledoc. Atoms are never reclaimed and a node that runs out of them stops,
  # so names nobody has used are taken only while there is ample room.
  # sobelow_skip ["DOS.StringToAtom"]
  defp name_atom(option, value, path) do
    case existing_atom(value) do
      {:ok, name} ->
        {:ok, name}

      :error ->
        if room_for_names?(),
          do: {:ok, String.to_atom(value)},
          else:
            {:error,
             [
               Error.new(
                 "#{path}.#{option}",
                 "#{inspect(value)} is a new name, and this server takes no more of them"
               )
             ]}
    end
  end

  defp room_for_names?,
    do: :erlang.system_info(:atom_count) * 2 < :erlang.system_info(:atom_limit)

  defp convert_name_list(option, values, path)
       when is_list(values) and length(values) > @max_list_entries do
    {:error, [Error.new("#{path}.#{option}", "at most #{@max_list_entries} entries")]}
  end

  defp convert_name_list(option, values, path) when is_list(values) do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, acc} ->
      case convert_name(option, value, path) do
        {:ok, name} -> {:cont, {:ok, acc ++ [name]}}
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp convert_name_list(option, _values, path),
    do: {:error, [Error.new("#{path}.#{option}", "#{option} must be an array of names")]}

  defp convert_keyword(option, object, path, convert_value) when is_map(object) do
    object
    |> Enum.sort()
    |> Enum.reduce_while({:ok, []}, fn {key, value}, {:ok, acc} ->
      with {:ok, name} <- convert_key(option, to_string(key), path),
           {:ok, converted} <- convert_value.(value) do
        {:cont, {:ok, acc ++ [{name, converted}]}}
      else
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp convert_keyword(option, _object, path, _convert_value) do
    {:error,
     [Error.new("#{path}.#{option}", "#{option} must be a JSON object of key/value pairs")]}
  end

  # Enumerated values (a board's `values` / `swimlane_values`) become the
  # existing atom of the same name when there is one (atom enumerations, as
  # the DSL declares them) and stay strings otherwise: the board matches
  # them against the attribute's enumeration by string form, so no atom is
  # created from them.
  defp convert_value_list(option, values, path)
       when is_list(values) and length(values) <= @max_list_entries do
    if Enum.all?(values, &(is_binary(&1) and byte_size(&1) in 1..@max_name_bytes)) do
      {:ok, Enum.map(values, &enumerated_value/1)}
    else
      value_list_error(option, path)
    end
  end

  defp convert_value_list(option, _values, path), do: value_list_error(option, path)

  defp enumerated_value(value) do
    case existing_atom(value) do
      {:ok, atom} -> atom
      :error -> value
    end
  end

  defp value_list_error(option, path) do
    {:error,
     [
       Error.new(
         "#{path}.#{option}",
         "#{option} must be an array of at most #{@max_list_entries} value strings " <>
           "(each at most #{@max_name_bytes} bytes)"
       )
     ]}
  end

  # Keyword options keyed by an enumerated value (`labels`, `swimlane_tones`,
  # ...): the keys are looked up as existing atoms (an enumerated value that
  # is an atom already exists), never created; the shared verifier then
  # checks they are values of the attribute.
  defp convert_value_keyword(option, object, path, convert_value)
       when is_map(object) and map_size(object) <= @max_list_entries do
    object
    |> Enum.sort()
    |> Enum.reduce_while({:ok, []}, fn {key, value}, {:ok, acc} ->
      with {:ok, name} <- value_key(option, to_string(key), path),
           {:ok, converted} <- convert_value.(value) do
        {:cont, {:ok, acc ++ [{name, converted}]}}
      else
        {:error, errors} -> {:halt, {:error, errors}}
      end
    end)
  end

  defp convert_value_keyword(option, _object, path, _convert_value) do
    {:error,
     [
       Error.new(
         "#{path}.#{option}",
         "#{option} must be a JSON object of at most #{@max_list_entries} value/text pairs"
       )
     ]}
  end

  defp value_key(option, key, path) do
    case byte_size(key) <= @max_name_bytes && existing_atom(key) do
      {:ok, atom} ->
        {:ok, atom}

      _unknown ->
        {:error,
         [
           Error.new(
             "#{path}.#{option}",
             "#{option} key #{inspect(key)} is not one of the attribute's enumerated values"
           )
         ]}
    end
  end

  @max_label_length 60
  @label_regex ~r/^[\p{L}\p{N} .,:;'"!?()\/&+\-–]+\z/u

  # Lane and swimlane headings are plain text: letters, digits, spaces and
  # light punctuation, at most 60 characters. No markup characters, so a
  # composed heading can never be read as Markdown or HTML.
  defp convert_label(option, value, path) do
    if is_binary(value) and String.length(value) in 1..@max_label_length and
         Regex.match?(@label_regex, value) do
      {:ok, value}
    else
      {:error,
       [
         Error.new(
           "#{path}.#{option}",
           "#{option} values must be plain text of 1 to #{@max_label_length} characters " <>
             "(letters, digits, spaces and . , : ; ' \" ! ? ( ) / & + - only), got: " <>
             inspect(value)
         )
       ]}
    end
  end

  defp convert_tone(value, path) do
    path = if String.ends_with?(path, "_tones"), do: path, else: "#{path}.badge_tones"

    case Map.fetch(@tones, value) do
      {:ok, tone} ->
        {:ok, tone}

      :error ->
        {:error,
         [
           Error.new(
             path,
             "tone #{inspect(value)} is not supported — use one of: " <>
               Enum.join(Enum.sort(Map.keys(@tones)), ", ")
           )
         ]}
    end
  end

  # A field's `link`: a to-one relationship name ("owner"), or an explicit
  # {"surface": "<key>", "path": ["subject_id"]} for bare-id / polymorphic
  # references. The surface key stays a string (the DSL accepts either; it
  # is only ever handed to the LinkResolver as a string); path steps are
  # names like every other field reference.
  defp convert_link(value, path) when is_binary(value), do: convert_name(:link, value, path)

  defp convert_link(%{"surface" => surface, "path" => steps} = value, path)
       when is_binary(surface) and map_size(value) == 2 do
    cond do
      surface == "" or byte_size(surface) > @max_name_bytes ->
        link_error(path)

      not (is_list(steps) and steps != []) ->
        link_error(path)

      true ->
        case convert_name_list(:link, steps, path) do
          {:ok, names} -> {:ok, {surface, names}}
          {:error, errors} -> {:error, errors}
        end
    end
  end

  defp convert_link(_value, path), do: link_error(path)

  defp link_error(path) do
    {:error,
     [
       Error.new(
         "#{path}.link",
         ~s(link must be a relationship name, or {"surface": "<surface key>", "path": ) <>
           ~s(["<attribute>", ...]} for a bare-id reference \(a non-empty surface key of at ) <>
           "most #{@max_name_bytes} bytes and a non-empty name path)"
       )
     ]}
  end

  # A page of the same site. A browser reads "//", "/\\" and a tab or a line break
  # between two slashes as the start of another site's address.
  @site_address ~r/\A(?:[#?]|\/(?![\/\\]))[^\s\\\p{C}]*\z/u

  defp site_address(href, path) do
    if is_binary(href) and href =~ @site_address,
      do: {:ok, href},
      else: {:error, [Error.new(path, "must be an address on this site (/..., #... or ?...)")]}
  end

  defp convert_string(option, value, path) when is_binary(value),
    do: words(value, "#{path}.#{option}")

  defp convert_string(option, value, path),
    do: {:error, [Error.new("#{path}.#{option}", "#{inspect(value)} must be a string")]}

  # What Markdown reads as a link or a picture. A heading is drawn as Markdown, and the words
  # of a spec are not a way to send a reader to another site.
  @markdown_link ~r/\]\(|^\s{0,3}\[[^\]]+\]:|<[a-z][a-z0-9+.\-]*:/im

  @doc false
  # A spec's text, when it is words only. One that is no text is left to the DSL's schema.
  def words(value, path) do
    if is_binary(value) and not words?(value),
      do: {:error, [Error.new(path, "must be plain words, without a link or a picture")]},
      else: {:ok, value}
  end

  defp words?(value), do: is_binary(value) and not (value =~ @markdown_link)

  # search_fields entries are names or name paths (["author", "email"]).
  defp convert_search_fields(values, path) when is_list(values) do
    values
    |> Enum.reduce_while({:ok, []}, fn
      value, {:ok, acc} when is_list(value) ->
        case convert_name_list(:search_fields, value, path) do
          {:ok, names} -> {:cont, {:ok, acc ++ [names]}}
          {:error, errors} -> {:halt, {:error, errors}}
        end

      value, {:ok, acc} ->
        case convert_name(:search_fields, value, path) do
          {:ok, name} -> {:cont, {:ok, acc ++ [name]}}
          {:error, errors} -> {:halt, {:error, errors}}
        end
    end)
  end

  defp convert_search_fields(_values, path) do
    {:error,
     [
       Error.new(
         "#{path}.search_fields",
         "search_fields must be an array of names or name paths (e.g. " <>
           ~s(["subject", ["author", "email"]])
       )
     ]}
  end

  # default_sort entries are {"field": ..., "direction": "asc" | "desc"}.
  @directions %{"asc" => :asc, "desc" => :desc}

  defp convert_default_sort(values, path) when is_list(values) do
    values
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {entry, index}, {:ok, acc} ->
      case sort_entry(entry, "#{path}.default_sort", "#{path}.default_sort[#{index}]") do
        {:ok, sort} -> {:cont, {:ok, acc ++ [sort]}}
        error -> {:halt, error}
      end
    end)
  end

  defp convert_default_sort(_values, path),
    do: {:error, [Error.new("#{path}.default_sort", "default_sort must be an array")]}

  defp sort_entry(%{"field" => field} = entry, path, entry_path) do
    direction = Map.get(entry, "direction", "asc")

    with :ok <- known_keys(entry, ~w(field direction), entry_path),
         {:ok, name} <- convert_name(:field, field, entry_path) do
      case @directions do
        %{^direction => direction} ->
          {:ok, {name, direction}}

        _unknown ->
          {:error, [Error.new(path, ~s(direction #{inspect(direction)} must be "asc" or "desc"))]}
      end
    end
  end

  defp sort_entry(_entry, path, _entry_path) do
    {:error,
     [
       Error.new(
         path,
         ~s|default_sort entries must be objects like {"field": "inserted_at", | <>
           ~s|"direction": "desc"}|
       )
     ]}
  end

  # --- entity building --------------------------------------------------------------

  # Spark's Entity.build validates the converted options against the same
  # option schema the DSL macros use — dynamic specs get identical type
  # checking, one_of enforcement, required options, and defaults.
  defp build_entity(entity_name, entity_def, opts, nested_entities, path) do
    case Entity.build(entity_def, opts, nested_entities, nil, nil) do
      {:ok, entity} ->
        {:ok, entity}

      {:error, %ValidationError{key: key, message: message}} ->
        {:error, [Error.new("#{path}.#{key}", message)]}

      {:error, error} ->
        {:error, [Error.new(path, "invalid #{entity_name}: #{error_text(error)}")]}
    end
  end

  defp error_text(error) when is_binary(error), do: error
  defp error_text(error) when is_exception(error), do: Exception.message(error)
  defp error_text(error), do: inspect(error)

  defp entity_def(name) do
    [section] = AshA2ui.sections()
    Enum.find(section.entities, &(&1.name == name))
  end

  @doc false
  # The keys a spec may have, by the entity they are keys of: what the schema, the importer
  # and the promoter are held to.
  def vocabulary do
    %{
      spec: @top_level_keys,
      component: component_keys(),
      primary_action: Map.keys(@primary_action_keys),
      row_layout: Map.keys(@row_layout_keys),
      column: Map.keys(@column_keys),
      group: Map.keys(@group_keys),
      nested_form: Map.keys(@nested_form_keys),
      sections:
        Enum.uniq(
          ["source", "label" | Map.keys(@section_keys)] ++ Map.keys(@enumerated_section_keys)
        ),
      query: ["presets" | Map.keys(@query_keys)],
      preset: Map.keys(@preset_keys),
      field: Map.keys(@field_keys),
      action: Map.keys(@action_keys) ++ @action_nested,
      context: ["resource" | Map.keys(@context_keys)],
      layout: ["columns" | Map.keys(@layout_keys)],
      layout_column: Map.keys(@layout_column_keys),
      document_pane: Map.keys(@document_pane_keys),
      page_header: ~w(tags meta actions) ++ Map.keys(@page_header_keys),
      tag: Map.keys(@header_item_keys),
      meta: Map.keys(@header_item_keys),
      header_action: Map.keys(@header_action_keys)
    }
  end

  @doc false
  # The whole numbers a spec may give, by entity and key.
  def bounds do
    for {kind, mapping} <- [
          component: @component_keys,
          row_layout: @row_layout_keys,
          group: @group_keys,
          nested_form: @nested_form_keys,
          sections: Map.merge(@section_keys, @enumerated_section_keys),
          query: @query_keys,
          preset: @preset_keys,
          field: @field_keys,
          context: @context_keys,
          layout_column: @layout_column_keys
        ],
        into: %{} do
      {kind, for({key, {_option, {:integer, range}}} <- mapping, into: %{}, do: {key, range})}
    end
  end
end
