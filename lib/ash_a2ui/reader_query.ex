defmodule AshA2ui.ReaderQuery do
  @moduledoc false
  # References and sorts a reader can learn from: what a table is filtered,
  # searched, sorted, scoped or grouped by. Ash applies field policies to a
  # query's fields only where they are input, and takes a plain `ref/1` or
  # `Ash.Query.sort/2` as the developer's own. A surface's queries are not:
  # which rows come back, and in what order, says what a hidden field holds.
  #
  # With these a field the reader may not see is nil to the query, and a
  # related record they may not read is not there. A condition of the
  # library's own (a primary key it just read) keeps the plain `ref/1`.

  alias Ash.Query.Exists
  alias Ash.Query.Ref

  require Ash.Query

  # Hydrated against the query's own resource when it is added to a query.
  @spec ref([atom], atom) :: struct
  def ref(path \\ [], field) when is_list(path) and is_atom(field),
    do: %Ref{attribute: field, relationship_path: path, input?: true}

  # A condition made with `ref/2`. An `exists` (`AshA2ui.World.related/3`) that
  # holds such a reference is asked by the reader too, so the related records
  # are the ones they may read. Ash forgets that of an `exists` it is given, so
  # it is said again here. One without such a reference, as of a read action or
  # a world provider, is the host's own and is left as it is.
  @spec filter(Ash.Query.t(), term) :: Ash.Query.t()
  def filter(query, condition) do
    case Ash.Query.filter(query, ^condition) do
      %{filter: %Ash.Filter{} = filter} = filtered ->
        %{filtered | filter: Ash.Filter.map(filter, &asked/1)}

      unfiltered ->
        unfiltered
    end
  end

  defp asked(%Exists{} = exists) do
    expr = Ash.Filter.map(exists.expr, &asked/1)
    {:halt, %{exists | expr: expr, input?: exists.input? or reader?(expr)}}
  end

  defp asked(other), do: other

  defp reader?(expr) do
    expr
    |> Ash.Filter.flat_map(fn
      %Ref{input?: true} -> [true]
      %Exists{input?: true} -> [true]
      _other -> []
    end)
    |> Enum.any?()
  end

  # `Ash.Query.sort_input/2` takes only public fields, and a surface may
  # declare a private one, so the sorts are added and then marked as input.
  @spec sort(Ash.Query.t(), keyword) :: Ash.Query.t()
  def sort(query, sorts) do
    before = length(query.sort)
    sorted = Ash.Query.sort(query, sorts)
    added = Enum.to_list(before..(length(sorted.sort) - 1)//1)

    %{sorted | sort_input_indices: sorted.sort_input_indices ++ added}
  end
end
