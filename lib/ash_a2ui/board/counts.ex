defmodule AshA2ui.Board.Counts do
  @moduledoc """
  Behaviour of a board's `counts_source`: the totals of many cells from one
  call.

  A board reads a page and a count per cell (`AshA2ui.Board`). On a board of
  24 cells that is 24 counts on every render. `counts_source` replaces them
  with one call for all the cells:

      component :table, :board do
        display :board
        query :board_query

        sections do
          scope_by :stage
          swimlanes_by :agent_role
          counts_source MyApp.TaskCounts
        end
      end

  Without `counts_source` each cell keeps its own `Ash.count/2`.

  ## Example

  One statement, one filtered count per cell, read as the reader:

      defmodule MyApp.TaskCounts do
        @behaviour AshA2ui.Board.Counts

        # An aggregate is named by an atom, and this board has six cells.
        @names [:c1, :c2, :c3, :c4, :c5, :c6]

        @impl true
        def counts(resource, cells, opts) do
          read_opts = Keyword.take(opts, [:actor, :tenant, :as_of])

          named = Enum.zip(@names, cells)

          counted =
            resource
            |> Ash.Query.for_read(opts[:read_action], %{}, read_opts)
            |> Ash.aggregate!(
              for {name, cell} <- named, do: {name, :count, query: [filter: cell.filter]}
            )

          Map.new(named, fn {name, cell} -> {cell.key, Map.fetch!(counted, name)} end)
        end
      end

  ## What the source must do

    * **Count only what the reader may read.** A count is data: "3 open
      cases" tells a reader about three rows. Nothing here can check it. Run
      every read as `opts[:actor]` and `opts[:tenant]`, at `opts[:as_of]`,
      through the action the cells are read with (`opts[:read_action]`), and
      leave authorization on. A total kept in a cache or a summary table
      must be kept per audience.
    * **Answer for every cell it is given**, and only with whole numbers of
      zero or more. A cell with no rows is `0`; leave a cell out only when
      its count is not known.
    * Return quickly: it is called on every render and refresh of the board.

  ## What is not known is said

  A cell is drawn as `0` only when the source said `0`. When the source
  raises, exits or throws, returns `{:error, reason}` or something that is
  not a map, leaves a cell out, gives a value that is not a whole number of
  zero or more, or counts fewer rows than the cell shows, the total reads
  "Not known", and so does the total of every row and column the cell is
  in. The reason is logged, not shown.

  ## When the source is asked

  Only for cells as the board opens them. A cell the reader has narrowed
  (search, filters, ranges or a preset) is counted with its own
  `Ash.count/2`, since the source is not told what narrows it. A cell whose
  `require_context` is not met is neither read nor counted.
  """

  require Logger

  alias AshA2ui.{ContextRunner, ResolvedView}

  @typedoc """
  One cell to count: its runtime name, and the equality filters its rows are
  read with (the lane, the swimlane, and the selected contexts of the
  table's `context_filter`), as a keyword filter.
  """
  @type cell :: %{key: String.t(), filter: [{atom, term}]}

  @doc """
  The number of rows in each of `cells` of `resource`, by the cell's `key`.

  `opts` holds `:actor`, `:tenant`, `:as_of` (`nil` for now) and
  `:read_action`, the read action the cells' rows come from. In a world that is
  not the live one `:world` is that world, and a module is only asked when it is
  an `AshA2ui.World.Source`; else its totals are not known.
  """
  @callback counts(resource :: module, cells :: [cell], opts :: keyword) ::
              %{String.t() => non_neg_integer} | {:error, term}

  @doc false
  # `tables` with the total of each cell the source was asked for at
  # `:source_total` (`{:known, count}` or `:unknown`), which
  # `AshA2ui.QueryRunner.run/5` uses in place of its own count. `params_of`
  # gives a table's query params. Tables without a source come back as they
  # are.
  @spec put_totals(
          ResolvedView.t(),
          [table],
          (table -> AshA2ui.QueryRunner.params() | nil),
          ContextRunner.selected(),
          keyword
        ) :: [table]
        when table: ResolvedView.table() | ResolvedView.t()
  def put_totals(view, tables, params_of, selected, opts) do
    totals =
      tables
      |> Enum.flat_map(&asked(view, &1, params_of, selected))
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.reduce(%{}, fn {{_source, _resource, _action, world} = read, cells}, totals ->
        opts = if world == :live, do: Keyword.delete(opts, :world), else: opts
        Map.merge(totals, ask(read, cells, opts))
      end)

    Enum.map(tables, fn table ->
      case Map.fetch(totals, table.name) do
        {:ok, total} -> Map.put(table, :source_total, total)
        :error -> table
      end
    end)
  end

  # The cells of a board that declares `world :live` are asked for apart.
  defp asked(view, %{section: %{counts_source: source}} = table, params_of, selected) do
    with true <- opening?(params_of.(table)),
         {:ok, filter} <- ContextRunner.table_scope(view, table, selected) do
      read = {source, table.resource, table.read_action, table.component.world}
      [{read, %{key: table.name, filter: filter}}]
    else
      _narrowed_or_unmet -> []
    end
  end

  defp asked(_view, _table, _params_of, _selected), do: []

  defp opening?(%{search: "", filters: [], ranges: [], preset: nil}), do: true
  defp opening?(_params), do: false

  defp ask({source, resource, read_action, _world}, cells, opts) do
    source_opts = [
      actor: opts[:actor],
      tenant: opts[:tenant],
      as_of: opts[:as_of],
      read_action: read_action
    ]

    counts =
      case AshA2ui.World.source_opt(opts, source) do
        {:ok, world} -> call(source, resource, cells, Keyword.merge(source_opts, world))
        {:error, reason} -> failed(source, reason)
      end

    Map.new(cells, &{&1.key, total(counts, source, &1.key)})
  end

  # The host's code: whatever it does, the board is drawn and says so.
  defp call(source, resource, cells, opts) do
    case source.counts(resource, cells, opts) do
      %{} = counts when not is_struct(counts) -> counts
      {:error, reason} -> failed(source, inspect(reason))
      _other -> failed(source, "it did not return a map of counts")
    end
  rescue
    error -> failed(source, Exception.format(:error, error, __STACKTRACE__))
  catch
    kind, reason -> failed(source, Exception.format(kind, reason, __STACKTRACE__))
  end

  defp total(:failed, _source, _key), do: :unknown

  defp total(counts, source, key) do
    case counts do
      %{^key => count} when is_integer(count) and count >= 0 ->
        {:known, count}

      %{^key => _other} ->
        log(source, "its count for #{key} is not a whole number of zero or more")
        :unknown

      _left_out ->
        log(source, "it gave no count for #{key}")
        :unknown
    end
  end

  defp failed(source, reason) do
    log(source, reason)
    :failed
  end

  defp log(source, reason),
    do: Logger.error("Board counts of #{inspect(source)} are not known: #{reason}")
end
