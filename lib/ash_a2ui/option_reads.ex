defmodule AshA2ui.OptionReads do
  @moduledoc false
  # The reads behind every searchable option list and every picked option:
  # a relationship select's, a pick_existing nested form's, a scoped prompt
  # field's and an editable document's record choice. One source shape:
  #
  #     %{destination: module, option_label: atom, option_value: atom,
  #       option_sort: atom, option_limit: pos_integer, search_fields: [atom],
  #       read_action: atom | nil,                       # optional
  #       scope: %{read_action: atom, record_argument: atom}}  # optional
  #
  # Every read runs with the caller's actor, tenant and authorize? opts; the
  # client contributes only a search text or a value, never a filter.

  import Ash.Expr
  require Ash.Query

  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.ReaderQuery

  @doc false
  # The allowlisted search: a case-insensitive contains over the source's
  # `search_fields` (OR'd), sorted by `option_sort` and capped at
  # `option_limit`. An empty search returns the first page. Entries are
  # `%{"label" => _, "value" => _}` strings.
  @spec search(map, String.t(), keyword, Ash.Resource.record() | nil) ::
          {:ok, [map]} | {:error, term}
  def search(source, search, ash_opts, row \\ nil) do
    query =
      source
      |> option_query(ash_opts, row)
      |> apply_search(source.search_fields, search)
      |> ReaderQuery.sort([{source.option_sort, :asc}])
      |> Ash.Query.limit(source.option_limit)

    case Ash.read(query) do
      {:ok, records} -> {:ok, Enum.map(records, &AshA2ui.Info.option_entry(&1, source))}
      {:error, error} -> {:error, error}
    end
  end

  @doc false
  # The record behind one picked value: an authorized read, so a value the
  # actor cannot read (or one outside the row's scope) is `:not_found`.
  @spec fetch(map, term, keyword, Ash.Resource.record() | nil) ::
          {:ok, Ash.Resource.record()} | :not_found | {:error, term}
  def fetch(source, value, ash_opts, row \\ nil) do
    query =
      source
      |> option_query(ash_opts, row)
      |> Ash.Query.filter(^ReaderQuery.ref(source.option_value) == ^value)
      |> Ash.Query.limit(1)

    case Ash.read(query) do
      {:ok, [record]} -> {:ok, record}
      {:ok, []} -> :not_found
      {:error, error} -> {:error, error}
    end
  end

  @doc false
  # The records behind several picked values in one authorized read, keyed
  # by their option value as a string. A value the actor cannot read is
  # simply absent. Values that do not cast to the option value's type are
  # dropped before the read.
  @spec fetch_all(map, [String.t()], keyword) ::
          {:ok, %{String.t() => Ash.Resource.record()}} | {:error, term}
  def fetch_all(_source, [], _ash_opts), do: {:ok, %{}}

  def fetch_all(source, values, ash_opts) do
    case castable(source, values) do
      [] ->
        {:ok, %{}}

      cast ->
        query =
          source
          |> option_query(ash_opts, nil)
          |> Ash.Query.filter(^ReaderQuery.ref(source.option_value) in ^cast)

        case Ash.read(query) do
          {:ok, records} ->
            {:ok,
             Map.new(records, fn record ->
               {AshA2ui.Info.option_entry(record, source)["value"], record}
             end)}

          {:error, error} ->
            {:error, error}
        end
    end
  end

  defp castable(source, values) do
    case ResourceInfo.attribute(source.destination, source.option_value) do
      %{type: type, constraints: constraints} ->
        Enum.flat_map(values, &cast_value(type, &1, constraints))

      nil ->
        values
    end
  end

  defp cast_value(type, value, constraints) do
    case Ash.Type.cast_input(type, value, constraints) do
      {:ok, cast} when not is_nil(cast) -> [cast]
      _invalid -> []
    end
  end

  defp apply_search(query, _fields, ""), do: query
  defp apply_search(query, [], _search), do: query

  defp apply_search(query, fields, search) do
    ci_search = Ash.CiString.new(search)

    condition =
      fields
      |> Enum.map(&expr(contains(^ReaderQuery.ref(&1), ^ci_search)))
      |> Enum.reduce(&expr(^&2 or ^&1))

    Ash.Query.filter(query, ^condition)
  end

  # The destination's primary read; a named `read_action`; or, for a prompt
  # field scoped per row (prompt_options), the scope's read action with the
  # row's primary key as its record_argument.
  defp option_query(
         %{scope: %{read_action: action, record_argument: argument}} = source,
         ash_opts,
         row
       ) do
    AshA2ui.World.for_read(
      source.destination,
      action,
      %{argument => row_key(row)},
      destination_opts(source.destination, ash_opts)
    )
  end

  defp option_query(source, ash_opts, _row) do
    action =
      Map.get(source, :read_action) ||
        ResourceInfo.primary_action!(source.destination, :read).name

    AshA2ui.World.for_read(
      source.destination,
      action,
      %{},
      destination_opts(source.destination, ash_opts)
    )
  end

  defp destination_opts(destination, ash_opts) do
    Keyword.put(ash_opts, :domain, ResourceInfo.domain(destination) || ash_opts[:domain])
  end

  defp row_key(nil), do: nil

  defp row_key(record) do
    [key | _rest] = ResourceInfo.primary_key(record.__struct__)
    Map.get(record, key)
  end
end
