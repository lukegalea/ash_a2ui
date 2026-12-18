defmodule AshA2ui.LiveRenderer.Scheduler do
  @max_reads 4

  @moduledoc """
  The LiveView's work, off its process: writes on one surface apply in send
  order (one serial lane), reads run beside them (up to `#{@max_reads}`) and
  are re-run when a write lands first, and a superseded read's writes are
  dropped.

  Pure: no Phoenix, no process. The LiveRenderer pushes jobs and, in its
  `handle_async` hook, marks them done.
  """

  @enforce_keys []
  defstruct next_seq: 0,
            reads: %{},
            delivered: %{},
            serial_waiting: :queue.new(),
            serial_running: nil,
            write_seq: 0

  @typedoc """
  What a job is known by: the caller's own term (the LiveView uses tuples such
  as `{:ash_a2ui, :model, {:surface, name}, n}`). Only equality matters here.
  """
  @type key :: term()

  @typedoc """
  What runs, and what is waiting. A read entry stays in `reads` from push to
  done (started or waiting), so `superseded?/2` sees queued ones too.
  """
  @opaque t :: %__MODULE__{
            next_seq: non_neg_integer(),
            reads: %{key() => read_entry()},
            delivered: %{term() => non_neg_integer()},
            serial_waiting: :queue.queue(),
            serial_running: %{key: key(), kind: :write | :model, fun: (map -> term)} | nil,
            write_seq: non_neg_integer()
          }

  @type read_entry :: %{
          required(:seq) => non_neg_integer(),
          required(:scope) => term,
          required(:fun) => (map -> term),
          required(:write_seq) => non_neg_integer(),
          required(:started?) => boolean
        }

  @type start :: {:start, key(), :read | :write | :model, (map -> term)}

  @doc "Nothing has been pushed yet."
  @spec new() :: t
  def new, do: %__MODULE__{}

  @doc """
  The lane a call's action runs in: the searches run beside the writes and
  are re-run when a write lands first; everything else applies in send
  order.
  """
  @spec lane(atom | String.t()) :: :read | :write
  def lane(name)
      when name in [:query, :option_search, :context_search] or
             name in ~w(query option_search context_search),
      do: :read

  def lane(_name), do: :write

  @doc """
  Pushes a job. Returns the scheduler and the jobs to `start_async` now: a
  read, while fewer than `#{@max_reads}` are in flight; a write or a model
  rebuild, when the serial lane is free. Jobs never wait for a lane of the
  other kind.
  """
  @spec push(t, :read | :write | :model, key(), term, (map -> term)) :: {t, [start]}
  def push(%__MODULE__{} = t, kind, key, scope, fun) when kind in [:read, :write, :model] do
    seq = t.next_seq
    entry = %{seq: seq, scope: scope, fun: fun, write_seq: t.write_seq, started?: false}

    case kind do
      :read ->
        t = put_in(t.reads[key], entry)
        {t, starts} = admit_reads(%{t | next_seq: seq + 1})
        {t, starts}

      serial_kind when serial_kind in [:write, :model] ->
        t = %{t | next_seq: seq + 1}

        if t.serial_running do
          waiting = :queue.in({key, serial_kind, fun}, t.serial_waiting)
          running = %{t | serial_waiting: waiting}
          {running, []}
        else
          running = %{t | serial_running: %{key: key, kind: serial_kind, fun: fun}}
          start = {:start, key, serial_kind, fun}
          {running, [start]}
        end
    end
  end

  @doc """
  A read delivered. Starts as many queued reads as the lane has room for.
  """
  @spec done(t, :read, key()) :: {t, [start]}
  def done(%__MODULE__{} = t, :read, key) do
    delivered =
      case t.reads[key] do
        %{scope: scope, seq: seq} -> Map.update(t.delivered, scope, seq, &max(&1, seq))
        _gone -> t.delivered
      end

    t = %{t | reads: Map.delete(t.reads, key), delivered: delivered}
    admit_reads(t)
  end

  # The serial job delivered. `write?` says whether it was a `:write` — the
  # scheduler bumps write_seq on one, so reads that started before it are
  # stale? and get re-run. A finished serial job starts the next one.
  @spec done(t, :serial, key()) :: {t, [start], boolean}
  def done(%__MODULE__{} = t, :serial, key) do
    running = t.serial_running
    write? = running != nil and running.key == key and running.kind == :write
    t = %{t | serial_running: nil, write_seq: if(write?, do: t.write_seq + 1, else: t.write_seq)}
    t = reprice_reads(t)

    case :queue.out(t.serial_waiting) do
      {:empty, _waiting} ->
        {t, [], write?}

      {{:value, {key, kind, fun}}, waiting} ->
        t = %{t | serial_waiting: waiting, serial_running: %{key: key, kind: kind, fun: fun}}
        {t, [{:start, key, kind, fun}], write?}
    end
  end

  # A write landing prices every read that has not started yet at the new
  # write_seq — they were pushed before it, so they re-read after it. Reads
  # already in flight keep their price: they are `stale?/2`.
  defp reprice_reads(t) do
    reads =
      Map.new(t.reads, fn {key, entry} ->
        if entry.started?,
          do: {key, entry},
          else: {key, %{entry | write_seq: t.write_seq}}
      end)

    %{t | reads: reads}
  end

  defp admit_reads(%__MODULE__{} = t) do
    in_flight = Enum.count(t.reads, fn {_key, entry} -> entry.started? end)
    room = @max_reads - in_flight

    if room <= 0 do
      {t, []}
    else
      {to_start, t} =
        t.reads
        |> Enum.reject(fn {_key, entry} -> entry.started? end)
        |> Enum.sort_by(fn {_key, entry} -> entry.seq end)
        |> Enum.split(room)
        |> then(fn {to_start, _rest} ->
          keys = MapSet.new(Enum.map(to_start, &elem(&1, 0)))

          {to_start,
           %{
             t
             | reads:
                 Map.new(t.reads, fn {key, entry} ->
                   if MapSet.member?(keys, key),
                     do: {key, %{entry | started?: true}},
                     else: {key, entry}
                 end)
           }}
        end)

      {t, Enum.map(to_start, fn {key, entry} -> {:start, key, :read, entry.fun} end)}
    end
  end

  @doc """
  Whether a newer read of the same scope is in flight or waiting, or has already been delivered:
  this one's writes are already out of date, and only its response should be pushed. Reads run
  beside each other, so the older of two can be the one that finishes last.
  """
  @spec superseded?(t, key()) :: boolean
  def superseded?(%__MODULE__{} = t, key) do
    case t.reads[key] do
      %{scope: scope, seq: seq} ->
        Map.get(t.delivered, scope, -1) > seq or
          Enum.any?(t.reads, fn {other_key, entry} ->
            other_key != key and entry.scope == scope and entry.seq > seq
          end)

      _gone ->
        false
    end
  end

  @doc """
  Whether a write landed while this read was in flight: it must be re-run —
  pushed again — rather than applied.
  """
  @spec stale?(t, key()) :: boolean
  def stale?(%__MODULE__{} = t, key) do
    case t.reads[key] do
      %{write_seq: write_seq} -> write_seq != t.write_seq
      _gone -> false
    end
  end
end
