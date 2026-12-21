defmodule AshA2ui.LiveRenderer.SchedulerTest do
  use ExUnit.Case, async: true

  alias AshA2ui.LiveRenderer.Scheduler

  defp fun, do: fn _inputs -> :ok end

  test "writes run one at a time in push order" do
    t = Scheduler.new()

    {t, [{:start, key1, :write, _}]} = Scheduler.push(t, :write, {:k, 1}, :main, fun())
    {t, []} = Scheduler.push(t, :write, {:k, 2}, :main, fun())
    {t, []} = Scheduler.push(t, :write, {:k, 3}, :main, fun())

    {t, [{:start, key2, :write, _}], true} = Scheduler.done(t, :serial, key1)
    assert key2 == {:k, 2}

    {t, [{:start, key3, :write, _}], true} = Scheduler.done(t, :serial, key2)
    assert key3 == {:k, 3}

    {_t, [], true} = Scheduler.done(t, :serial, key3)
  end

  test "reads run four at a time and never wait for a serial job" do
    t = Scheduler.new()
    {_t, [{:start, _serial_key, :write, _}]} = Scheduler.push(t, :write, {:k, 1}, :main, fun())

    {t, starts} =
      Enum.reduce(1..6, {t, []}, fn n, {t, acc} ->
        {t, starts} = Scheduler.push(t, :read, {:r, n}, {:q, n}, fun())
        {t, acc ++ starts}
      end)

    # Four start at once, while a write is running; the fifth and sixth wait.
    assert [
             {:start, {:r, 1}, :read, _},
             {:start, {:r, 2}, :read, _},
             {:start, {:r, 3}, :read, _},
             {:start, {:r, 4}, :read, _}
           ] = starts

    # One read done: the fifth starts.
    {t, [{:start, {:r, 5}, :read, _}]} = Scheduler.done(t, :read, {:r, 1})

    # The sixth needs two done.
    {t, [{:start, {:r, 6}, :read, _}]} = Scheduler.done(t, :read, {:r, 2})
    {_t, []} = Scheduler.done(t, :read, {:r, 5})
  end

  test "a serial job never starts while another runs" do
    t = Scheduler.new()
    {t, [{:start, key1, :write, _}]} = Scheduler.push(t, :write, {:k, 1}, :main, fun())
    {t, []} = Scheduler.push(t, :model, {:m, 1}, :main, fun())

    {t, [{:start, key2, :model, _}], true} = Scheduler.done(t, :serial, key1)
    assert key2 == {:m, 1}
    {_t, [], false} = Scheduler.done(t, :serial, key2)
  end

  test "stale? flips on a write completion, not a model completion" do
    # A model rebuild completes while a read is in flight: not stale.
    t = Scheduler.new()
    {t, [{:start, model_key, :model, _}]} = Scheduler.push(t, :model, {:m, 1}, :main, fun())
    {t, [{:start, read_key, :read, _}]} = Scheduler.push(t, :read, {:r, 1}, {:q, 1}, fun())
    {t, [], false} = Scheduler.done(t, :serial, model_key)
    assert Scheduler.stale?(t, read_key) == false

    # A write completes while a read is in flight: stale.
    t = Scheduler.new()
    {t, [{:start, read_key, :read, _}]} = Scheduler.push(t, :read, {:r, 1}, {:q, 1}, fun())
    {t, [{:start, write_key, :write, _}]} = Scheduler.push(t, :write, {:k, 1}, :main, fun())
    assert Scheduler.stale?(t, read_key) == false, "not stale before the write lands"
    {t, [], true} = Scheduler.done(t, :serial, write_key)
    assert Scheduler.stale?(t, read_key) == true, "a write that landed first makes the read stale"
  end

  test "a read queued before a write is repriced: not stale once it starts after the write" do
    t = Scheduler.new()
    # Five reads: four start, the fifth queues.
    {t, starts} =
      Enum.reduce(1..5, {t, []}, fn n, {t, acc} ->
        {t, starts} = Scheduler.push(t, :read, {:r, n}, {:q, n}, fun())
        {t, acc ++ starts}
      end)

    assert Enum.count(starts) == 4
    {t, [{:start, write_key, :write, _}]} = Scheduler.push(t, :write, {:k, 1}, :main, fun())

    # The write lands: the read that is still queued is repriced at the new
    # write_seq, so it starts current once the lane has room.
    {t, [], true} = Scheduler.done(t, :serial, write_key)
    {t, [{:start, {:r, 5}, :read, _}]} = Scheduler.done(t, :read, {:r, 1})
    assert Scheduler.stale?(t, {:r, 5}) == false

    # One that started before the write is stale, as it should be.
    assert Scheduler.stale?(t, {:r, 2}) == true
  end

  test "superseded? by scope" do
    t = Scheduler.new()
    {t, [{:start, key1, :read, _}]} = Scheduler.push(t, :read, {:r, 1}, {:q, 7}, fun())

    # Fill the read lane, then queue a newer read of the same scope.
    {t, _starts} =
      Enum.reduce(2..4, {t, []}, fn n, {t, acc} ->
        {t, starts} = Scheduler.push(t, :read, {:r, n}, {:q, n}, fun())
        {t, acc ++ starts}
      end)

    {t, []} = Scheduler.push(t, :read, {:r, 5}, {:q, 7}, fun())
    assert Scheduler.superseded?(t, key1) == true, "a newer read of the same scope supersedes it"

    # A read of another scope does not supersede it.
    assert Scheduler.superseded?(t, {:r, 3}) == false

    # The newer one of its scope is delivered first: the older, finishing last, is still the
    # superseded one, its writes are out of date. Reads run beside each other, so this order
    # happens (an Archived tab's query, then the All tab's reset: the first one is the slow one).
    {t, _} = Scheduler.done(t, :read, {:r, 5})
    assert Scheduler.superseded?(t, key1) == true

    # A read of the scope pushed after that is a newer one: the delivered older is not its
    # business, and it is current.
    {t, []} = Scheduler.push(t, :read, {:r, 6}, {:q, 7}, fun())
    assert Scheduler.superseded?(t, {:r, 6}) == false

    # Another scope's delivery supersedes nothing here.
    {t, _} = Scheduler.done(t, :read, {:r, 3})
    assert Scheduler.superseded?(t, {:r, 6}) == false
  end
end
