defmodule AshA2ui.Sections do
  @moduledoc """
  Target struct for the `sections` DSL entity (dynamic table sets) and the
  runtime expansion turning one sectioned `:table` template into one concrete
  table per section record.

  A `:table` component declaring a `sections` block is a **template**: at
  render (and action-handling) time, the section `source` resource is read
  (actor-scoped, authorized like any other read) and the template is replaced
  by one concrete table per returned record — each scoped by
  `scope_by == <section record's value attribute>` and headed by the section
  record's `label` attribute.

  Runtime table names follow `<template_key>_<sanitized value>` (every
  non-alphanumeric character of the section value becomes `_`), and each
  expanded table keeps the established multi-table data-model contract:
  records at `/records/<runtime name>`, query state at
  `/query/<runtime name>`, `"query"` actions targeting the runtime name via
  the `"component"` context key. A surface with a sectioned table is always
  a multi-table surface (even when the source yields zero or one section),
  so the scoped paths — and the `"component"` context keys baked into
  emitted controls — never change shape between renders.

  A `sections` block without a `source` enumerates its sections from the
  values of `scope_by` instead (an `Ash.Type.Enum`'s values or a `one_of`
  constraint, narrowed and ordered by `values`, headed per `labels`): no
  read is issued, and the runtime names, scoped paths and per-section
  filters are exactly those of a source-backed set. A `:table` with
  `display :board` renders such a set as side-by-side lanes (see
  `AshA2ui.Board`); with `swimlanes_by` it expands into one cell per
  (swimlane, lane), `<template_key>_<lane>__<swimlane>`, scoped by both
  attributes.

  With `from_rows? true`, a source-less set is a list grouped by its own
  rows: the sections are the distinct non-nil values of `scope_by` that the
  table's `read_action` returns as the actor, ascending, each counted at
  `/_lane_total_<runtime name>` (`AshA2ui.Board.counted?/1`). Values that
  sanitize alike keep distinct runtime names (`_2`, `_3`, ...).

  `refreshes` metadata may target the template key (`refreshes
  [:per_bucket]`): after expansion it covers every runtime table of the set.
  On a source-less set it may name sections instead
  (`refreshes board: [:open, :claimed]`): it covers those values' tables, in
  every swimlane.

  Expansion happens after `AshA2ui.ResolvedView.resolve/2` and before
  encoding/dispatch — `AshA2ui.Info.build_surface/2`,
  `AshA2ui.Info.build_data_model/2` and `AshA2ui.ActionHandler.handle/3` all
  call `expand/2`, so encoders and the handler only ever see concrete
  tables.
  """

  require Ash.Query

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.ReaderQuery
  alias AshA2ui.ResolvedView
  alias AshA2ui.World

  defstruct [
    :source,
    :scope_by,
    :label,
    :value,
    :read_action,
    :sort,
    :values,
    :swimlanes_by,
    :swimlane_values,
    :counts_source,
    labels: [],
    swimlane_labels: [],
    swimlane_tones: [],
    from_rows?: false,
    limit: 50,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          source: module | nil,
          scope_by: atom,
          label: atom | nil,
          value: atom | nil,
          read_action: atom | nil,
          sort: atom | nil,
          values: [atom | String.t()] | nil,
          labels: keyword,
          swimlanes_by: atom | nil,
          swimlane_values: [atom | String.t()] | nil,
          swimlane_labels: keyword,
          swimlane_tones: keyword(atom),
          counts_source: module | nil,
          from_rows?: boolean,
          limit: pos_integer
        }

  @doc """
  Expands every sectioned table of the resolved view into concrete per-section
  tables by reading the section `source` (with the given `:actor` /
  `:tenant` / `:authorize?` / `:domain` options). Views without sectioned
  tables are returned unchanged.

  Returns `{:error, error}` when a source read fails (e.g. a policy
  forbids it) — callers map it onto the usual error messages.
  """
  @spec expand(ResolvedView.t(), keyword) :: {:ok, ResolvedView.t()} | {:error, term}
  def expand(%ResolvedView{} = view, opts \\ []) do
    if Enum.any?(view.tables, &Map.get(&1, :sections)) do
      do_expand(view, fn table ->
        read_sections(table.sections, World.for_component(opts, table), view.l10n)
      end)
    else
      {:ok, view}
    end
  end

  @doc """
  Expands the view's sectioned tables without reading: a source-less set
  expands to its enumerated values, exactly as `expand/2` does, a
  source-backed set to no sections (its headings are record data), and a
  set grouped by its own rows (`from_rows? true`) to one group with no
  value, so the table's columns, actions and prompts are still walked (its
  headings are record data too, and are never translated). For tooling
  that walks a surface's shape without a data layer, such as
  `mix ash_a2ui.gettext.extract_metadata`.
  """
  @spec expand_static(ResolvedView.t()) :: ResolvedView.t()
  def expand_static(%ResolvedView{} = view) do
    {:ok, expanded} =
      do_expand(view, fn
        %{sections: %{source: nil} = config} -> read_sections(config, [], view.l10n)
        %{sections: %{source: :rows}} -> {:ok, [%{value: nil, label: nil}]}
        _source_backed -> {:ok, []}
      end)

    expanded
  end

  @doc """
  Same as `expand/2`, raising the Ash error class on a failed source read.
  """
  @spec expand!(ResolvedView.t(), keyword) :: ResolvedView.t()
  def expand!(view, opts \\ []) do
    case expand(view, opts) do
      {:ok, expanded} -> expanded
      {:error, error} -> raise Ash.Error.to_error_class(error)
    end
  end

  @doc """
  The runtime name of one expanded table: the template key plus the section
  value, with every non-alphanumeric run collapsed to `_`
  (`section_name(:per_bucket, "a3f4-9") == "per_bucket_a3f4_9"`).
  """
  @spec section_name(atom | String.t(), term) :: String.t()
  def section_name(template_key, value) do
    "#{template_key}_#{sanitize(value)}"
  end

  @doc """
  A section value in runtime-name form: its string form with every
  non-alphanumeric run collapsed to `_` (`sanitize("a3f4-9") == "a3f4_9"`).
  """
  @spec sanitize(term) :: String.t()
  def sanitize(value), do: String.replace(section_string(value), ~r/[^a-zA-Z0-9]+/, "_")

  defp do_expand(view, read) do
    view.tables
    |> Enum.reduce_while({:ok, []}, fn table, {:ok, acc} ->
      case table_replacement(table, read, view.l10n) do
        {:ok, replacement} -> {:cont, {:ok, acc ++ [replacement]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
    |> case do
      {:ok, replacements} -> {:ok, rebuild_view(view, replacements)}
      {:error, error} -> {:error, error}
    end
  end

  # One `{template_component, concrete_tables}` replacement pair per table:
  # sectionless tables map onto themselves, sectioned templates onto their
  # per-section expansion (failing over the source read's error).
  defp table_replacement(table, read, l10n) do
    case Map.get(table, :sections) do
      nil ->
        {:ok, {table.component, [table]}}

      config ->
        case read.(table) do
          {:ok, section_records} ->
            {:ok, {table.component, expand_table(table, config, section_records, l10n)}}

          {:error, error} ->
            {:error, error}
        end
    end
  end

  # One concrete table per section record — on a swimlaned board, one per
  # (swimlane, lane) cell, swimlane-major, scoped by both filters: runtime
  # name, scoped data-model paths, a copied component (its `as` carries the runtime name so encoder
  # component ids stay unique), and the `section` scope the reads AND on
  # (see AshA2ui.ContextRunner.table_scope/3).
  # `limit` caps the cells (each one a page read and a count): whole
  # swimlane rows past it are dropped, as trailing lanes are on a lane-only
  # board. The verifier rejects such a limit where it can resolve the
  # resource, so this only guards boards it could not check.
  defp expand_table(table, %{swimlanes: %{}} = config, lanes, l10n) do
    swimlanes =
      config.resource
      |> AshA2ui.Board.swimlanes(config.swimlanes, l10n)
      |> Enum.take(div(config.limit, max(length(lanes), 1)))

    plain_lanes = plain_labels(AshA2ui.Board.lanes(config.resource, config), l10n)

    plain_swimlanes =
      plain_labels(AshA2ui.Board.swimlanes(config.resource, config.swimlanes), l10n)

    for swimlane <- swimlanes, lane <- lanes do
      name = AshA2ui.Board.cell_name(table.name, lane.value, swimlane.value)
      label = section_string(lane.label)

      table
      |> Map.delete(:sections)
      |> Map.merge(%{
        name: name,
        component: %{table.component | as: name},
        records_path: "/records/#{name}",
        query_path: table.query && "/query/#{name}",
        export:
          section_export(
            table,
            "#{plain_lanes[lane.value] || label} #{plain_swimlanes[swimlane.value] || swimlane.label}"
          ),
        section:
          counted_section(config, %{
            value: lane.value,
            label: label,
            filter: {config.scope_by, lane.value},
            template: table.name,
            lane: section_name(table.name, lane.value),
            swimlane: %{
              value: swimlane.value,
              label: swimlane.label,
              tone: swimlane.tone,
              name: AshA2ui.Board.swimlane_name(table.name, swimlane.value),
              filter: {config.swimlanes.scope_by, swimlane.value}
            }
          })
      })
    end
  end

  defp expand_table(table, config, section_records, l10n) do
    plain_lanes =
      if config.source == nil,
        do: plain_labels(AshA2ui.Board.lanes(config.resource, config), l10n),
        else: %{}

    names = section_names(table.name, config, section_records)

    section_records
    |> Enum.zip(names)
    |> Enum.map(fn {record, name} ->
      value = Map.get(record, config.value)
      label = section_string(Map.get(record, config.label))

      table
      |> Map.delete(:sections)
      |> Map.merge(%{
        name: name,
        component: %{table.component | as: name},
        records_path: "/records/#{name}",
        query_path: table.query && "/query/#{name}",
        export: section_export(table, plain_lanes[value] || label),
        section:
          rows_section(config, %{
            value: value,
            label: label,
            filter: {config.scope_by, value},
            template: table.name
          })
      })
    end)
  end

  # The runtime name of each section. Groups over the table's own rows are
  # arbitrary values, so two may sanitize alike ("a-b" and "a b"): the later
  # ones get `_2`, `_3`, ... and no group's records overwrite another's.
  # Other sets keep `section_name/2` (their verifier rejects such clashes).
  defp section_names(template, %{source: :rows} = config, records) do
    {names, _taken} =
      Enum.map_reduce(records, %{}, fn record, taken ->
        base = section_name(template, Map.get(record, config.value))
        count = Map.get(taken, base, 0) + 1
        {if(count == 1, do: base, else: "#{base}_#{count}"), Map.put(taken, base, count)}
      end)

    names
  end

  defp section_names(template, config, records),
    do: Enum.map(records, &section_name(template, Map.get(&1, config.value)))

  # A group over the table's own rows is counted: its heading carries the
  # group's total, like a board lane's (`AshA2ui.Board.counted?/1`).
  defp rows_section(%{source: :rows}, section), do: Map.put(section, :rows?, true)
  defp rows_section(config, section), do: counted_section(config, section)

  # A board with a `counts_source` carries it on every cell (see
  # AshA2ui.Board.Counts).
  defp counted_section(%{counts_source: source}, section) when not is_nil(source),
    do: Map.put(section, :counts_source, source)

  defp counted_section(_config, section), do: section

  # Lane headings are translated for display, but a filename stays an
  # identifier: `%{value => untranslated heading}`, only when translating.
  defp plain_labels(_lanes, nil), do: %{}
  defp plain_labels(lanes, _l10n), do: Map.new(lanes, &{&1.value, section_string(&1.label)})

  # Each expanded table's export downloads its own section: the template's
  # declared filename gains a sanitized section-label suffix (or, when
  # defaulted, becomes "<label>.csv").
  defp section_export(%{export: nil}, _label), do: nil

  defp section_export(%{export: export, name: template_key}, label) do
    slug =
      label
      |> String.replace(~r/[^a-zA-Z0-9]+/, "_")
      |> String.trim("_")

    filename =
      if export.filename == "#{template_key}.csv" do
        "#{slug}.csv"
      else
        String.replace_suffix(export.filename, ".csv", "") <> "_#{slug}.csv"
      end

    %{export | filename: filename}
  end

  # Rebuilds the view around the expanded table set: `components` swaps each
  # template component for its per-section copies (preserving root order),
  # and `refreshes` targets naming a template key fan out to the runtime
  # names (nil — refresh everything — stays nil); a target naming sections
  # of a template covers those sections' tables.
  defp rebuild_view(view, replacements) do
    tables = Enum.flat_map(replacements, fn {_component, tables} -> tables end)
    by_component = Map.new(replacements)

    components =
      Enum.flat_map(view.components, fn component ->
        case Map.get(by_component, component) do
          nil -> [component]
          expanded -> Enum.map(expanded, & &1.component)
        end
      end)

    expanded_tables =
      for {component, expanded} <- replacements,
          component.name == :table,
          into: %{},
          do: {AshA2ui.Component.key(component), expanded}

    refreshes =
      Map.new(view.refreshes, fn
        {action, nil} ->
          {action, nil}

        {action, targets} ->
          {action, Enum.flat_map(targets, &target_names(&1, expanded_tables))}
      end)

    %{view | tables: tables, components: components, refreshes: refreshes}
  end

  defp target_names({template, values}, expanded_tables) do
    strings = Enum.map(values, &to_string/1)

    for %{section: section} = table <- Map.get(expanded_tables, template, []),
        section_string(section.value) in strings,
        do: table.name
  end

  defp target_names(template, expanded_tables) do
    case expanded_tables do
      %{^template => tables} -> Enum.map(tables, & &1.name)
      _not_expanded -> [template]
    end
  end

  # Source-less sections (boards): the lanes are the enumerated values of
  # `scope_by`, synthesized as `%{value, label}` records — no read.
  defp read_sections(%{source: nil} = config, _opts, l10n) do
    {:ok, config.resource |> AshA2ui.Board.lanes(config, l10n) |> Enum.take(config.limit)}
  end

  # Groups over the table's own rows (`from_rows? true`): the distinct
  # non-nil values of scope_by that the table's read returns, read as the
  # actor with the read's own preparations (its filters, its policies),
  # ascending, at most `limit` of them.
  defp read_sections(%{source: :rows} = config, opts, _l10n) do
    query =
      config.resource
      |> World.for_read(config.read_action, %{}, read_opts(config.resource, opts))
      |> Ash.Query.filter(not is_nil(^ReaderQuery.ref(config.scope_by)))
      |> Ash.Query.unset(:sort)
      |> Ash.Query.sort([{config.scope_by, :asc}])
      |> Ash.Query.select([config.scope_by])

    with {:ok, rows} <- distinct_rows(query, config) do
      groups =
        rows
        |> Enum.map(&Map.get(&1, config.scope_by))
        |> Enum.uniq()
        |> Enum.sort()
        |> Enum.take(config.limit)

      {:ok, Enum.map(groups, &%{value: &1, label: &1})}
    end
  end

  defp read_sections(config, opts, _l10n) do
    domain =
      ResourceInfo.domain(config.source) || opts[:domain] ||
        raise(ArgumentError, "no domain configured for #{inspect(config.source)}")

    # The opts go to `for_read/4` so the source action's preparations see
    # the actor and tenant (they run when the query is built).
    config.source
    |> World.for_read(
      config.read_action,
      %{},
      [
        domain: domain,
        actor: opts[:actor],
        tenant: opts[:tenant],
        authorize?: Keyword.get(opts, :authorize?, true)
      ] ++ AshA2ui.AsOf.read_opt(opts) ++ World.read_opt(opts)
    )
    |> ReaderQuery.sort([{config.sort, :asc}])
    |> Ash.Query.limit(config.limit)
    |> Ash.read()
  end

  # The data layer's DISTINCT where it has one; otherwise every row's value
  # is read and de-duplicated here.
  defp distinct_rows(query, config) do
    if Ash.DataLayer.data_layer_can?(config.resource, :distinct) do
      query
      |> Ash.Query.distinct([config.scope_by])
      |> Ash.Query.limit(config.limit)
      |> Ash.read()
    else
      Ash.read(query)
    end
  end

  defp read_opts(resource, opts) do
    [
      domain: ResourceInfo.domain(resource) || opts[:domain],
      actor: opts[:actor],
      tenant: opts[:tenant],
      authorize?: Keyword.get(opts, :authorize?, true)
    ] ++ AshA2ui.AsOf.read_opt(opts) ++ World.read_opt(opts)
  end

  defp section_string(%Date{} = date), do: Date.to_iso8601(date)
  defp section_string(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)
  defp section_string(%Decimal{} = decimal), do: Decimal.to_string(decimal)
  defp section_string(nil), do: ""
  defp section_string(value), do: to_string(value)
end
