defmodule AshA2ui.Verifiers.VerifySurfaceLayout do
  @moduledoc """
  Verifies at compile time that `layout` entities (see `AshA2ui.Layout`)
  are sound:

    * a surface declares at most one layout,
    * a layout has two or three columns,
    * exactly one column is `expanded: true`,
    * column names are unique and lowercase identifiers (they appear in
      component ids `layout_<name>_<column>` and anchors `l.tab.<column>`),
    * every `components` entry is the name of a `:table`, `:detail` or
      `:report` component on the surface, and no component sits in two
      columns,
    * every `contexts` entry names a declared context, in at most one
      column,
    * the expanded column is not `collapse: true`,
    * a surface declares either a `layout` or a `document_pane`, never
      both.
  """

  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/
  @placeable ~w(table detail report chart)a

  @impl true
  def verify(dsl_state) do
    module = Verifier.get_persisted(dsl_state, :module)
    entities = Verifier.get_entities(dsl_state, [:a2ui])
    layouts = Enum.filter(entities, &is_struct(&1, AshA2ui.Layout))
    panes = Enum.filter(entities, &is_struct(&1, AshA2ui.DocumentPane))

    cond do
      layouts != [] and panes != [] ->
        {:error,
         error(
           module,
           hd(layouts),
           "a surface declares either a layout or a document_pane, never both"
         )}

      length(layouts) > 1 ->
        {:error, error(module, Enum.at(layouts, 1), "a surface declares at most one layout")}

      true ->
        case Enum.find_value(layouts, &layout_error(&1, entities, module)) do
          nil -> :ok
          %DslError{} = e -> {:error, e}
        end
    end
  end

  defp layout_error(layout, entities, module) do
    columns = layout.columns

    cond do
      length(columns) < 2 or length(columns) > 3 ->
        error(module, layout, "a layout has two or three columns, got #{length(columns)}")

      Enum.count(columns, & &1.expanded) != 1 ->
        error(module, layout, "exactly one column must set `expanded: true`")

      names_error(columns, module, layout) ->
        names_error(columns, module, layout)

      true ->
        Enum.find_value(columns, &column_error(&1, columns, entities, module))
    end
  end

  defp names_error(columns, module, layout) do
    names = Enum.map(columns, & &1.name)
    duplicates = names -- Enum.uniq(names)

    cond do
      duplicates != [] ->
        error(module, layout, "column names must be unique: #{inspect(Enum.uniq(duplicates))}")

      bad = Enum.find(names, &(not Regex.match?(@name, Atom.to_string(&1)))) ->
        error(
          module,
          layout,
          "column names must be lowercase identifiers ([a-z][a-z0-9_]*): #{inspect(bad)}"
        )

      true ->
        nil
    end
  end

  defp column_error(column, columns, entities, module) do
    component_keys =
      for %AshA2ui.Component{} = c <- entities,
          c.name in @placeable,
          key = AshA2ui.Component.key(c),
          do: key

    cond do
      column.expanded and column.collapse ->
        error(module, column, "the expanded column cannot collapse")

      Enum.uniq(column.components) != column.components ->
        error(module, column, "a component appears twice in one column")

      unknown = Enum.find(column.components, &(&1 not in component_keys)) ->
        error(
          module,
          column,
          "component #{inspect(unknown)} is not a declared :table, :detail, :report or :chart component on this surface"
        )

      shared = shared_component(column, columns) ->
        error(module, column, "component #{inspect(shared)} is already placed in another column")

      true ->
        context_error(column, columns, entities, module)
    end
  end

  defp context_error(column, columns, entities, module) do
    cond do
      unknown_context = Enum.find(column.contexts, &(not context?(entities, &1))) ->
        error(module, column, "context #{inspect(unknown_context)} is not a declared context")

      shared_context = shared_context(column, columns) ->
        error(
          module,
          column,
          "context #{inspect(shared_context)} is already placed in another column"
        )

      true ->
        nil
    end
  end

  defp shared_component(column, columns) do
    columns
    |> Enum.reject(&(&1.name == column.name))
    |> Enum.find_value(fn other ->
      shared =
        column.components
        |> MapSet.new()
        |> MapSet.intersection(MapSet.new(other.components))
        |> MapSet.to_list()

      case shared do
        [first | _] -> first
        [] -> nil
      end
    end)
  end

  defp shared_context(column, columns) do
    Enum.find_value(columns, fn other ->
      if other.name == column.name do
        nil
      else
        Enum.find(column.contexts, &(&1 in other.contexts))
      end
    end)
  end

  defp context?(entities, name) do
    Enum.any?(entities, &match?(%AshA2ui.Context{name: n} when n == name, &1))
  end

  defp error(module, entity, message) do
    path =
      case entity do
        %AshA2ui.Layout{name: name} -> [:a2ui, :layout, name]
        %AshA2ui.Layout.Column{name: name} -> [:a2ui, :layout, name]
      end

    DslError.exception(module: module, path: path, message: message)
  end
end
