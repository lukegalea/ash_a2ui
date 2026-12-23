defmodule AshA2ui.Refresh do
  @moduledoc """
  A refresh that nobody asked for: the messages that bring a surface up to date
  while a person is at work on it.

  Somebody else writes a record, and a page that shows it reads it again. The
  person on that page may have a form open, half filled. The rule is:

  > A refresh writes what the server owns. What a person holds is written by the
  > answer to what they did, and by nothing else.

  What a person holds is `/form`, `/errors`, `/select`, `/prompt`, `/report`,
  `/chart`, `/export`, `/bulk` and `/ui`, the controls of a `/query` (`search`,
  `filters`, `ranges`, `sort`, `preset` and `pageSize`) and the `search` of a
  `/context/<name>`. A refresh leaves them out, so every renderer keeps them
  without doing anything for it. It writes one `updateDataModel` for each path
  that is left, and never the whole data model.

  The server still has its say over a record that a person has open. It reads it
  again as the actor, and where the record itself has changed it writes:

  | What happened | What a refresh writes |
  |---|---|
  | The record of the View panel changed | `/ui/panel/record`, its values now |
  | The record of an edit form changed | `/ui/panel/latest`: `{"form", "select"}`, the fields that are not what the form was opened with. `/form` stays the person's. The hook takes over the fields they have not touched |
  | A field may no longer be read | `/form/<field>` (or `/prompt/values/<action>/<field>`) is emptied, also where the person wrote in it |
  | The record is gone, or may no longer be read or changed | The panel closes and empties, and `/ui/feedback` says why. For the dialog of a row action, `/prompt/gone/<action>` is `{"recordId", "message"}` |

  The version that an action compares (`optimistic_lock/1`) is never in
  `/ui/panel/latest`: a form that carries it carries the one it was opened with,
  so that the action still sees that the record has changed since.

  ## In a transport of your own

  `AshA2ui.LiveRenderer` does all of this. A host that pushes messages itself
  keeps a `t:t/0` beside each surface it shows:

      held = AshA2ui.Refresh.track(AshA2ui.Refresh.new(), AshA2ui.Info.build_surface(ui, opts))

      # A renderer's message, and its answer:
      {_outcome, answer} = AshA2ui.ActionHandler.handle(ui, message, opts)
      held = AshA2ui.Refresh.track(held, answer, message)

      # The data has changed:
      model = AshA2ui.Info.build_data_model(ui, opts)
      {messages, held} = AshA2ui.Refresh.messages(ui, [model], held, opts)

  `ui` is also an `AshA2ui.Dynamic.Surface`. Pushing the data model itself still
  works as it did: it starts the surface again, with every form closed.
  """

  alias AshA2ui.ActionHandler
  alias AshA2ui.Encoder
  alias AshA2ui.ResolvedView

  # The keys of the data model that a person holds.
  @held ~w(form errors select prompt report chart export bulk ui)

  # The controls of a query, as they stand and as they are typed.
  @controls ~w(search filters ranges sort preset pageSize)

  @searches ~w(option_search context_search)

  defstruct panel: nil,
            form: %{},
            latest: %{},
            withdrawn: [],
            prompts: %{},
            searches: %{},
            query: nil,
            context: %{},
            unread: [],
            panes: %{},
            records: %{},
            keys: []

  @typedoc """
  What the server knows of a surface in a person's hands, from the messages it
  sent: the record they have open, the dialogs, the option lists they searched,
  and the state of the queries and contexts.
  """
  @opaque t :: %__MODULE__{}

  @doc "Nothing has been sent yet."
  @spec new() :: t
  def new, do: %__MODULE__{}

  @doc """
  Remembers what `messages` put in a person's hands. `call` is the renderer's
  message that they answer, or `nil`. Messages of `messages/4` are not tracked.
  """
  @spec track(t, [map], map | nil) :: t
  def track(%__MODULE__{} = held, messages, call \\ nil) do
    {name, context} = called(call)
    Enum.reduce(messages, held, &note(&2, &1, {name, context, call}))
  end

  @doc """
  The messages of a refresh. `model` are those of a data-only refresh as they
  would be sent if nobody had anything open: the one of
  `AshA2ui.Info.build_data_model/2`. `opts` are the ones it was built with.
  """
  @spec messages(module | Spark.Dsl.t() | AshA2ui.Dynamic.Surface.t(), [map], t, keyword) ::
          {[map], t}
  def messages(%AshA2ui.Dynamic.Surface{} = surface, model, held, opts),
    do: messages(surface.dsl_state, model, held, AshA2ui.Dynamic.surface_opts(surface, opts))

  def messages(ui, model, %__MODULE__{} = held, opts) do
    {written, held} = Enum.flat_map_reduce(model, held, &owned/2)
    {searched, held} = searched(ui, held, opts)
    {panel, held} = panel(ui, surface_id(model, ui, opts), held, opts)
    {prompts, held} = prompts(ui, surface_id(model, ui, opts), held, opts)

    {written ++ searched ++ panel ++ prompts, held}
  end

  # --- what the server has sent ------------------------------------------------

  defp called(%{
         "callAgentFunction" => %{"callFunction" => %{"args" => %{"name" => name} = args}}
       }),
       do: {name, args["context"] || %{}}

  defp called(_other), do: {nil, %{}}

  defp note(_held, %{"createSurface" => created}, _call),
    do: started(created["dataModel"] || %{})

  defp note(held, %{"updateDataModel" => update}, call),
    do: noted(held, segments(update["path"]), update["value"], {update["path"], call})

  defp note(held, _message, _call), do: held

  # What a write at the path `segments` says of what the server should remember.
  defp noted(_held, [], value, _write), do: started(value || %{})
  defp noted(held, ["ui", "panel"], value, _write), do: %{held | panel: opened(value)}
  defp noted(held, ["form"], value, _write), do: filled(held, value)

  defp noted(held, ["context"], value, _write),
    do: %{held | context: value || %{}, searches: %{}}

  defp noted(held, ["query" | path], value, _write),
    do: %{held | query: put_path(held.query, path, value)}

  defp noted(held, ["select", field], _value, _write),
    do: %{held | searches: Map.delete(held.searches, "/options/#{field}")}

  defp noted(held, ["options", _name], _value, {path, call}),
    do: search_answered(held, path, call)

  defp noted(held, ["prompt", "values", action], value, {_path, call}),
    do: prompted(held, action, value, call)

  defp noted(held, ["ui", "documents" | path], value, _write),
    do: %{held | panes: put_path(held.panes, path, value)}

  defp noted(held, ["document", name], value, _write),
    do: %{held | unread: unread(%{name => value}) ++ (held.unread -- [name])}

  defp noted(held, ["records" | rest], value, _write),
    do: noted_records(held, rest, value)

  defp noted(held, _segments, _value, _write), do: held

  defp noted_records(held, [], value), do: %{held | records: rows_index(value)}

  defp noted_records(held, [key], value),
    do: %{held | records: noted_rows(held.records, key, value)}

  defp noted_records(held, [table, index], value) do
    if row_index?(index) do
      %{
        held
        | records: Map.put(held.records, table, replace_row(held.records[table], index, value))
      }
    else
      held
    end
  end

  # Every character a digit.
  defp row_index?(key) when is_binary(key) and key != "",
    do: key |> String.to_charlist() |> Enum.all?(&(&1 in ?0..?9))

  defp row_index?(_), do: false

  # A whole-array write stores the list; a per-row write replaces that index.
  defp noted_rows(records, key, value) do
    if row_index?(key) do
      Map.put(records, nil, replace_row(records[nil], key, value))
    else
      Map.put(records, key, value)
    end
  end

  defp replace_row(rows, index, value) when is_list(rows),
    do: List.replace_at(rows, String.to_integer(index), value)

  defp replace_row(_rows, _index, _value), do: nil

  # The whole surface: everything in it starts again.
  defp started(model) do
    filled(
      %__MODULE__{
        panel: opened(get_in(model, ["ui", "panel"])),
        query: model["query"],
        context: model["context"] || %{},
        unread: unread(model["document"]),
        panes: get_in(model, ["ui", "documents"]) || %{},
        records: rows_index(model["records"]),
        keys: Map.keys(model)
      },
      model["form"]
    )
  end

  # What the server last wrote at `/records`: the rows by table (`nil` for a
  # single-table data model), so a refresh that finds them unchanged can leave
  # them out and one that finds a row changed writes only that row.
  defp rows_index(rows) when is_list(rows), do: %{nil => rows}
  defp rows_index(%{} = tables), do: tables
  defp rows_index(_), do: %{}

  defp filled(held, form),
    do: %{held | form: form || %{}, latest: %{}, withdrawn: [], searches: %{}}

  defp opened(%{"visible" => [_ | _], "mode" => mode} = panel) when is_binary(mode),
    do: %{mode: mode, record_id: panel["record_id"]}

  defp opened(_closed), do: nil

  defp put_path(_query, [], value), do: value

  defp put_path(query, [key | rest], value),
    do: Map.put(query || %{}, key, put_path(query[key], rest, value))

  defp search_answered(held, path, {name, _context, call}) when name in @searches,
    do: %{held | searches: Map.put(held.searches, path, call)}

  defp search_answered(held, _path, _call), do: held

  # The dialog of a row action is filled from its row when it opens, and emptied
  # when the action has run.
  defp prompted(held, action, values, {"prompt", %{"recordId" => id}, _call}) when is_binary(id),
    do: %{held | prompts: Map.put(held.prompts, action, %{record_id: id, values: values || %{}})}

  defp prompted(held, action, _values, _call),
    do: %{held | prompts: Map.delete(held.prompts, action)}

  # --- what the server owns ----------------------------------------------------

  defp owned(%{"updateDataModel" => %{"value" => value} = update} = message, held) do
    case segments(update["path"]) do
      [] when is_map(value) ->
        gone = for key <- held.keys -- Map.keys(value), key not in @held, do: {key, nil}
        owned = value |> Map.drop(@held) |> Enum.sort() |> Enum.concat(gone)
        held = %{held | keys: Map.keys(value)}

        {written, held} = Enum.flat_map_reduce(owned, held, &root(&1, update["surfaceId"], &2))
        {reopened, held} = reopened(value, update["surfaceId"], held)
        {drafts, held} = drafts(value, update["surfaceId"], held)
        {panes, held} = panes(value, update["surfaceId"], held)
        {written ++ reopened ++ drafts ++ panes, held}

      ["query" | path] when is_map(value) ->
        query_outputs(value, path, update["surfaceId"], held)

      ["context"] when is_map(value) ->
        context(value, update["surfaceId"], held)

      _path ->
        {[message], held}
    end
  end

  defp owned(message, held), do: {[message], held}

  defp root({"query", %{} = value}, surface_id, held),
    do: query_outputs(value, [], surface_id, held)

  defp root({"context", %{} = value}, surface_id, held), do: context(value, surface_id, held)

  defp root({"records", value}, surface_id, held) do
    {messages, records} = record_writes(value, held.records, surface_id)
    {messages, %{held | records: records}}
  end

  defp root({key, value}, surface_id, held),
    do: {[Encoder.update_data_model(surface_id, "/" <> key, value)], held}

  # A refresh that finds the same rows, in the same order, writes only the rows
  # that changed (`/records/<index>`, `/records/<table>/<index>`); anything else
  # — ids moved, a row gone or added, a value that is not such a list (a table
  # that could not be read, see `AshA2ui.ReadErrors`) — keeps the
  # whole-array write.
  defp record_writes(value, before, surface_id) when is_list(value) do
    if same_rows?(before[nil], value) do
      {Enum.map(row_diffs(value, before[nil], "/records"), fn {path, row} ->
         Encoder.update_data_model(surface_id, path, row)
       end), value}
    else
      {[Encoder.update_data_model(surface_id, "/records", value)], %{nil => value}}
    end
  end

  defp record_writes(value, before, surface_id) when is_map(value) do
    whole? =
      Enum.any?(value, fn {table, rows} ->
        not (is_list(rows) and same_rows?(before[table], rows))
      end)

    if whole? do
      {[Encoder.update_data_model(surface_id, "/records", value)], value}
    else
      {messages, _} =
        Enum.flat_map_reduce(Enum.sort(value), nil, fn {table, rows}, _ ->
          {Enum.map(row_diffs(rows, before[table], "/records/#{table}"), fn {path, row} ->
             Encoder.update_data_model(surface_id, path, row)
           end), nil}
        end)

      {messages, value}
    end
  end

  defp record_writes(value, _before, surface_id),
    do: {[Encoder.update_data_model(surface_id, "/records", value)], %{}}

  # Rows are comparable when both sides are lists of maps with equal `id`
  # sequences. Two empty lists are comparable and write nothing.
  defp same_rows?(value, before) when is_list(value) and is_list(before),
    do:
      list_of_maps?(value) and list_of_maps?(before) and
        Enum.map(value, & &1["id"]) == Enum.map(before, & &1["id"])

  defp same_rows?(_, _), do: false

  defp list_of_maps?(rows), do: Enum.all?(rows, &is_map/1)

  defp row_diffs(value, before, base) do
    for {row, index} <- Enum.with_index(value),
        row != Enum.at(before, index),
        do: {"#{base}/#{index}", row}
  end

  # The form of a page about one record (`AshA2ui.ContextForm`) whose record
  # can be read again. No other data model has an open panel.
  defp reopened(model, surface_id, %{panel: nil} = held) do
    case opened(get_in(model, ["ui", "panel"])) do
      nil ->
        {[], held}

      panel ->
        messages =
          for path <- [["form"], ["select"], ["ui", "intent"], ["ui", "panel"]],
              value = get_in(model, path),
              do: Encoder.update_data_model(surface_id, "/" <> Enum.join(path, "/"), value)

        {messages, filled(%{held | panel: panel}, model["form"])}
    end
  end

  defp reopened(_model, _surface_id, held), do: {[], held}

  # The drafts of an editable document are a person's, until the document
  # cannot be read: then they are emptied with it, and filled when it is back.
  defp drafts(model, surface_id, held) do
    unread = unread(model["document"])

    messages =
      for name <- Enum.uniq(unread ++ held.unread),
          key <- ["document", "document_check"],
          value = get_in(model, ["ui", key, name]),
          do: Encoder.update_data_model(surface_id, "/ui/#{key}/#{name}", value)

    {messages, %{held | unread: unread}}
  end

  # Whether a document pane is drawn: the server's word, from what the person
  # asked for and whether there is a document (`AshA2ui.DocumentPane`).
  defp panes(model, surface_id, held) do
    panes = get_in(model, ["ui", "documents"]) || %{}

    messages =
      for {name, state} <- Enum.sort(panes),
          {key, now} <- Enum.sort(state),
          now != get_in(held.panes, [name, key]),
          do: Encoder.update_data_model(surface_id, "/ui/documents/#{name}/#{key}", now)

    {messages, %{held | panes: panes}}
  end

  defp unread(documents) do
    for {name, %{"error" => error}} when error not in [nil, ""] <- documents || %{}, do: name
  end

  # One query's state, or the states of the queries of a surface with several
  # tables, by the table's name.
  defp query_outputs(value, path, surface_id, held) do
    before = get_path(held.query, path)
    held = %{held | query: put_path(held.query, path, value)}

    messages =
      if path == [] and not is_binary(value["search"]) do
        for {table, state} <- Enum.sort(value),
            message <- results(state, before[table], "/query/#{table}", surface_id),
            do: message
      else
        results(value, before, Enum.join(["/query" | path], "/"), surface_id)
      end

    {messages, held}
  end

  defp get_path(query, []), do: query || %{}
  defp get_path(query, [key | rest]), do: get_path((query || %{})[key], rest)

  defp results(state, before, path, surface_id) do
    before = before || %{}
    gone = for key <- Map.keys(before) -- Map.keys(state), do: {key, nil}

    for {key, value} <- Enum.sort(state) ++ gone, key not in @controls, value != before[key] do
      Encoder.update_data_model(surface_id, "#{path}/#{key}", value)
    end
  end

  # A selection that stands is not written again: the search beside it may be
  # half typed.
  defp context(value, surface_id, held) do
    messages =
      for {name, state} <- Enum.sort(value),
          {key, now} <- Enum.sort(state),
          key != "search",
          now != get_in(held.context, [name, key]),
          do: Encoder.update_data_model(surface_id, "/context/#{name}/#{key}", now)

    {messages, %{held | context: value}}
  end

  # --- what a person has open --------------------------------------------------

  # An option list that was searched is searched again, for the same words.
  defp searched(ui, held, opts) do
    messages =
      for {path, call} <- Enum.sort(held.searches),
          {:ok, answer} <- [ActionHandler.handle(ui, call, opts)],
          %{"updateDataModel" => %{"path" => ^path}} = message <- answer,
          do: message

    {messages, held}
  end

  defp panel(_ui, _surface_id, %{panel: panel} = held, _opts)
       when panel == nil or panel.mode == "create",
       do: {[], held}

  defp panel(ui, surface_id, held, opts) do
    case ActionHandler.refresh_panel(ui, held.panel.mode, held.panel.record_id, opts) do
      :unknown ->
        {[], held}

      :gone ->
        messages = ActionHandler.close_gone_panel(ui, opts)
        {messages, track(held, messages)}

      {:view, record} ->
        {[Encoder.update_data_model(surface_id, "/ui/panel/record", record)], held}

      {:edit, edit} ->
        edit(edit, surface_id, held)
    end
  end

  defp edit(edit, surface_id, held) do
    now = Map.drop(edit.form, edit.lock)

    latest =
      Map.filter(now, fn {field, value} ->
        is_map_key(held.latest, field) or value != held.form[field]
      end)

    # A value that the form has and that may no longer be read is taken out of it.
    withdrawn =
      for field <- edit.hidden -- held.withdrawn,
          held.form[field] != nil or held.latest[field] != nil,
          do: field

    emptied =
      for field <- withdrawn, message <- empty_field(field, edit, surface_id), do: message

    told =
      if latest == held.latest do
        []
      else
        value = %{"form" => latest, "select" => Map.take(edit.select, Map.keys(latest))}
        [Encoder.update_data_model(surface_id, "/ui/panel/latest", value)]
      end

    {emptied ++ told, %{held | latest: latest, withdrawn: withdrawn ++ held.withdrawn}}
  end

  defp empty_field(field, edit, surface_id) do
    select =
      if is_map_key(edit.select, field),
        do: [Encoder.update_data_model(surface_id, "/select/#{field}", edit.select[field])],
        else: []

    [Encoder.update_data_model(surface_id, "/form/#{field}", edit.form[field]) | select]
  end

  defp prompts(ui, surface_id, held, opts) do
    Enum.flat_map_reduce(Enum.sort(held.prompts), held, fn {action, prompt}, held ->
      case ActionHandler.refresh_prompt(ui, action, prompt.record_id, opts) do
        :unknown -> {[], held}
        :gone -> prompt_gone(ui, surface_id, action, prompt, held, opts)
        {:hidden, fields} -> prompt_hidden(surface_id, action, prompt, fields, held)
      end
    end)
  end

  defp prompt_gone(ui, surface_id, action, prompt, held, opts) do
    said = %{"recordId" => prompt.record_id, "message" => ActionHandler.gone_text(ui, opts)}

    {[
       Encoder.update_data_model(surface_id, "/prompt/values/#{action}", %{}),
       Encoder.update_data_model(surface_id, "/prompt/gone/#{action}", said)
     ], %{held | prompts: Map.delete(held.prompts, action)}}
  end

  defp prompt_hidden(surface_id, action, prompt, fields, held) do
    withdrawn = for field <- fields, prompt.values[field] not in [nil, ""], do: field
    values = Map.drop(prompt.values, withdrawn)

    {for(
       field <- withdrawn,
       do: Encoder.update_data_model(surface_id, "/prompt/values/#{action}/#{field}", "")
     ), put_in(held.prompts[action].values, values)}
  end

  # --- helpers -----------------------------------------------------------------

  defp surface_id([%{"updateDataModel" => %{"surfaceId" => id}} | _rest], _ui, _opts), do: id
  defp surface_id(_model, ui, opts), do: ResolvedView.resolve(ui, opts).surface_id

  defp segments(path) when path in [nil, "", "/"], do: []
  defp segments(path), do: path |> String.trim_leading("/") |> String.split("/")
end
