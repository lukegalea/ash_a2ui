defmodule AshA2ui.Tape do
  @moduledoc """
  The `:tape` component (admin catalog 3.52): a timeline the reader moves
  along to see the surface as it was.

      component :tape, :releases do
        label "Releases"
        source MyApp.ReleaseTape
        window {:hours, 24}
        live_end? true
      end

  The tape owns no time of its own. Moving it writes `?as_of=` in the
  address, the same parameter a link or `AshA2ui.TimeScrubber` writes, and
  `AshA2ui.LiveRenderer`'s `time_travel: true` rebuilds the surface at that
  moment. A LiveRenderer that draws a surface with a tape and does not set
  `time_travel: true` is a compile-time warning: the tape would move nothing.

  ## The window

  `window {:hours, 24}` covers the last 24 hours (`:minutes`, `:hours`,
  `:days` or `:weeks`). Without it the source's `window/2` says what the
  tape covers (see `AshA2ui.Tape.Source`).

  `live_end? true` says that the tape runs up to the present: its right-hand
  end is then "Now", and moving there returns to the live page. Without it,
  and when the window ended some time ago, the right-hand end is the moment
  the window ends at, like any other.

  ## What the reader is told

  A track is drawn only for a window that covers some time. The rest is said
  in words: a window that covers none, one that could not be read, moments
  that could not be read, moments outside the window, no moments at all, and
  a surface that shows a moment outside the window.

  ## The wire

  The state is at `/tape/<name>`, and only surfaces with a tape have it:

      %{
        "status" => "ok",            # "empty" | "failed": no track
        "from" => "2026-10-16T14:00:00Z",
        "to" => "2026-10-17T14:00:00Z",
        "asOf" => "",                # the moment shown, "" for now
        "liveEnd" => true,
        "readout" => "Live: now",
        "input" => "",               # the basic catalog's date and time field
        "notices" => [%{"text" => "No moments are marked in this window."}],
        "marks" => [
          %{
            "at" => "2026-10-17T09:30:00.123456Z",
            "label" => "Release 12",
            "description" => "",
            "tone" => "info",
            "when" => "2026-10-17 09:30 UTC"
          }
        ]
      }

  The `"tape"` action carries `%{"component" => name, "at" => instant}`, or
  `"now" => true`. The instant is read by `AshA2ui.AsOf.parse/1`, as the
  address is; one that cannot be read is refused, never taken for now. On a
  transport other than the LiveRenderer, `requested/1` reads the action and
  the host moves its own address.
  """

  import AshA2ui.Gettext, only: [msg: 1, msg_plural: 2]

  alias AshA2ui.AsOf
  alias AshA2ui.L10n
  alias AshA2ui.Masked
  alias AshA2ui.ResolvedView
  alias AshA2ui.World

  require Logger

  @steps 1000

  @units [:minutes, :hours, :days, :weeks]

  @typedoc """
  One moment on the tape. `tone` is one of `AshA2ui.RowLayout.tones/0`;
  anything else is drawn as `:neutral`.
  """
  @type mark :: %{
          required(:at) => DateTime.t(),
          required(:label) => String.t(),
          optional(:tone) => atom,
          optional(:description) => String.t()
        }

  @typedoc "A `:tape` component, resolved."
  @type t :: %{
          name: atom,
          component: AshA2ui.Component.t(),
          source: module,
          window: {atom, pos_integer} | nil,
          live_end?: boolean,
          path: String.t()
        }

  @doc "The units a `window` may be given in."
  @spec units() :: [atom]
  def units, do: @units

  @doc "The number of steps between the two ends of a timeline."
  @spec steps() :: pos_integer
  def steps, do: @steps

  @doc """
  Whether the end of a window is "now": at, after, or within a minute before
  the wall clock. A window is computed when the page is built and read a
  moment later, so one that ends "now" has ended a moment ago by then.
  """
  @spec live_end?(DateTime.t()) :: boolean
  def live_end?(to), do: DateTime.diff(DateTime.utc_now(), to, :second) < 60

  @doc """
  The position (`0..#{@steps}`) of an instant between `from` and `to`; `nil`
  (now) is the end. An instant outside the window is at the nearer end.

      iex> AshA2ui.Tape.position(~U[2026-01-06 00:00:00Z], ~U[2026-01-01 00:00:00Z], ~U[2026-01-11 00:00:00Z])
      500
  """
  @spec position(DateTime.t() | nil, DateTime.t(), DateTime.t()) :: non_neg_integer
  def position(nil, _from, _to), do: @steps

  def position(at, from, to) do
    span = max(DateTime.diff(to, from, :microsecond), 1)

    (DateTime.diff(at, from, :microsecond) * @steps / span)
    |> round()
    |> max(0)
    |> min(@steps)
  end

  @doc """
  The instant a position stands for. Within one step of one of `instants` it
  is that instant, exactly. The right-hand end is `to`, or `nil` (now) when
  `live?`.

      iex> AshA2ui.Tape.instant(500, ~U[2026-01-01 00:00:00Z], ~U[2026-01-11 00:00:00Z], [], false)
      ~U[2026-01-06 00:00:00.000000Z]
  """
  @spec instant(integer, DateTime.t(), DateTime.t(), [DateTime.t()], boolean) ::
          DateTime.t() | nil
  def instant(position, from, to, instants, live?)

  def instant(position, _from, to, _instants, live?) when position >= @steps,
    do: if(live?, do: nil, else: to)

  def instant(position, from, to, instants, _live?) do
    span = max(DateTime.diff(to, from, :microsecond), 1)
    at = DateTime.add(from, div(span * max(position, 0), @steps), :microsecond)
    step = max(div(span, @steps), 1)

    instants
    |> Enum.filter(&(abs(DateTime.diff(&1, at, :microsecond)) <= step))
    |> Enum.min_by(&abs(DateTime.diff(&1, at, :microsecond)), fn -> at end)
  end

  @doc "Where an instant is against a window: `:within`, `:before` or `:after`."
  @spec place(DateTime.t(), DateTime.t(), DateTime.t()) :: :within | :before | :after
  def place(at, from, to) do
    cond do
      DateTime.before?(at, from) -> :before
      DateTime.after?(at, to) -> :after
      true -> :within
    end
  end

  @doc "An instant in words, in UTC: `2026-10-17 14:03 UTC`."
  @spec format(DateTime.t()) :: String.t()
  def format(%DateTime{} = at) do
    at
    |> DateTime.shift_zone!("Etc/UTC")
    |> Calendar.strftime("%Y-%m-%d %H:%M UTC")
  end

  @doc "The moment a surface shows, in words: `nil` is now."
  @spec readout(DateTime.t() | nil, (DateTime.t() -> String.t()), L10n.t()) :: String.t()
  def readout(nil, _format, l10n), do: L10n.t(l10n, msg("Live: now"))

  def readout(at, format, l10n),
    do: L10n.t(l10n, msg("As of %{instant}"), instant: format.(at))

  @doc """
  The moment a `"tape"` action asks for, from its context: `{:ok, instant}`,
  `{:ok, nil}` for now, or `:error` when it names neither.
  """
  @spec requested(map) :: {:ok, DateTime.t() | nil} | :error
  def requested(%{"now" => true}), do: {:ok, nil}
  def requested(%{"at" => at}), do: AsOf.parse(at)
  def requested(_neither), do: :error

  @doc "The reserved data-model path of a tape's state."
  @spec data_path(atom) :: String.t()
  def data_path(name), do: "/tape/#{name}"

  @doc false
  # The resolved `:tape` components of a surface.
  @spec resolve([AshA2ui.Component.t()]) :: [t]
  def resolve(components) do
    for %{name: :tape} = component <- components do
      name = AshA2ui.Component.key(component)

      %{
        name: name,
        component: component,
        source: component.source,
        window: component.window,
        live_end?: component.live_end?,
        path: data_path(name)
      }
    end
  end

  @doc """
  Reads every tape of the surface for one render: `%{name => state}`, the
  states as they go to `/tape/<name>`. `selected` is the surface's context
  selection (`AshA2ui.ContextRunner.selected/2`); `opts` carries `:actor`,
  `:tenant`, `:as_of` and `:locale`.
  """
  @spec load_all(ResolvedView.t(), map, keyword) :: %{atom => map}
  def load_all(%ResolvedView{tapes: tapes} = view, selected, opts) do
    Map.new(tapes, &{&1.name, load(&1, view, selected, opts)})
  end

  defp load(tape, view, selected, opts) do
    opts = World.for_component(opts, tape)

    case World.source_opt(opts, tape.source) do
      {:ok, world} ->
        load(tape, view, selected, opts, world)

      {:error, reason} ->
        failed(tape, "marks/2", reason)
        state(tape, :error, :error, opts, view.l10n)
    end
  end

  defp load(tape, view, selected, opts, world) do
    context = %{
      name: tape.name,
      surface_id: view.surface_id,
      contexts: Map.new(view.context_order, &{&1, get_in(selected, [&1, :value])})
    }

    source_opts =
      Keyword.merge(
        [
          actor: opts[:actor],
          tenant: opts[:tenant],
          as_of: opts[:as_of],
          locale: opts[:locale]
        ],
        world
      )

    state(
      tape,
      window(tape, context, source_opts),
      marks(tape, context, source_opts, view.l10n),
      opts,
      view.l10n
    )
  end

  @doc false
  # What a tape says when nothing read it (an encoder called without the
  # values a build loads): that it could not be read, never an empty track.
  @spec unread(t, L10n.t()) :: map
  def unread(tape, l10n), do: state(tape, :error, :error, [], l10n)

  # --- reading the source -------------------------------------------------------

  defp window(%{window: {unit, count}}, _context, _opts) do
    to = DateTime.utc_now()
    {:ok, DateTime.add(to, -count * seconds(unit), :second), to}
  end

  defp window(tape, context, opts) do
    case call(tape, :window, [context, opts]) do
      {:ok, {%DateTime{} = from, %DateTime{} = to}} -> {:ok, utc(from), utc(to)}
      {:ok, other} -> failed(tape, "window/2", returned(other))
      :error -> :error
    end
  end

  defp seconds(:minutes), do: 60
  defp seconds(:hours), do: 3600
  defp seconds(:days), do: 86_400
  defp seconds(:weeks), do: 604_800

  defp marks(tape, context, opts, l10n) do
    case call(tape, :marks, [context, opts]) do
      {:ok, marks} when is_list(marks) -> read_marks(marks, l10n)
      {:ok, other} -> failed(tape, "marks/2", returned(other))
      :error -> :error
    end
  end

  # Sorted newest first, with how many of the list were no moments.
  defp read_marks(marks, l10n) do
    read = for mark <- marks, read = read_mark(mark, l10n), do: read
    {:ok, Enum.sort_by(read, & &1.at, {:desc, DateTime}), length(marks) - length(read)}
  end

  defp read_mark(%{at: %DateTime{} = at} = mark, l10n) do
    case text(Map.get(mark, :label), l10n) do
      "" ->
        nil

      label ->
        %{
          at: utc(at),
          label: label,
          description: text(Map.get(mark, :description), l10n),
          tone: tone(Map.get(mark, :tone))
        }
    end
  end

  defp read_mark(_not_a_moment, _l10n), do: nil

  # A value the actor may not see says so; anything but text is nothing.
  defp text(value, l10n) do
    cond do
      Masked.masked?(value) -> Masked.text(l10n)
      is_binary(value) -> String.trim(value)
      true -> ""
    end
  end

  defp tone(tone), do: if(tone in AshA2ui.RowLayout.tones(), do: tone, else: :neutral)

  defp utc(at), do: DateTime.shift_zone!(at, "Etc/UTC")

  defp call(tape, function, args) do
    case apply(tape.source, function, args) do
      {:error, reason} -> failed(tape, "#{function}/2", inspect(reason))
      answer -> {:ok, answer}
    end
  rescue
    error -> failed(tape, "#{function}/2", Exception.format(:error, error, __STACKTRACE__))
  end

  # The shape only: what a source returned may hold what its reader may not see.
  defp returned(%module{}), do: "it returned a %#{inspect(module)}{}"
  defp returned(tuple) when is_tuple(tuple), do: "it returned a tuple of #{tuple_size(tuple)}"
  defp returned(nil), do: "it returned nil"
  defp returned(_other), do: "it returned something else than it must"

  defp failed(tape, function, reason) do
    Logger.error("tape #{inspect(tape.name)}: #{inspect(tape.source)}.#{function}: #{reason}")
    :error
  end

  # --- the state ------------------------------------------------------------------

  defp state(tape, window, marks, opts, l10n) do
    as_of = opts[:as_of]
    span = span(window)

    %{
      "status" => status(window, span),
      "from" => instant_text(window, 1),
      "to" => instant_text(window, 2),
      "asOf" => AsOf.to_param(as_of) || "",
      "liveEnd" => tape.live_end? and span != nil and live_end?(elem(span, 1)),
      "readout" => world_readout(as_of, opts[:world], l10n),
      "input" => input(as_of),
      "notices" =>
        Enum.map(notices(window, span, marks, as_of), &%{"text" => L10n.t(l10n, &1)}) ++
          unreadable(marks, l10n),
      "marks" => Enum.map(listed(marks), &wire(&1, span, l10n))
    }
  end

  # The window, when there is time in it to move along.
  defp span({:ok, from, to}), do: if(DateTime.before?(from, to), do: {from, to})
  defp span(:error), do: nil

  defp status(:error, _span), do: "failed"
  defp status(_window, nil), do: "empty"
  defp status(_window, _span), do: "ok"

  defp instant_text(:error, _index), do: ""
  defp instant_text(window, index), do: window |> elem(index) |> AsOf.to_param()

  # What the basic catalog's date and time field shows, in UTC.
  defp input(nil), do: ""
  defp input(as_of), do: as_of |> utc() |> Calendar.strftime("%Y-%m-%dT%H:%M")

  defp listed({:ok, marks, _unreadable}), do: marks
  defp listed(:error), do: []

  defp notices(window, span, marks, as_of) do
    window_notices(window, span) ++ shown_notices(span, as_of) ++ mark_notices(marks, span)
  end

  defp window_notices(:error, _span),
    do: [msg("The stretch of time this covers could not be read.")]

  defp window_notices(_window, nil),
    do: [msg("There is no time between the start and the end of this window.")]

  defp window_notices(_window, _span), do: []

  defp shown_notices(nil, _as_of), do: []
  defp shown_notices(_span, nil), do: []

  defp shown_notices({from, to}, as_of) do
    case place(as_of, from, to) do
      :within -> []
      :before -> [msg("The moment shown is before this window.")]
      :after -> [msg("The moment shown is after this window.")]
    end
  end

  defp mark_notices(:error, _span), do: [msg("The moments could not be read.")]
  defp mark_notices({:ok, [], 0}, nil), do: [msg("No moments are marked.")]
  defp mark_notices(_marks, nil), do: []

  defp mark_notices({:ok, marks, unreadable}, {from, to}) do
    if unreadable == 0 and not Enum.any?(marks, &(place(&1.at, from, to) == :within)),
      do: [msg("No moments are marked in this window.")],
      else: []
  end

  # A moment that could not be read is counted, never drawn.
  defp unreadable({:ok, _marks, count}, l10n) when count > 0 do
    words =
      msg_plural(
        "%{count} moment could not be read and is left out.",
        "%{count} moments could not be read and are left out."
      )

    [%{"text" => L10n.tn(l10n, words, count)}]
  end

  defp unreadable(_marks, _l10n), do: []

  defp wire(mark, span, l10n) do
    place = if span, do: place(mark.at, elem(span, 0), elem(span, 1))

    %{
      "at" => AsOf.to_param(mark.at),
      "label" => mark.label,
      "description" => mark.description,
      "tone" => Atom.to_string(mark.tone),
      "when" => when_text(format(mark.at), place, l10n)
    }
  end

  defp when_text(at, :before, l10n),
    do: L10n.t(l10n, msg("%{instant}, before this window"), instant: at)

  defp when_text(at, :after, l10n),
    do: L10n.t(l10n, msg("%{instant}, after this window"), instant: at)

  defp when_text(at, _within, _l10n), do: at

  # Away from the live world (`AshA2ui.World`) now is not live.
  defp world_readout(nil, %World{}, l10n), do: L10n.t(l10n, msg("Now"))
  defp world_readout(as_of, _world, l10n), do: readout(as_of, &format/1, l10n)

  @doc false
  # The words the admin catalog's element writes itself, translated.
  @spec strings(L10n.t(), World.t() | nil) :: map
  def strings(l10n, world \\ nil) do
    Map.new(
      [
        live: if(world, do: msg("Now"), else: msg("Live: now")),
        now: msg("Now"),
        returnToNow: msg("Return to now"),
        move: msg("Move through time"),
        moments: msg("Moments"),
        before: msg("before this window"),
        after: msg("after this window"),
        show: msg("Show this moment"),
        cancel: msg("Cancel"),
        showAll: msg("Show all moments"),
        unavailable: msg("This timeline could not be read.")
      ],
      fn {key, words} -> {Atom.to_string(key), L10n.t(l10n, words)} end
    )
    |> Map.put("asOf", L10n.t(l10n, msg("As of %{instant}"), instant: "%{instant}"))
    |> Map.put("preview", L10n.t(l10n, msg("Not shown yet: %{instant}"), instant: "%{instant}"))
  end
end
