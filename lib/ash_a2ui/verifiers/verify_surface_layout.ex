defmodule AshA2ui.Verifiers.VerifySurfaceLayout do
  @moduledoc """
  Verifies at compile time that `layout` entities (see `AshA2ui.Layout`)
  are sound:

    * a surface declares at most one layout,
    * a layout has one or two rows, numbered from 1, and a row has two or
      three columns (so at most six in all); with two rows, a row may also
      be one column,
    * exactly one column of the whole layout is `expanded: true`,
    * column names are unique and lowercase identifiers (they appear in
      component ids `layout_<name>_<column>` and anchors `l.tab.<column>`),
    * every `components` entry is the name of a `:table`, `:detail`,
      `:report`, `:chart`, `:tape`, `:receipt`, `:log_tail`, `:tree`, `:diff` or `:graph` component on the surface, and no
      component sits in two columns,
    * every `contexts` entry names a declared context, in at most one
      column,
    * the expanded column is not `collapse: true`,
    * a surface declares either a `layout` or a `document_pane`, never
      both,
    * a surface with a `document_pane`, which follows the window by itself,
      declares no `page_flow`,
    * and one with a `section_nav`, which goes through a page that scrolls,
      does not declare `page_flow :fit`.
  """

  use Spark.Dsl.Verifier

  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @name ~r/^[a-z][a-z0-9_]*$/
  @max_rows 2

  # The component kinds a column can hold. A kind joins this list in the
  # change that adds its component: `component_roots/1` in the encoder needs
  # a root id for it.
  @placeable ~w(table detail report chart tape receipt log_tail tree diff graph)a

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

      message = page_flow_message(Verifier.get_option(dsl_state, [:a2ui], :page_flow), entities) ->
        {:error, DslError.exception(module: module, path: [:a2ui, :page_flow], message: message)}

      true ->
        case Enum.find_value(layouts, &layout_error(&1, entities, module)) do
          nil -> :ok
          %DslError{} = e -> {:error, e}
        end
    end
  end

  defp page_flow_message(nil, _entities), do: nil

  defp page_flow_message(flow, entities) do
    cond do
      Enum.any?(entities, &is_struct(&1, AshA2ui.DocumentPane)) ->
        "a document_pane follows the window by itself, so a surface that has one takes no " <>
          "`page_flow`, got #{inspect(flow)}"

      flow == :fit and Enum.any?(entities, &is_struct(&1, AshA2ui.SectionNav)) ->
        "a section_nav goes through a page that scrolls, and one with `page_flow :fit` does not: " <>
          "use `page_flow :page`"

      true ->
        nil
    end
  end

  defp layout_error(layout, entities, module) do
    columns = layout.columns

    cond do
      rows_error(layout, module) ->
        rows_error(layout, module)

      Enum.count(columns, & &1.expanded) != 1 ->
        error(module, layout, "exactly one column must set `expanded: true`")

      names_error(columns, module, layout) ->
        names_error(columns, module, layout)

      true ->
        Enum.find_value(columns, &column_error(&1, columns, entities, module))
    end
  end

  defp rows_error(layout, module) do
    rows = AshA2ui.Layout.rows(layout)

    cond do
      high = Enum.find(layout.columns, &(&1.row > @max_rows)) ->
        error(module, high, "a layout has at most two rows, got `row: #{high.row}`")

      length(rows) == @max_rows ->
        Enum.find_value(rows, &row_error(&1, layout, module))

      layout.columns != [] and hd(layout.columns).row != 1 ->
        error(module, layout, "every column is in row 2: a layout's first row is row 1")

      length(layout.columns) not in 2..3 ->
        error(module, layout, "a layout has two or three columns, got #{length(layout.columns)}")

      true ->
        nil
    end
  end

  defp row_error([first | _] = columns, layout, module) do
    if length(columns) > 3 do
      error(
        module,
        layout,
        "a row of a layout has at most three columns, row #{first.row} has #{length(columns)}"
      )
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

      message = inspector_message(column, columns) ->
        error(module, column, message)

      Enum.uniq(column.components) != column.components ->
        error(module, column, "a component appears twice in one column")

      unknown = Enum.find(column.components, &(&1 not in component_keys)) ->
        error(
          module,
          column,
          "component #{inspect(unknown)} is not a declared :table, :detail, :report, :chart, :tape, :receipt, :log_tail, :tree, :diff or :graph component on this surface"
        )

      shared = shared_component(column, columns) ->
        error(module, column, "component #{inspect(shared)} is already placed in another column")

      true ->
        context_error(column, columns, entities, module)
    end
  end

  # What is wrong with a column as a retained inspector, or nil.
  defp inspector_message(column, columns) do
    cond do
      column.preset == :retained_inspector and length(column.contexts) != 1 ->
        "a preset :retained_inspector column names exactly one context"

      column.preset == :retained_inspector and column.collapse ->
        "a preset :retained_inspector column cannot collapse"

      preset_taken?(column, columns) ->
        "the layout already has a preset :retained_inspector column"

      true ->
        nil
    end
  end

  # The shared context is fine when a retained inspector is one of the two
  # columns that name it: the slot shows the context the list selects.
  defp slot_sharing?(column, columns) do
    column.preset == :retained_inspector or
      Enum.any?(columns, fn
        %AshA2ui.Layout.Column{preset: :retained_inspector, contexts: contexts} ->
          Enum.any?(contexts, &(&1 in column.contexts))

        _other ->
          false
      end)
  end

  defp preset_taken?(column, columns) do
    column.preset != nil and
      Enum.any?(columns, &(&1 != column and &1.preset == column.preset))
  end

  defp context_error(column, columns, entities, module) do
    cond do
      unknown_context = Enum.find(column.contexts, &(not context?(entities, &1))) ->
        error(module, column, "context #{inspect(unknown_context)} is not a declared context")

      # A retained inspector names the context whose value it shows; the
      # picker of that context lives in the list column beside it.
      shared = shared_context(column, columns) |> then(&(&1 && !slot_sharing?(column, columns))) ->
        error(
          module,
          column,
          "context #{inspect(shared)} is already placed in another column"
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
