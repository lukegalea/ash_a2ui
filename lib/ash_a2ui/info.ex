defmodule AshA2ui.Info do
  @moduledoc """
  Introspection for the `AshA2ui` extension, plus the public payload-building
  API.

  FROZEN CONTRACT — the signatures of `build_surface/2`, `build_data_model/2`,
  `resource!/1`, `components/1` and `fields/1` are the interface every parallel
  track codes against; do not change outside an integration commit.
  """

  use Spark.InfoGenerator, extension: AshA2ui, sections: [:a2ui]

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.Board.Counts
  alias AshA2ui.Masked
  alias AshA2ui.ReaderQuery
  alias AshA2ui.ReadErrors
  alias AshA2ui.ResolvedView
  alias AshA2ui.World
  alias Spark.Dsl.Extension

  @doc """
  The `component` entities declared in the `a2ui` section.
  """
  @spec components(module | Spark.Dsl.t()) :: [AshA2ui.Component.t()]
  def components(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Component))
  end

  @doc """
  The `field` entities declared in the `a2ui` section.
  """
  @spec fields(module | Spark.Dsl.t()) :: [AshA2ui.Field.t()]
  def fields(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Field))
  end

  @doc """
  The `argument` entities declared in the `a2ui` section.
  """
  @spec arguments(module | Spark.Dsl.t()) :: [AshA2ui.Argument.t()]
  def arguments(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Argument))
  end

  @doc """
  The `context` entities declared in the `a2ui` section.
  """
  @spec contexts(module | Spark.Dsl.t()) :: [AshA2ui.Context.t()]
  def contexts(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Context))
  end

  @doc """
  The `diagram` entities declared in the `a2ui` section, in order.
  """
  @spec diagrams(module | Spark.Dsl.t()) :: [AshA2ui.Diagram.t()]
  def diagrams(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Diagram))
  end

  @doc """
  The `query` entities declared in the `a2ui` section.
  """
  @spec queries(module | Spark.Dsl.t()) :: [AshA2ui.Query.t()]
  def queries(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Query))
  end

  @doc """
  The `action` entities (per-action refresh metadata) declared in the `a2ui`
  section.
  """
  @spec action_settings(module | Spark.Dsl.t()) :: [AshA2ui.Action.t()]
  def action_settings(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.filter(&is_struct(&1, AshA2ui.Action))
  end

  @doc "The `page_header` entity declared in the `a2ui` section, if any."
  @spec page_header(module | Spark.Dsl.t()) :: AshA2ui.PageHeader.t() | nil
  def page_header(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.PageHeader))
  end

  @doc "The `pinned_acts` entity declared in the `a2ui` section, if any (admin catalog 3.73)."
  @spec pinned_acts(module | Spark.Dsl.t()) :: AshA2ui.PinnedActs.t() | nil
  def pinned_acts(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.PinnedActs))
  end

  @doc "The `description` entity declared in the `a2ui` section, if any (admin catalog 3.34)."
  @spec description(module | Spark.Dsl.t()) :: AshA2ui.Description.t() | nil
  def description(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.Description))
  end

  @doc "The `section_nav` entity declared in the `a2ui` section, if any."
  @spec section_nav(module | Spark.Dsl.t()) :: AshA2ui.SectionNav.t() | nil
  def section_nav(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.SectionNav))
  end

  @doc "The `flow_progress` entity declared in the `a2ui` section, if any (admin catalog 3.23)."
  @spec flow_progress(module | Spark.Dsl.t()) :: AshA2ui.FlowProgress.t() | nil
  def flow_progress(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.FlowProgress))
  end

  @doc "The `step_bar` entity declared in the `a2ui` section, if any (admin catalog 3.37)."
  @spec step_bar(module | Spark.Dsl.t()) :: AshA2ui.StepBar.t() | nil
  def step_bar(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.StepBar))
  end

  @doc "The `save_bar` entity declared in the `a2ui` section, if any (admin catalog 3.11)."
  @spec save_bar(module | Spark.Dsl.t()) :: AshA2ui.SaveBar.t() | nil
  def save_bar(resource_or_ui_module) do
    resource_or_ui_module
    |> Extension.get_entities([:a2ui])
    |> Enum.find(&is_struct(&1, AshA2ui.SaveBar))
  end

  @doc """
  Resolves the Ash resource behind `resource_or_ui_module`: the module's
  `for_resource` option if set (standalone UI modules), otherwise the module
  itself (which must be an `Ash.Resource`).
  """
  @spec resource!(module | Spark.Dsl.t()) :: module
  def resource!(resource_or_ui_module) do
    case a2ui_for_resource(resource_or_ui_module) do
      {:ok, resource} ->
        resource

      :error ->
        if ResourceInfo.resource?(resource_or_ui_module) do
          resource_or_ui_module
        else
          raise ArgumentError,
                "#{inspect(resource_or_ui_module)} is not an Ash resource and has no " <>
                  "`for_resource` configured in its `a2ui` section"
        end
    end
  end

  @doc """
  Builds the A2UI agent-to-renderer messages for the surface: one inline
  `createSurface` carrying the component tree and the initial data model
  (see `AshA2ui.Encoder`).

  ## Options

    * `:actor` — the actor used to load records.
    * `:tenant` — the tenant used to load records.
    * `:authorize?` — whether to authorize the read. Defaults to `true`.
    * `:domain` — the Ash domain used for the read. Defaults to the
      resource's configured domain.
    * `:query_state` — a client `/query` state map to run the read with
      (validated against the query allowlist; invalid or missing state falls
      back to the query's declared defaults). Lets refreshes preserve the
      user's current search/filters/sort/page instead of resetting them.
    * `:context_state` — a client `/context` state map to load under
      (sanitized like any client input — see
      `AshA2ui.ContextRunner.selected/2`). Lets refreshes preserve the
      user's current context selections: dependent option lists stay
      filtered, `/detail/<context>` records re-fetch, and scoped tables
      keep their context filters (tables with an unmet `require_context`
      load no records).
    * `:tree_state` — what is open in the surface's `:tree` components, as
      `%{"<name>" => paths}`, the `open` of their last states (see
      `AshA2ui.Tree`). Without it only the entries at the top are read.
    * `:diff_state` — the last states of the surface's `:diff` components, as
      `%{"<name>" => state}`. With it a comparison that is another than when the
      reader opened it says so (see `AshA2ui.Diff`).
    * `:as_of` — a `DateTime` to read every table, option list, context
      and detail at (Ash temporal resources' `as_of`; see `AshA2ui.AsOf`).
      Temporal resources return the version valid at that instant; other
      resources only anchor `now()` to it. A surface built with `:as_of` is
      **view-only**: its row actions, bulk actions and action metadata are
      stripped before encoding (`view_only/1`), so a view of the past
      carries no control that would act on the present, and
      `AshA2ui.ActionHandler` refuses writes under `:as_of` as well. `nil`
      reads now.
    * `:world` — the world the surface shows, as `AshA2ui.World.open/1`
      returns it (`nil` is the live one). Every read of the surface goes
      through the world's provider, the surface says which world it is, and a
      refused world has no records. See `AshA2ui.World`.
    * `:link_buttons` — basic catalog only: `true` renders each to-one
      reference link (`link :relationship` / `link {surface, id_path}`)
      as a borderless `Button` dispatching the `"open_surface"` action
      (see the Relationships topic). Defaults to `false` (plain value
      Text): pass it only from a transport that navigates on an accepted
      `"open_surface"`. `AshA2ui.LiveRenderer` sets it when it has an
      `:open_surface` callback or an `:open_surface_url` template.
      Admin-catalog link columns and FieldDisplays render their links
      regardless; only its basic-component fallbacks follow this option.
    * `:catalog` — `:basic` or `:admin_v1`: the component catalog for this
      build, overriding `config :ash_a2ui, :catalog`. A transport serving a
      client that sent its A2UI client capabilities passes what
      `AshA2ui.Experience.catalog_for/1` returns for them, so a client
      without the admin catalog gets the basic composition and the basic
      `catalogId`. Pass the same value to `AshA2ui.ActionHandler.handle/3`
      for that surface's actions. Omitted, the configured catalog is used.
    * `:header` — `false` leaves the surface's own heading out, for a host
      page that already renders one (a second `<h1>` is a duplicate and an
      outline error). Basic catalog: the `surface_title` Text is not
      emitted. Admin catalog: the `entityPage` carries
      `headerVisible: false` (catalog 1.6) and the renderer skips its
      header. Defaults to `true` (the output is unchanged).
    * `:page` — the host page's values, a map (`%{back: "/orders?q=late"}`),
      written to `/page` as text for a `page_header`'s breadcrumb (`crumb
      ... page: :back`) to read. A transport passes the same map to
      `build_data_model/2` so refreshes keep it. Omitted, a surface with a
      page header carries an empty `/page`.
    * `:follow_logs` — `true` from a transport that subscribes to the topics
      of the surface's `:log_tail` components and sends what
      `AshA2ui.LogTail.follow/4` returns. Without it a log says that it is
      not live.
    * `:read_errors` — `:raise` (default) or `:show`. With `:show` a table whose read
      fails says that it could not be read, and the rest of the surface is built. See
      `AshA2ui.ReadErrors`.
    * `:locale` — the locale to translate the library's own strings and
      the host's labels into (`"fr"`). Always explicit: ash_a2ui never reads the ambient Gettext
      locale. Needed with `:gettext_backend`; passed to `:gettext_fn` as a
      third argument when given.
    * `:gettext_backend` — `{backend, domain}`, e.g.
      `{MyAppWeb.Gettext, "ash_a2ui"}`: translate through Gettext. `domain`
      is the library's domain; labels use `:metadata_domain`.
    * `:gettext_fn` — `{module, function}`: translate through
      `module.function(msgid, bindings, locale, meta)` when `function/4`
      is exported (`meta[:domain]` tells library strings from host
      labels), else `module.function(msgid, bindings)` (or `/3` with
      `:locale`). See `AshA2ui.L10n`.
    * `:metadata_domain` — the domain the host's display labels are looked
      up in, with either translator. Defaults to `"a2ui_metadata"`; the
      catalog is written by `mix ash_a2ui.gettext.extract_metadata`.
    * `:errors_domain` — the domain Ash's error messages are looked up in
      (`ActionHandler` feedback). Defaults to `"errors"`; see `AshA2ui.L10n`.

      Only display text is translated: declared and derived labels, titles,
      the library's chrome (buttons, pagination, empty states) and feedback
      templates. Ids, paths, enum and option values, action and field names
      and record data never are. Without a translator the output is
      unchanged. See `AshA2ui.L10n` and "Localizing ash_a2ui"
      (`documentation/topics/localization.md`).
  """
  @spec build_surface(module | Spark.Dsl.t(), keyword) :: [map]
  def build_surface(resource_or_ui_module, opts \\ []) do
    in_its_world(opts, &do_build_surface(resource_or_ui_module, &1))
  end

  # A provider that could not say how to read its world refuses the surface:
  # it is built again for the refused world, which reads nothing.
  defp in_its_world(opts, build) do
    build.(opts)
  rescue
    refused in World.Refused -> opts |> Keyword.put(:world, refused.world) |> build.()
  end

  defp do_build_surface(resource_or_ui_module, opts) do
    resolved_view =
      resource_or_ui_module
      |> ResolvedView.resolve(opts)
      |> AshA2ui.Sections.expand!(opts)
      |> view_only_when_pinned(opts)

    {records, opts} = load_and_put_state!(resolved_view, opts)

    AshA2ui.Encoder.encode_surface(resolved_view, records, opts)
  end

  @doc """
  Builds a data-only refresh: the `updateDataModel` message for the surface,
  used for PubSub-driven live refreshes.

  Takes the same options as `build_surface/2`.
  """
  @spec build_data_model(module | Spark.Dsl.t(), keyword) :: map
  def build_data_model(resource_or_ui_module, opts \\ []) do
    in_its_world(opts, &do_build_data_model(resource_or_ui_module, &1))
  end

  defp do_build_data_model(resource_or_ui_module, opts) do
    resolved_view =
      resource_or_ui_module
      |> ResolvedView.resolve(opts)
      |> AshA2ui.Sections.expand!(opts)
      |> view_only_when_pinned(opts)

    {records, opts} = load_and_put_state!(resolved_view, opts)

    AshA2ui.Encoder.encode_data_model(resolved_view, records, opts)
  end

  @doc """
  Validates externally carried context selections — `%{"<context>" =>
  "<record id>"}`, e.g. from a deep link's `?ctx[person]=<id>` — into the
  `/context` state map `build_surface/2`/`build_data_model/2` take as
  `:context_state`.

  Every id goes through the same **authorized** read (dependency filter
  included) and cascade as a client `"context_select"`, in declaration
  order, with the `opts`' `:actor`/`:tenant`/`:authorize?`/`:domain`.
  Unknown context names and ids the actor cannot read (or that fall outside
  the selected parent's scope) are dropped; labels are derived from the
  records. Surfaces without contexts return `%{}`.
  """
  @spec context_state_for(module | Spark.Dsl.t(), %{String.t() => String.t()}, keyword) ::
          %{String.t() => map}
  def context_state_for(resource_or_ui_module, ids, opts \\ []) do
    selected_state(resource_or_ui_module, ids, opts)
  rescue
    # Nothing is selected in a world that cannot be read; the surface built
    # for it says why.
    World.Refused -> %{}
  end

  defp selected_state(resource_or_ui_module, ids, opts) do
    view =
      ResolvedView.resolve(
        resource_or_ui_module,
        Keyword.take(opts, [:actor, :tenant, :domain, :authorize?, :as_of, :world])
      )

    if view.contexts == %{} do
      %{}
    else
      ash_opts = read_opts(view, opts)

      selected =
        Enum.reduce(view.context_order, %{}, fn name, selected ->
          select_carried(view, name, Map.get(ids, to_string(name)), selected, ash_opts)
        end)

      AshA2ui.ContextRunner.state(view, selected)
    end
  end

  defp select_carried(_view, _name, value, selected, _ash_opts)
       when not is_binary(value) or value == "",
       do: selected

  defp select_carried(view, name, value, selected, ash_opts) do
    case AshA2ui.ContextRunner.select(view, view.contexts[name], value, selected, ash_opts) do
      {:ok, change} -> change.selected
      _not_found_or_error -> selected
    end
  end

  @doc """
  Strips a resolved view's operating affordances: row actions (on the view
  and on every table), bulk actions, action metadata and refresh targets.
  What remains reads and navigates (search, sort, pages, contexts, links)
  but cannot act.

  `build_surface/2` and `build_data_model/2` apply it whenever `:as_of`
  pins an instant: an action clicked on a historical row would run against
  the live record, changing the present while the reader looks at the past.
  """
  @spec view_only(ResolvedView.t()) :: ResolvedView.t()
  def view_only(%ResolvedView{} = view) do
    tables =
      Enum.map(view.tables, &Map.merge(&1, %{row_actions: [], refusals: [], bulk_actions: []}))

    header =
      view.page_header &&
        %{
          view.page_header
          | actions: Enum.reject(view.page_header.actions, &AshA2ui.PageHeader.Action.act/1)
        }

    %{
      view
      | tables: tables,
        row_actions: [],
        bulk_actions: [],
        actions: %{},
        refreshes: %{},
        page_header: header,
        pinned_acts: AshA2ui.PinnedActs.view_only(view.pinned_acts)
    }
  end

  defp view_only_when_pinned(view, opts) do
    if AshA2ui.AsOf.pinned?(opts), do: view_only(view), else: view
  end

  # The shared loading pipeline: sanitize the carried /context state, fetch
  # the selected contexts' records (once each, for the /detail values and the
  # tables' `context_record`), load records under the selection's scope, load
  # option lists (contexts included), and hand the encoder the resolved
  # context/detail values.
  defp load_and_put_state!(resolved_view, opts) do
    selected = AshA2ui.ContextRunner.selected(resolved_view, opts[:context_state])
    fetched = fetch_contexts!(resolved_view, selected, opts)
    {records, opts} = load_records!(resolved_view, selected, shared(fetched), opts)

    opts =
      opts
      |> Keyword.put(:options, load_options!(resolved_view, selected, opts))
      |> put_context_values(resolved_view, selected, fetched)
      |> put_live_detail_values(resolved_view, selected)
      |> put_diagram_values(resolved_view, selected)
      |> put_tape_values(resolved_view, selected)
      |> put_receipt_values(resolved_view, selected)
      |> put_log_tail_values(resolved_view, selected)
      |> put_tree_values(resolved_view)
      |> put_diff_values(resolved_view, selected)
      |> put_graph_values(resolved_view, selected)
      |> put_editable_document_values(resolved_view, selected)
      |> put_context_form_state(resolved_view, selected)

    {records, opts}
  end

  # A form bound to a context opens on the record it selects, read as the
  # actor through the context's read (`AshA2ui.ContextForm`).
  defp put_context_form_state(opts, %{form_context: nil}, _selected), do: opts

  defp put_context_form_state(opts, resolved_view, selected) do
    record =
      case AshA2ui.ContextForm.fetch(resolved_view, selected, read_opts(resolved_view, opts)) do
        {:ok, record} -> record
        {:error, error} -> raise Ash.Error.to_error_class(error)
        _none -> nil
      end

    Keyword.put(opts, :context_form_state, AshA2ui.ContextForm.state(resolved_view, record))
  end

  # The selected record of every context a `:detail` component (or the page
  # header) shows or a table's `context_record` names, read once through
  # `AshA2ui.ContextRunner.fetch_selected/6` with all their loads:
  # `%{context => {:ok, record} | :not_found}`. Unselected contexts are left
  # out.
  defp fetch_contexts!(resolved_view, selected, opts) do
    for {context_name, loads} <- context_loads(resolved_view),
        %{value: value} <- [Map.get(selected, context_name)],
        into: %{} do
      {context_name, fetch_context!(resolved_view, context_name, value, selected, loads, opts)}
    end
  end

  defp fetch_context!(resolved_view, context_name, value, selected, loads, opts) do
    case AshA2ui.ContextRunner.fetch_selected(
           resolved_view,
           resolved_view.contexts[context_name],
           value,
           selected,
           read_opts(resolved_view, opts),
           loads
         ) do
      {:error, error} -> raise Ash.Error.to_error_class(error)
      found_or_not -> found_or_not
    end
  end

  # What each fetched context's record loads: its detail components' loads
  # and document panes', then what the tables naming it in `context_record`
  # need.
  defp context_loads(resolved_view) do
    details =
      resolved_view
      |> ResolvedView.detail_sources()
      |> Enum.group_by(& &1.context, & &1.loads)
      |> Map.new(fn {context_name, loads} ->
        {context_name,
         Enum.concat(loads) ++ ResolvedView.document_loads(resolved_view, context_name)}
      end)

    tables =
      for table <- resolved_view.tables,
          {context_name, loads} <- Map.get(table, :context_record) || [],
          reduce: %{} do
        acc -> Map.update(acc, context_name, List.wrap(loads), &(&1 ++ List.wrap(loads)))
      end

    details
    |> Map.merge(tables, fn _context_name, detail, table -> detail ++ table end)
    |> Map.new(fn {context_name, loads} -> {context_name, Enum.uniq(loads)} end)
  end

  defp shared(fetched), do: for({name, {:ok, record}} <- fetched, into: %{}, do: {name, record})

  # Each diagram's source is called once per build: the encoder takes the
  # mermaid source for the component and the markers for /diagram/<name>.
  defp put_diagram_values(opts, %{diagrams: []}, _selected), do: opts

  defp put_diagram_values(opts, resolved_view, selected) do
    Keyword.put(opts, :diagram_values, AshA2ui.Diagram.load_all(resolved_view, selected, opts))
  end

  # Each tape's source is read once per build: the encoder writes the state
  # to /tape/<name>.
  defp put_tape_values(opts, %{tapes: []}, _selected), do: opts

  defp put_tape_values(opts, resolved_view, selected),
    do: Keyword.put(opts, :tape_values, AshA2ui.Tape.load_all(resolved_view, selected, opts))

  # Each log tail is read once per build: the encoder writes the state to
  # /log_tail/<name>.
  defp put_log_tail_values(opts, %{log_tails: []}, _selected), do: opts

  defp put_log_tail_values(opts, resolved_view, selected) do
    Keyword.put(opts, :log_tail_values, AshA2ui.LogTail.load_all(resolved_view, selected, opts))
  end

  # Each tree is read once per build, with what `:tree_state` says is open: the
  # encoder writes the state to /tree/<name>.
  defp put_tree_values(opts, %{trees: []}), do: opts

  defp put_tree_values(opts, resolved_view),
    do: Keyword.put(opts, :tree_values, AshA2ui.Tree.load_all(resolved_view, opts))

  # Each selected comparison is made once per build: the encoder writes the state
  # to /diff/<name>.
  defp put_diff_values(opts, %{diffs: []}, _selected), do: opts

  defp put_diff_values(opts, resolved_view, selected),
    do: Keyword.put(opts, :diff_values, AshA2ui.Diff.load_all(resolved_view, selected, opts))

  # Each graph is read once per build: the encoder writes the state to /graph/<name>.
  defp put_graph_values(opts, %{graphs: []}, _selected), do: opts

  defp put_graph_values(opts, resolved_view, selected),
    do: Keyword.put(opts, :graph_values, AshA2ui.Graph.load_all(resolved_view, selected, opts))

  # Each selected receipt is read once per build: the encoder writes the
  # state to /receipt/<name>.
  defp put_receipt_values(opts, %{receipts: []}, _selected), do: opts

  defp put_receipt_values(opts, resolved_view, selected) do
    Keyword.put(opts, :receipt_values, AshA2ui.Receipt.load_all(resolved_view, selected, opts))
  end

  # Each editable document's source is called once per build, as the actor:
  # the encoder writes its blocks, values and checks to its three paths. Its
  # record choices' options and starting values are read as the actor too.
  defp put_editable_document_values(opts, %{editable_documents: []}, _selected), do: opts

  defp put_editable_document_values(opts, resolved_view, selected) do
    states =
      Map.new(resolved_view.editable_documents, fn
        %{carried: %{}} = document ->
          {document.name, AshA2ui.EditableDocument.state(document, resolved_view, :carried)}

        document ->
          loaded =
            AshA2ui.EditableDocument.call_source(document, resolved_view, selected, opts, :render)

          {document.name, AshA2ui.EditableDocument.state(document, resolved_view, loaded, opts)}
      end)

    Keyword.put(opts, :editable_document_values, states)
  end

  defp put_context_values(opts, %{contexts: contexts}, _selected, _fetched)
       when contexts == %{},
       do: opts

  defp put_context_values(opts, resolved_view, selected, fetched) do
    opts
    |> Keyword.put(:context_values, AshA2ui.ContextRunner.state(resolved_view, selected))
    |> Keyword.put(:detail_values, load_details(resolved_view, fetched, opts))
  end

  # The live records of the `world :live` details (see AshA2ui.World).
  defp put_live_detail_values(opts, resolved_view, selected) do
    if ResolvedView.live_detail_sources(resolved_view) == [] do
      opts
    else
      case World.Baseline.load(resolved_view, selected, read_opts(resolved_view, opts)) do
        {:ok, values} -> Keyword.put(opts, :live_detail_values, values)
        {:error, error} -> raise Ash.Error.to_error_class(error)
      end
    end
  end

  # Loads the surface's records through normal `Ash.read`s (policies apply).
  # Surfaces without a table component render no records; single-table
  # surfaces load a plain record list; multi-table surfaces load one list
  # per table (`%{table_name => [record]}`). Tables with a `query` read
  # through `AshA2ui.QueryRunner` — with the caller-carried `:query_state`
  # when given (validated like any client input, falling back to the
  # declared defaults; on multi-table surfaces an object keyed by table
  # component name), otherwise with the query's declared defaults (default
  # sort, page 1) — and the resulting `/query` state (per table on
  # multi-table surfaces) is handed to the encoder via the `:query_state`
  # option. A table naming a context in `context_record` reads with that
  # context's fetched record (`shared`) in its query context.
  # A board's `counts_source` is asked once, for every cell, before the cells
  # are read (see AshA2ui.Board.Counts).
  defp load_records!(resolved_view, selected, shared, opts) do
    tables =
      Counts.put_totals(
        resolved_view,
        resolved_view.tables,
        &query_params(resolved_view, &1, opts),
        selected,
        opts
      )

    load_tables!(%{resolved_view | tables: tables}, selected, shared, opts)
  end

  defp load_tables!(resolved_view, selected, shared, opts) do
    cond do
      ResolvedView.multi_table?(resolved_view) ->
        loaded =
          Enum.map(
            resolved_view.tables,
            &{&1.name, load_table!(resolved_view, &1, selected, shared, opts)}
          )

        records = Map.new(loaded, fn {name, {records, _state}} -> {name, shown(records)} end)
        opts = put_unread(opts, loaded)

        states =
          for {name, {_records, state}} <- loaded, not is_nil(state), into: %{}, do: {name, state}

        {records, (states != %{} && Keyword.put(opts, :query_state, states)) || opts}

      resolved_view.tables == [] ->
        {[], opts}

      true ->
        [single] = resolved_view.tables

        {records, query_state} =
          loaded = load_table!(resolved_view, single, selected, shared, opts)

        opts = put_unread(opts, [{single.name, loaded}])
        {shown(records), (query_state && Keyword.put(opts, :query_state, query_state)) || opts}
    end
  end

  # The tables whose read failed and say so (AshA2ui.ReadErrors), for the encoder.
  defp put_unread(opts, loaded) do
    case for {name, {:unread, _state}} <- loaded, do: name do
      [] -> opts
      names -> Keyword.put(opts, :unread, names)
    end
  end

  defp shown(:unread), do: []
  defp shown(records), do: records

  defp load_table!(resolved_view, table, selected, shared, opts) do
    if is_nil(table.read_action) do
      raise ArgumentError,
            "cannot load records for #{inspect(resolved_view.resource)}: the resource has " <>
              "no read action (declare one, or set `read_action` on the table component)"
    end

    case AshA2ui.ContextRunner.table_scope(resolved_view, table, selected) do
      :require_unmet ->
        state =
          table.query &&
            AshA2ui.QueryRunner.state(
              table.query,
              query_params(resolved_view, table, opts),
              0,
              false,
              resolved_view.l10n
            )

        {[], state}

      {:ok, scope} ->
        load_scoped_table!(resolved_view, table, scope, shared, opts)
    end
  end

  defp load_scoped_table!(resolved_view, table, scope, shared, opts) do
    if table.query do
      params = query_params(resolved_view, table, opts)
      read_opts = resolved_view |> read_opts(opts) |> with_read_context(table, shared)
      run = fn -> AshA2ui.QueryRunner.run(table, params, read_opts, scope, resolved_view.l10n) end

      case ReadErrors.read(resolved_view, table, run) do
        {:ok, records, query_state} ->
          {records, query_state}

        :unread ->
          {:unread, AshA2ui.QueryRunner.unread_state(table.query, params, resolved_view.l10n)}

        {:error, error} ->
          raise Ash.Error.to_error_class(error)
      end
    else
      # The read opts go to `for_read/4`, not only to `read!`: the action's
      # preparations (and argument validation) run when the query is built,
      # so a preparation scoping rows to the actor or tenant must see them
      # there.
      read_opts =
        resolved_view
        |> table_read_opts(table, opts)
        |> with_read_context(table, shared)
        |> World.for_component(table)

      read = fn ->
        {:ok,
         table.resource
         |> World.for_read(table.read_action, %{}, read_opts)
         |> AshA2ui.ContextRunner.apply_scope(scope)
         |> World.load(table.loads, read_opts)
         |> Ash.read!()}
      end

      case ReadErrors.read(resolved_view, table, read) do
        {:ok, records} -> {records, nil}
        :unread -> {:unread, nil}
      end
    end
  end

  # The caller-carried :query_state is the single table's state map, or (on
  # multi-table surfaces) an object keyed by table component name.
  defp query_params(resolved_view, table, opts) do
    carried = Keyword.get(opts, :query_state)

    state =
      if ResolvedView.multi_table?(resolved_view) do
        is_map(carried) && Map.get(carried, to_string(table.name))
      else
        carried
      end

    case is_map(state) && AshA2ui.QueryRunner.parse(table, %{"query" => state}) do
      {:ok, params} -> params
      _invalid_or_missing -> AshA2ui.QueryRunner.default_params(table)
    end
  end

  # Loads the option lists for the view's relationship selects and
  # pick_existing nested forms: the destination's primary read action with
  # the same actor/tenant/authorize? opts (policies apply to option reads),
  # sorted by `option_sort` and capped at `option_limit`. Returns
  # `%{name => [%{"label" => _, "value" => _}]}` — the shape written to the
  # reserved `/options/<name>` paths. Searchable sources load the same
  # initial page; the `"option_search"` action refreshes them.
  #
  # A source naming a `read_action` (an editable card's record choice,
  # catalog 3.96) reads through it, as its search and its re-reads do.
  #
  # Picker contexts load through `AshA2ui.ContextRunner.load_options/5`
  # (dependency-filtered by the carried selections; a dependent context
  # whose parent is unselected loads `[]`).
  defp load_options!(resolved_view, selected, opts) do
    select_options =
      resolved_view
      |> ResolvedView.option_sources()
      |> Map.new(fn {name, source} ->
        records =
          source.destination
          |> World.for_read(
            Map.get(source, :read_action) ||
              ResourceInfo.primary_action!(source.destination, :read).name,
            %{},
            option_read_opts(source.destination, opts)
          )
          |> ReaderQuery.sort([{source.option_sort, :asc}])
          |> Ash.Query.limit(source.option_limit)
          |> Ash.read!()

        {name, Enum.map(records, &option_entry(&1, source))}
      end)

    context_options =
      for {name, context} <- resolved_view.contexts, context.picker, into: %{} do
        case AshA2ui.ContextRunner.load_options(
               resolved_view,
               context,
               selected,
               "",
               read_opts(resolved_view, opts)
             ) do
          {:ok, options} -> {name, options}
          {:error, error} -> raise Ash.Error.to_error_class(error)
        end
      end

    Map.merge(select_options, context_options)
  end

  # The initial /detail/<context> values, from the records
  # `fetch_contexts!/3` read: a selected context's record found renders its
  # values, an unselected or unreadable one %{}.
  defp load_details(resolved_view, fetched, opts) do
    resolved_view
    |> ResolvedView.detail_sources()
    |> Enum.group_by(& &1.context)
    |> Map.new(fn {context_name, details} ->
      {context_name, detail_value(resolved_view, context_name, details, fetched, opts)}
    end)
  end

  defp detail_value(resolved_view, context_name, details, fetched, opts) do
    case Map.get(fetched, context_name) do
      {:ok, record} ->
        fields = details |> Enum.flat_map(& &1.fields) |> Enum.uniq()

        resolved_view
        |> ResolvedView.record_values(
          record,
          fields,
          [stored: ResolvedView.stored_fields(details)] ++ opts
        )
        |> Map.merge(ResolvedView.detail_badge_data(resolved_view, record, fields))
        |> Map.merge(ResolvedView.detail_record_data(resolved_view, record, fields, context_name))
        |> Map.merge(ResolvedView.detail_steps_data(resolved_view, record, fields))
        |> Map.merge(ResolvedView.detail_review_data(resolved_view, record, fields, context_name))
        |> Map.merge(ResolvedView.detail_field_action_data(resolved_view, record, fields))
        |> Map.merge(ResolvedView.receipt_data(resolved_view, record, fields))
        |> ResolvedView.put_marks(resolved_view, record, fields)
        |> Map.merge(ResolvedView.detail_edit_data(resolved_view, details, record))
        |> Map.merge(
          ResolvedView.detail_document_data(resolved_view, context_name, record, fields)
        )
        |> Map.merge(
          ResolvedView.detail_context_data(
            resolved_view,
            context_name,
            record,
            read_opts(resolved_view, opts)
          )
        )

      _unselected_or_not_found ->
        %{}
    end
  end

  @doc false
  # One `%{"label" => _, "value" => _}` option entry for a destination record
  # of the given option source. Shared with `AshA2ui.ActionHandler` (the
  # `option_search` refresh emits the same shape). A label that the reader may
  # not see is none.
  @spec option_entry(Ash.Resource.record(), map) :: map
  def option_entry(record, source) do
    value = option_string(Map.get(record, source.option_value))
    label = Map.get(record, source.option_label)
    none? = label in [nil, false] or Masked.masked?(label)

    %{"label" => if(none?, do: value, else: option_string(label)), "value" => value}
  end

  defp option_read_opts(destination, opts) do
    domain =
      ResourceInfo.domain(destination) || opts[:domain] ||
        raise(ArgumentError, "no domain configured for #{inspect(destination)}")

    [
      domain: domain,
      actor: opts[:actor],
      tenant: opts[:tenant],
      authorize?: Keyword.get(opts, :authorize?, true)
    ] ++ AshA2ui.AsOf.read_opt(opts) ++ World.read_opt(opts)
  end

  defp option_string(%Date{} = date), do: Date.to_iso8601(date)
  defp option_string(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)
  defp option_string(%Decimal{} = decimal), do: Decimal.to_string(decimal)
  defp option_string(value), do: to_string(value)

  # A related table (`resource`) reads in its own resource's domain.
  # The table's `context_record` records, as the read's query context.
  defp with_read_context(read_opts, table, shared) do
    case AshA2ui.ContextRunner.read_context(table, shared) do
      context when context == %{} -> read_opts
      context -> Keyword.put(read_opts, :context, context)
    end
  end

  defp table_read_opts(resolved_view, table, opts) do
    read_opts = read_opts(resolved_view, opts)

    case ResourceInfo.domain(table.resource) do
      nil -> read_opts
      domain -> Keyword.put(read_opts, :domain, domain)
    end
  end

  defp read_opts(resolved_view, opts) do
    domain =
      opts[:domain] || ResourceInfo.domain(resolved_view.resource) ||
        raise(ArgumentError, "no domain configured for #{inspect(resolved_view.resource)}")

    [
      domain: domain,
      actor: opts[:actor],
      tenant: opts[:tenant],
      authorize?: Keyword.get(opts, :authorize?, true)
    ] ++ AshA2ui.AsOf.read_opt(opts) ++ World.read_opt(opts)
  end
end
