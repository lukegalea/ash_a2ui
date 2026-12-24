defmodule AshA2ui.Gettext.Metadata do
  @moduledoc """
  The host display metadata a set of A2UI surfaces shows, as a gettext
  template: what `mix ash_a2ui.gettext.extract_metadata` writes to the
  host's `priv/gettext/a2ui_metadata.pot`.

  Collection runs the runtime's own code, not a copy of it. Each surface is
  resolved (`AshA2ui.ResolvedView.resolve/2`), its sectioned tables are
  expanded without reads (`AshA2ui.Sections.expand_static/1`), and it is
  encoded with no records, with a recording `:gettext_fn` as its
  translator. Every lookup the runtime makes in the metadata domain
  (`AshA2ui.Label`, `AshA2ui.L10n.metadata/3`) is recorded with its
  `msgctxt`, so the template holds exactly the strings a reader sees, and
  display text routed through those functions is collected with no change
  here. Library strings (`AshA2ui.Gettext.msg/1`) are in the shipped
  `ash_a2ui.pot` and are not collected.

  Labels that only a record selects (an enum's choice labels, the `icon_labels`,
  `tag_labels`,
  `detail_text`, `badge_text`, `badge_help` and primary action `labels` of a
  row, a column's `caption_text`, a query's empty states) are collected from their declarations, every value once.
  A canvas registry (`AshA2ui.Canvas.Registry`) is collected by building its
  graph and resolving each resource.

  No data layer is touched: section headings and option labels read from
  records are record data, not metadata.
  """

  alias AshA2ui.Experience
  alias AshA2ui.L10n
  alias AshA2ui.Label
  alias AshA2ui.ResolvedView
  alias AshA2ui.TypeMapper

  @typedoc "A collected message: its `msgctxt` (or `nil`) and its msgid."
  @type key :: {String.t() | nil, String.t()}

  @doc """
  Every surface of `otp_app`: its modules that are Ash resources using the
  `AshA2ui` extension, its `AshA2ui.Standalone` UI modules and its
  `AshA2ui.Canvas.Registry` modules, sorted by name.
  """
  @spec surfaces(atom) :: [module]
  def surfaces(otp_app) do
    case :application.get_key(otp_app, :modules) do
      {:ok, modules} -> modules |> Enum.filter(&surface?/1) |> Enum.sort()
      :undefined -> []
    end
  end

  defp surface?(module) do
    Code.ensure_loaded?(module) and
      (registry?(module) or
         (function_exported?(module, :spark_dsl_config, 0) and
            (Spark.Dsl.is?(module, AshA2ui.Standalone) or
               (Spark.Dsl.is?(module, Ash.Resource) and AshA2ui in Spark.extensions(module)))))
  end

  defp registry?(module),
    do: AshA2ui.Canvas.Registry in Keyword.get(module.module_info(:attributes), :behaviour, [])

  @doc """
  The metadata messages `surfaces` show, each mapped to the sorted source
  `file:line` references (the file relative to the working directory, the
  line the surface's module starts at) of the surfaces showing it.
  """
  @spec messages([module]) :: %{key => [String.t()]}
  def messages(surfaces) do
    surfaces
    |> Enum.flat_map(fn surface ->
      surface |> surface_messages() |> Enum.map(&{&1, source(surface)})
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {key, files} -> {key, files |> Enum.uniq() |> Enum.sort()} end)
  end

  @doc """
  The metadata messages one surface shows, as `{msgctxt, msgid}` keys, in
  the order the runtime resolves them, without duplicates.
  """
  @spec surface_messages(module) :: [key]
  def surface_messages(surface) do
    if registry?(surface) do
      collect_registry(surface)
    else
      view =
        surface
        |> ResolvedView.resolve(gettext_fn: {__MODULE__, :record})
        |> AshA2ui.Sections.expand_static()

      AshA2ui.Encoder.encode_surface(view, no_records(view), [])
      Enum.each(view.tables, &collect_table(&1, view.l10n))
      Enum.each(view.tables, &collect_export(&1, view))
      Enum.each(view.reports, &collect_report(&1, view.l10n))
      Enum.each(view.details, &collect_detail(&1, view))
      Enum.each(view.document_panes, &collect_document_pane(&1, view.l10n))
      Enum.each(view.editable_documents, &collect_editable_document(&1, view))
      collect_mark_words(view)
      collect_value_words(view)
      collect_field_help(view)
      collect_action_words(view)
      collect_form(view)
      collect_flow_progress(view.flow_progress, view.l10n)
      collect_step_bar(view.step_bar, view.l10n)
    end

    drain([]) |> Enum.reverse() |> Enum.uniq()
  end

  defp collect_registry(registry) do
    opts = [gettext_fn: {__MODULE__, :record}]

    for %{kind: :resource, id: id} <-
          registry |> AshA2ui.Canvas.build_graph(opts) |> Map.fetch!(:nodes) |> Map.values() do
      AshA2ui.Canvas.resolve(id, [registry: registry] ++ opts)
    end
  end

  # What a surface calls a mark is written with the record that has it.
  defp collect_mark_words(view) do
    for {_name, %{mark_words: [_ | _] = words}} <- Enum.sort(view.fields),
        {_mark, said} <- words,
        word <- if(is_list(said), do: Keyword.values(said), else: [said]),
        do: Label.translate(view.l10n, word)
  end

  # A field's help (3.101) is drawn by the admin catalog only, on a form's
  # input and on a card.
  defp collect_field_help(view) do
    for {_name, %{help: help}} <- Enum.sort(view.fields),
        is_binary(help),
        do: Label.translate(view.l10n, help)
  end

  # Catalog 3.106: an action's question and success message are filled per
  # record, so no record-less render says them.
  defp collect_action_words(view) do
    for {_name, setting} <- Enum.sort(view.actions) do
      for {_option, text} <- AshA2ui.ActionConfirmation.texts(setting),
          do: AshA2ui.ActionConfirmation.fill(view.l10n, text, %{})

      for %{} = confirmation <- [setting.confirmation],
          text <- [confirmation.confirm_label, confirmation.cancel_label],
          is_binary(text),
          do: Label.translate(view.l10n, text)
    end
  end

  # So are the names of the steps of an assurance, and the words of a matrix's signs.
  defp collect_value_words(view) do
    for {_name, %{assurance_steps: names}} <- Enum.sort(view.fields),
        name <- names,
        do: Label.translate(view.l10n, name)

    for %{matrix: %{sign_words: [_ | _]} = config} <- view.tables,
        do: AshA2ui.Matrix.sign_words(config, view.l10n)
  end

  # A form's submit words and a context form's heading are written to the
  # task panel when it opens, never by a render without records; its
  # success words show only once its action's result picks one.
  defp collect_form(view) do
    case Enum.find(view.components, &(&1.name == :form)) do
      nil ->
        :ok

      form ->
        if view.form_context, do: Experience.panel_state(:edit, view, nil)
        if form.submit_label, do: Label.translate(view.l10n, form.submit_label)
        for {_value, text} <- form.success_messages, do: Label.translate(view.l10n, text)
        for text <- form_submit_texts(form), is_binary(text), do: Label.translate(view.l10n, text)
        :ok
    end
  end

  # Catalog 3.100: a form's dialogs and cancel link, drawn only by the admin
  # actionBar.
  defp form_submit_texts(form) do
    [
      {form.confirm_submit, [:title, :body, :confirm_label, :cancel_label]},
      {form.submit_working, [:title, :body]},
      {form.submit_failed, [:title, :body, :retry_label, :back_label]},
      {form.cancel_link, [:label]}
    ]
    |> Enum.flat_map(fn
      {nil, _keys} -> []
      {declared, keys} -> Enum.map(keys, &Map.get(declared, &1))
    end)
  end

  # A report param's placeholder shows only under the admin catalog.
  defp collect_report(%{param_placeholders: placeholders}, l10n) do
    for {_param, text} <- placeholders, is_binary(text), do: Label.translate(l10n, text)
  end

  # The labels a table shows only once a record selects them, or only the
  # admin catalog shows: collected from the declarations.
  defp collect_table(table, l10n) do
    %{component: component, resource: resource} = table

    for name <- component.fields || [], do: TypeMapper.choices(resource, name, l10n)

    texts =
      Enum.flat_map(component.columns, &column_texts/1) ++
        layout_texts(component.row_layout, resource) ++
        primary_texts(component.primary_action) ++
        query_texts(table.query) ++
        edited_texts(component) ++
        card_texts(component)

    Enum.each(texts, fn
      {context, text} -> Label.translate(l10n, text, context)
      text -> Label.translate(l10n, text)
    end)
  end

  # A table export's CSV headers for the columns the table does not show
  # (the shown ones are the table's own labels): made only when the export
  # runs. A column with a `field` override was labelled at resolve time.
  defp collect_export(%{export: %{columns: columns}, component: component}, view) do
    for column <- columns,
        column not in component.fields,
        not Map.has_key?(view.fields, column),
        do: Label.resolve(view.l10n, nil, column)
  end

  defp collect_export(_table, _view), do: []

  # The card's header and caption, and a footer link (admin catalog only).
  defp card_texts(component) do
    footer =
      case Map.get(component, :footer_link) do
        [_ | _] = link -> [link[:label]]
        _none -> []
      end

    Enum.filter([component.heading, component.description], &is_binary/1) ++ footer
  end

  # A document pane's switch and the words beside it: only the admin catalog
  # draws them, so the basic encoder run above never translates them.
  defp collect_document_pane(pane, l10n) do
    AshA2ui.DocumentPane.label(pane, l10n)
    AshA2ui.DocumentPane.description(pane, l10n)
  end

  # An editable document's words: only the admin catalog draws it, and its
  # field and column labels are written to the data model with a render, so
  # the basic encoder run above never translates them. Where a value came
  # from (the source's `filled`) is the host's data, not a declaration.
  # 3.40: a carried document's words are its `from`'s, collected there;
  # only its own secondary action is this surface's.
  defp collect_editable_document(%{carried: %{}} = document, view) do
    action = document.secondary_action
    if action, do: Label.translate(view.l10n, action.label)
  end

  defp collect_editable_document(document, view) do
    l10n = view.l10n
    AshA2ui.EditableDocument.label(document, l10n)

    declared =
      [document.hint, document.submit_label, document.success_message] ++
        [document.pending_status, document.pending_status_one] ++
        confirm_texts(document.confirm_pending) ++
        submit_state_texts(document) ++
        leave_texts(document.leave_guard) ++
        [document.first_pending_label, document.filled_help, document.missing_help] ++
        secondary_texts(document.secondary_action) ++
        [document.next_step && document.next_step.label] ++
        Enum.flat_map(document.rows, &[&1.total_label || "Total", &1.total_note, &1.add_label])

    for text <- declared, is_binary(text), do: Label.translate(l10n, text)

    # An `argument` entity's texts were translated when the view resolved.
    for field <- document.fields, do: AshA2ui.EditableDocument.value_label(view, field)

    for rows <- document.rows,
        column <- rows.columns,
        do: AshA2ui.EditableDocument.column_label(view, rows, column)

    for rows <- document.rows, do: Label.resolve(l10n, rows.label, rows.name)
  end

  defp submit_state_texts(document) do
    working = document.submit_working || %{title: nil, body: nil}
    failed = document.submit_failed || %{title: nil, body: nil, retry_label: nil, back_label: nil}

    [working.title, working.body, failed.title, failed.body, failed.retry_label] ++
      [failed.back_label, document.validation_message]
  end

  defp secondary_texts(nil), do: []
  defp secondary_texts(action), do: [action.label | Keyword.values(action.labels)]

  defp leave_texts(nil), do: []

  defp leave_texts(guard),
    do: [guard.title, guard.body, guard.keep_label, guard.discard_label]

  defp confirm_texts(nil), do: []

  defp confirm_texts(confirm),
    do: [
      confirm.title,
      confirm.title_one,
      confirm.body,
      confirm.body_one,
      confirm.confirm_label,
      confirm.cancel_label
    ]

  # A flow's words: only the admin catalog draws its flowProgress, and its
  # steps are written to the data model, so the basic encoder run above
  # never translates the list's accessible name.
  defp collect_flow_progress(nil, _l10n), do: :ok

  defp collect_flow_progress(flow, l10n) do
    AshA2ui.FlowProgress.component(flow, l10n)
    AshA2ui.FlowProgress.value(flow, %{}, l10n)
    AshA2ui.FlowProgress.top_bar(flow, l10n)
  end

  # A step bar's words (3.37): only the admin catalog draws it.
  defp collect_step_bar(nil, _l10n), do: :ok

  defp collect_step_bar(bar, l10n),
    do: AshA2ui.StepBar.component(bar, l10n, fn _action -> %{} end)

  # A detail card's badge fields: their texts and help show only once a record
  # selects them, like a row layout's badge.
  defp collect_detail(detail, view) do
    resource = view.contexts[detail.context].resource

    # A review summary's link words are chosen with a record.
    for summary <- List.wrap(detail.component.review_summary),
        text <- AshA2ui.ReviewSummary.texts(summary),
        do: Label.translate(view.l10n, text)

    # Only the admin catalog shows the words for no record and the placeholder,
    # so the basic encoder run above never translates them.
    with text when is_binary(text) <- detail.component.no_record_text,
         do: Label.translate(view.l10n, text)

    for name <- detail.fields,
        %{empty_text: text} when is_binary(text) <- [view.fields[name]],
        do: Label.translate(view.l10n, text)

    for name <- detail.fields,
        field = view.fields[name],
        ResolvedView.badge_field?(field),
        text <-
          layout_texts(
            %AshA2ui.RowLayout{
              badge: name,
              badge_text: field.badge_text,
              badge_help: field.badge_help
            },
            resource
          ) do
      case text do
        {context, text} -> Label.translate(view.l10n, text, context)
        text -> Label.translate(view.l10n, text)
      end
    end
  end

  defp column_texts(column) do
    help = [
      column.help_title,
      column.help && String.trim(column.help),
      column.more_noun,
      Map.get(column, :caption_text)
    ]

    unlabeled =
      for {value, _icon} <- column.icon_names,
          not Keyword.has_key?(column.icon_labels, value),
          do: Label.humanize(value)

    # A tag's words: its declared labels, and the humanized values it
    # colours without naming.
    tag_labels = Map.get(column, :tag_labels, [])

    unlabeled_tags =
      for {value, _tone} <- Map.get(column, :tag_tones, []),
          not Keyword.has_key?(tag_labels, value),
          do: Label.humanize(value)

    Enum.reject(help, &is_nil/1) ++
      Keyword.values(column.icon_labels) ++
      Keyword.values(column.detail_text) ++
      unlabeled ++ Keyword.values(tag_labels) ++ unlabeled_tags
  end

  defp layout_texts(nil, _resource), do: []

  defp layout_texts(layout, resource) do
    values = (layout.badge && TypeMapper.choices(resource, layout.badge)) || []
    context = layout.badge && TypeMapper.choice_context(resource, layout.badge)

    unlabeled =
      for {value, _label} <- values,
          not Keyword.has_key?(layout.badge_text, value),
          do: {context, Label.humanize(value)}

    Keyword.values(layout.badge_text) ++
      Keyword.values(Map.get(layout, :badge_help, [])) ++
      List.wrap(Map.get(layout, :expand_label)) ++
      unlabeled
  end

  # "Updated <field>." names the edited field by its humanized name.
  defp edited_texts(%{editable: %{fields: fields}}) when is_list(fields),
    do: Enum.map(fields, &Label.humanize/1)

  defp edited_texts(_component), do: []

  defp primary_texts(nil), do: []

  defp primary_texts(action),
    do: Enum.reject([action.label | Keyword.values(action.labels)], &is_nil/1)

  defp query_texts(nil), do: []

  defp query_texts(query) do
    states = [
      query.empty_state,
      query.no_results_state | Enum.map(query.presets, & &1.empty_state)
    ]

    state_texts =
      for state <- states,
          state,
          key <- [:title, :message],
          text = Keyword.get(state, key),
          text != "",
          do: text

    table_labels = for preset <- query.presets, preset.table_label, do: preset.table_label

    Enum.reject([query.search_placeholder, clear_action(query)], &is_nil/1) ++
      Keyword.values(query.filter_hints) ++ state_texts ++ table_labels
  end

  defp clear_action(%{no_results_state: nil}), do: nil
  defp clear_action(%{no_results_state: state}), do: Keyword.get(state, :clear_action)

  defp no_records(view) do
    if ResolvedView.multi_table?(view), do: Map.new(view.tables, &{&1.name, []}), else: []
  end

  # The recording translator: a `:gettext_fn` of the domain-aware shape. It
  # translates nothing (`nil` falls back to the msgid), so the surface
  # renders exactly as it does untranslated.
  @doc false
  def record(msgid, _bindings, _locale, meta) do
    if meta[:domain] == L10n.default_metadata_domain() do
      send(self(), {__MODULE__, meta[:context], msgid})
    end

    nil
  end

  defp drain(acc) do
    receive do
      {__MODULE__, context, msgid} -> drain([{context, msgid} | acc])
    after
      0 -> acc
    end
  end

  defp source(module) do
    file =
      module.module_info(:compile)
      |> Keyword.fetch!(:source)
      |> to_string()
      |> Path.relative_to_cwd()

    case Code.fetch_docs(module) do
      {:docs_v1, anno, _, _, _, _, _} -> "#{file}:#{:erl_anno.line(anno)}"
      _no_docs -> file
    end
  end

  @doc """
  The `.pot` content for `messages` (from `messages/1`) in `domain`:
  entries sorted by msgid, then `msgctxt`, each with its source files as
  references.
  """
  @spec pot(%{key => [String.t()]}, String.t()) :: String.t()
  def pot(messages, domain) do
    entries =
      messages
      |> Enum.sort_by(fn {{context, msgid}, _files} -> {msgid, context || ""} end)
      |> Enum.map_join("\n", fn {key, files} -> entry(key, files) end)

    header(domain) <> entries
  end

  defp header(domain) do
    """
    ## This file is a PO Template file.
    ##
    ## `msgid`s here are the display labels of this application's A2UI
    ## surfaces, collected by resolving each surface.
    ##
    ## Run `mix ash_a2ui.gettext.extract_metadata` to refresh this file.
    ## Run `mix gettext.merge priv/gettext --locale LOCALE` to merge into a .po file.
    msgid ""
    msgstr ""
    "Content-Type: text/plain; charset=UTF-8\\n"
    "Content-Transfer-Encoding: 8bit\\n"
    "Domain: #{domain}\\n"

    """
  end

  defp entry({context, msgid}, files) do
    [
      Enum.map(files, &"#: #{&1}\n"),
      if(context, do: "msgctxt #{quote_po(context)}\n", else: []),
      "msgid #{quote_po(msgid)}\n",
      "msgstr \"\"\n"
    ]
    |> IO.iodata_to_binary()
  end

  defp quote_po(string) do
    escaped =
      string
      |> String.replace("\\", "\\\\")
      |> String.replace("\"", "\\\"")
      |> String.replace("\n", "\\n")
      |> String.replace("\t", "\\t")

    "\"" <> escaped <> "\""
  end
end
