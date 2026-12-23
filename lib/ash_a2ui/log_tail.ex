defmodule AshA2ui.LogTail do
  @moduledoc """
  The `:log_tail` component (admin catalog 3.54): the newest lines of a log,
  with the ones that are written while the page is open.

      context :run do
        resource MyApp.Run
      end

      component :log_tail, :output do
        label "Output"
        source MyApp.RunLog
        context :run
        limit 500
        follow true
      end

  The lines come from an `AshA2ui.LogTail.Source`, read as the surface's actor
  and tenant. With a `context`, the source is asked only while something is
  selected there.

  ## New lines

  `AshA2ui.LiveRenderer` subscribes to the source's `topic/2` through the
  `Phoenix.PubSub` of its `pubsub:` option. After writing a line, the host
  says so:

      AshA2ui.LogTail.broadcast(MyApp.PubSub, "run_log:" <> run_id)

  The message carries no line. The LiveView asks `tail/2` again, from the last
  cursor, as its own actor, and sends what the component then holds to
  `/log_tail/<name>` and nowhere else. Several messages within
  `refresh_debounce_ms` are one read.

  A `Phoenix.Endpoint` broadcast on the topic does the same, since it names its
  topic. Any other message does not, and refreshes the whole surface.

  A surface that is pinned to an instant (`AshA2ui.AsOf`), or drawn without
  PubSub, is not live, and says so.

  ## What is bounded

  `limit` is how many lines are kept, on the server and in the browser; older
  ones go as newer ones come. A line is cut at #{4000} characters, and
  says so.

  ## What the reader is told

  `follow true` keeps the newest line in view until the reader scrolls up.
  `follow false` opens the log at its first line and leaves it there. Text is
  drawn as text: nothing in a line is markup.

  A log that has no lines, one that could not be read, lines that are
  malformed, a log that nothing is selected for, and a log that is not live are
  each said in words. When newer lines cannot be read, the ones already shown
  stay, under words that say that some may be missing.

  ## The wire

  The state is at `/log_tail/<name>`, and only surfaces with a log tail have
  it:

      %{
        "status" => "ok",        # "none" | "empty" | "failed"
        "live" => true,
        "readout" => "Live: new lines appear here",
        "notices" => [%{"text" => "..."}],
        "lines" => [
          %{
            "at" => "2026-10-17T14:03:05Z",
            "level" => "warning",
            "levelText" => "Warning",
            "source" => "worker 2",
            "text" => "Retrying in 5 s"
          }
        ]
      }

  On the basic catalog the state also has `"block"`, the same lines as one
  block of preformatted text.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.{AsOf, Component, ContextRunner, Encoder, Experience, L10n, Masked}
  alias AshA2ui.{ResolvedView, Tape, World}

  require Logger

  @max_text 4000
  @default_limit 500
  @max_limit 5000

  @levels %{
    "debug" => msg("Debug"),
    "info" => msg("Info"),
    "notice" => msg("Notice"),
    "warning" => msg("Warning"),
    "error" => msg("Error"),
    "critical" => msg("Critical"),
    "alert" => msg("Alert"),
    "emergency" => msg("Emergency")
  }

  @typedoc "A `:log_tail` component, resolved."
  @type t :: %{
          name: atom,
          component: Component.t(),
          source: module,
          context: atom | nil,
          limit: pos_integer,
          follow: boolean,
          path: String.t()
        }

  @typedoc """
  What a transport keeps between two reads: the lines shown, and where to go
  on.
  """
  @type held :: %{lines: [map], cursor: String.t() | nil, unreadable: non_neg_integer}

  @doc "The most lines a `limit` may keep."
  @spec max_limit() :: pos_integer
  def max_limit, do: @max_limit

  @doc "The reserved data-model path of a log tail's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/log_tail/#{name}"

  if Code.ensure_loaded?(Phoenix.PubSub) do
    @doc """
    Says on `topic` that its log has newer lines (see the moduledoc). `pubsub`
    is the `Phoenix.PubSub` server.
    """
    @spec broadcast(atom, String.t()) :: :ok | {:error, term}
    def broadcast(pubsub, topic) when is_binary(topic),
      do: Phoenix.PubSub.broadcast(pubsub, topic, {__MODULE__, topic})
  end

  @doc false
  # The resolved `:log_tail` components of a surface.
  @spec resolve([Component.t()]) :: [t]
  def resolve(components) do
    for %{name: :log_tail} = component <- components do
      name = Component.key(component)

      %{
        name: name,
        component: component,
        source: component.source,
        context: component.context,
        limit: component.limit || @default_limit,
        follow: component.follow != false,
        path: data_path(name)
      }
    end
  end

  # --- reading ------------------------------------------------------------------

  @doc """
  Reads every log tail of the surface for one render: `%{name => state}`, the
  states as they go to `/log_tail/<name>`. `selected` is the surface's context
  selection (`AshA2ui.ContextRunner.selected/2`); `opts` carries `:actor`,
  `:tenant`, `:as_of` and `:locale`, and `follow_logs: true` from a transport
  that subscribes to `topics/2`.
  """
  @spec load_all(ResolvedView.t(), map, keyword) :: %{atom => map}
  def load_all(%ResolvedView{log_tails: tails} = view, selected, opts) do
    Map.new(tails, fn tail ->
      opts = World.for_component(opts, tail)

      state =
        if selected?(tail, selected) do
          {_outcome, held} = read(tail, view, selected, nil, opts)
          state(held, tail, view, live?(tail, view, selected, opts), opts)
        else
          none(tail, view, opts)
        end

      {tail.name, state}
    end)
  end

  @doc """
  The topics the surface's log tails follow now: `%{name => topic}`. Empty
  for a surface pinned to an instant, and without the log tails whose context
  has nothing selected or whose source names no topic.
  """
  @spec topics(module | Spark.Dsl.t(), keyword) :: %{atom => String.t()}
  def topics(ui, opts) do
    view = ResolvedView.resolve(ui, opts)
    selected = ContextRunner.selected(view, opts[:context_state])

    for tail <- view.log_tails,
        topic = topic(tail, view, selected, World.for_component(opts, tail)),
        into: %{},
        do: {tail.name, topic}
  end

  @doc """
  Reads what is new in the log tail `name`, after what is `held` (`nil` reads
  the whole tail): what to hold now, and the messages to send.

  When the read fails, what is held stays, and the state that is sent says so
  over the lines that were there. The state is always written whole: a
  renderer that bound `/log_tail/<name>` may not see a write below it.
  """
  @spec follow(module | Spark.Dsl.t(), atom, held | nil, keyword) :: {held | nil, [map]}
  def follow(ui, name, held, opts) do
    view = ResolvedView.resolve(ui, opts)
    selected = ContextRunner.selected(view, opts[:context_state])
    tail = Enum.find(view.log_tails, &(&1.name == name))

    if tail && selected?(tail, selected) do
      opts = World.for_component(opts, tail)

      case read(tail, view, selected, held, opts) do
        {:ok, held} ->
          state = state(held, tail, view, true, opts)
          {held, [Encoder.update_data_model(view.surface_id, tail.path, state)]}

        {:error, _nothing} ->
          state = interrupted(held, tail, view, opts)
          {held, [Encoder.update_data_model(view.surface_id, tail.path, state)]}
      end
    else
      {nil, []}
    end
  end

  @doc false
  # What to hold of a state that was sent by other means than `follow/4` (a
  # build, a refresh): its lines, with no cursor to go on from.
  @spec drawn(map) :: held
  def drawn(%{"lines" => lines}), do: %{lines: lines, cursor: nil, unreadable: 0}

  defp interrupted(%{lines: [_ | _] = lines}, tail, view, opts) do
    text = L10n.t(view.l10n, msg("New lines could not be read. Some may be missing here."))

    state = %{
      base("failed", true, opts, view)
      | "notices" => [%{"text" => text}],
        "lines" => lines
    }

    put_block(state, tail, view)
  end

  defp interrupted(_no_lines, tail, view, opts), do: state(nil, tail, view, true, opts)

  @doc false
  # What a log tail says when nothing read it (an encoder called without the
  # values a build loads): that it could not be read, never that it is empty.
  @spec unread(t, ResolvedView.t()) :: map
  def unread(tail, view), do: state(nil, tail, view, false, [])

  @doc false
  # The words the admin catalog's element writes itself, translated.
  @spec strings(L10n.t()) :: map
  def strings(l10n) do
    count = [count: "%{count}"]

    %{
      "unavailable" => L10n.t(l10n, msg("This log could not be read.")),
      "newest" => L10n.t(l10n, msg("Show the newest line")),
      "added" => L10n.t(l10n, msg("New lines: %{count}"), count)
    }
  end

  defp selected?(%{context: nil}, _selected), do: true

  defp selected?(%{context: context}, selected),
    do: match?(%{value: value} when is_binary(value) and value != "", selected[context])

  defp live?(tail, view, selected, opts),
    do: opts[:follow_logs] == true and topic(tail, view, selected, opts) != nil

  defp topic(tail, view, selected, opts) do
    if selected?(tail, selected) and not AsOf.pinned?(opts) do
      case call(tail, :topic, view, selected, opts, []) do
        {:ok, topic} when is_binary(topic) and topic != "" -> topic
        {:ok, nil} -> nil
        {:ok, _other} -> failed(tail, "topic/2", "it returned something else than it must")
        :error -> nil
      end
    end
  end

  # `{:ok, held}`, or `{:error, nil}`.
  defp read(tail, view, selected, held, opts) do
    cursor = held && held.cursor

    with {:ok, {:ok, %{lines: lines} = answer}} when is_list(lines) <-
           call(tail, :tail, view, selected, opts, limit: tail.limit, cursor: cursor),
         {:ok, next} <- cursor(Map.get(answer, :cursor)) do
      before = if cursor, do: held, else: %{lines: [], unreadable: 0}
      newest = Enum.take(lines, -tail.limit)
      read = for line <- newest, read = line(line, view.l10n), do: read

      {:ok,
       %{
         lines: Enum.take(before.lines ++ read, -tail.limit),
         cursor: next,
         unreadable: before.unreadable + length(newest) - length(read)
       }}
    else
      :error -> {:error, nil}
      {:ok, {:error, reason}} -> {:error, failed(tail, "tail/2", inspect(reason))}
      _malformed -> {:error, failed(tail, "tail/2", "it returned something else than it must")}
    end
  end

  defp cursor(cursor) when is_binary(cursor) or is_nil(cursor), do: {:ok, cursor}
  defp cursor(_other), do: :malformed

  defp context(tail, view, selected) do
    %{
      name: tail.name,
      surface_id: view.surface_id,
      contexts: Map.new(view.context_order, &{&1, get_in(selected, [&1, :value])})
    }
  end

  defp source_opts(opts),
    do: [actor: opts[:actor], tenant: opts[:tenant], as_of: opts[:as_of], locale: opts[:locale]]

  defp call(tail, function, view, selected, opts, more) do
    case World.source_opt(opts, tail.source) do
      {:ok, world} ->
        asked = Keyword.merge(source_opts(opts) ++ more, world)
        {:ok, apply(tail.source, function, [context(tail, view, selected), asked])}

      {:error, reason} ->
        failed(tail, "#{function}/2", reason)
        :error
    end
  catch
    kind, reason ->
      failed(tail, "#{function}/2", Exception.format(kind, reason, __STACKTRACE__))
      :error
  end

  defp failed(tail, function, reason) do
    Logger.error("log tail #{inspect(tail.name)}: #{inspect(tail.source)}.#{function}: #{reason}")

    nil
  end

  # --- one line -------------------------------------------------------------------

  defp line(%{text: text} = line, l10n) do
    with text when is_binary(text) <- text(text, l10n),
         at when is_binary(at) <- at(Map.get(line, :at)) do
      {level, level_text} = level(Map.get(line, :level), l10n)

      %{
        "at" => at,
        "level" => level,
        "levelText" => level_text,
        "source" => text(Map.get(line, :source), l10n) || "",
        "text" => text
      }
    end
  end

  defp line(_not_a_line, _l10n), do: nil

  # A value the reader may not see says so; anything but text is nothing.
  defp text(value, l10n) do
    cond do
      Masked.masked?(value) -> Masked.text(l10n)
      is_binary(value) -> value |> String.replace_invalid() |> cut(l10n)
      true -> nil
    end
  end

  # Bytes first: a line of megabytes is not counted through.
  defp cut(text, _l10n) when byte_size(text) <= @max_text, do: text

  defp cut(text, l10n) do
    case String.split_at(text, @max_text) do
      {text, ""} ->
        text

      {kept, _rest} ->
        kept <> " " <> L10n.t(l10n, msg("[cut: this line is longer]"))
    end
  end

  defp at(nil), do: ""
  defp at(%DateTime{} = at), do: AsOf.to_param(at)
  defp at(_not_an_instant), do: nil

  defp level(nil, _l10n), do: {"", ""}
  defp level(:warn, l10n), do: level("warning", l10n)
  defp level(level, l10n) when is_atom(level), do: level |> Atom.to_string() |> level(l10n)

  defp level(level, l10n) do
    known = is_binary(level) && String.downcase(level)

    case @levels do
      %{^known => words} -> {known, L10n.t(l10n, words)}
      _not_known -> {"", text(level, l10n) || ""}
    end
  end

  # --- the state --------------------------------------------------------------------

  defp none(tail, view, opts) do
    notice = %{"text" => L10n.t(view.l10n, msg("Nothing is selected to show the log of."))}
    put_block(%{base("none", false, opts, view) | "notices" => [notice]}, tail, view)
  end

  defp state(nil, tail, view, live?, opts) do
    notice = %{"text" => L10n.t(view.l10n, msg("This log could not be read."))}
    put_block(%{base("failed", live?, opts, view) | "notices" => [notice]}, tail, view)
  end

  defp state(held, tail, view, live?, opts) do
    status = if held.lines == [] and held.unreadable == 0, do: "empty", else: "ok"

    put_block(
      %{
        base(status, live?, opts, view)
        | "lines" => held.lines,
          "notices" => notices(held, tail, view.l10n)
      },
      tail,
      view
    )
  end

  defp base(status, live?, opts, view) do
    %{
      "status" => status,
      "live" => live?,
      "readout" => readout(status, live?, opts, view.l10n),
      "notices" => [],
      "lines" => []
    }
  end

  # Away from the live world (`AshA2ui.World`) "live" would say the wrong thing.
  defp readout("none", _live?, _opts, _l10n), do: ""

  defp readout(_status, live?, opts, l10n) do
    case {live?, opts[:world], opts[:as_of]} do
      {true, nil, _as_of} -> L10n.t(l10n, msg("Live: new lines appear here"))
      {true, _world, _as_of} -> L10n.t(l10n, msg("New lines appear here"))
      {false, nil, nil} -> L10n.t(l10n, msg("Not live: open the page again for newer lines"))
      {false, _world, nil} -> L10n.t(l10n, msg("Open the page again for newer lines"))
      {false, _world, as_of} -> Tape.readout(as_of, &Tape.format/1, l10n)
    end
  end

  defp notices(%{lines: [], unreadable: 0}, _tail, l10n),
    do: [%{"text" => L10n.t(l10n, msg("This log has no lines yet."))}]

  defp notices(held, tail, l10n) do
    kept =
      msg_plural(
        "Only the newest line is kept here.",
        "Only the newest %{count} lines are kept here."
      )

    broken =
      msg_plural(
        "%{count} line could not be read and is left out.",
        "%{count} lines could not be read and are left out."
      )

    for {true, words, count} <- [
          {length(held.lines) >= tail.limit, kept, tail.limit},
          {held.unreadable > 0, broken, held.unreadable}
        ],
        do: %{"text" => L10n.tn(l10n, words, count)}
  end

  # --- the basic catalog's block ----------------------------------------------------

  defp put_block(state, _tail, view) do
    if Experience.admin?(view), do: state, else: Map.put(state, "block", block(state["lines"]))
  end

  # Its Text reads Markdown, so the lines go in a fence that is longer than
  # any run of backticks in them: nothing a line says can end it. A line break
  # inside a line is indented, so that it cannot pass for a line of the log.
  defp block([]), do: ""

  defp block(lines) do
    body = Enum.map_join(lines, "\n", &block_line/1)

    longest =
      ~r/`+/
      |> Regex.scan(body)
      |> Enum.map(fn [run] -> byte_size(run) end)
      |> Enum.max(&>=/2, fn -> 0 end)

    fence = String.duplicate("`", max(longest + 1, 3))
    Enum.join([fence, body, fence], "\n")
  end

  defp block_line(line) do
    [line["at"], line["levelText"], line["source"], line["text"]]
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("  ")
    |> String.replace(~r/\r\n|\r|\n/, "\n    ")
  end
end
