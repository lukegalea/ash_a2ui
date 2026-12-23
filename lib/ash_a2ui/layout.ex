defmodule AshA2ui.Layout do
  @moduledoc """
  Work surfaces: a `layout` places two or three columns of existing
  components side by side (the `layout` DSL entity, admin catalog 3.13).

      a2ui do
        context :candidate do
          resource MyApp.Candidate
          picker false
        end

        component :table do
          row_actions [:confirm, :reject, :escalate]
        end

        component :detail, :pair do
          context :candidate
          fields [:staged_name, :golden_name]
        end

        component :detail, :evidence do
          context :candidate
          fields [:explanation_text]
        end

        layout :review do
          column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
          column :record, weight: 2, expanded: true, components: [:pair]
          column :evidence, weight: 1, min: 280, collapse: true, components: [:evidence]
        end
      end

  The columns hold root ids the encoder already builds for the placed
  components (`:table`, `:detail`, `:report` — a component inside a
  declared `section` contributes its wrapper's `section_<key>`), so a
  layout never introduces a second rendering path. Exactly one column is
  `expanded`; columns are never equal. The admin renderer's breakpoints —
  by container width: one column below 48rem, two from 48rem, three from
  64rem — are tokens on the split element
  (`--ash-admin-split-medium`, `--ash-admin-split-wide`). A column's list
  declares `display :compact` so it stays a grid beside its record.

  Selection stays in the address (`?ctx[<context>]=<id>`); layout state is
  not persisted — it follows the container, so a reload keeps the
  selection and resets the active column to the expanded one. A saved set
  saves the query and the selected context, never layout state. A layout
  whose columns name the activation context opens on the column that names
  it until something is selected (`splitView.listColumn`).

  ## Rows

  A layout may have a second row of columns, below the first (`row: 2`,
  admin catalog 3.50):

      layout :review do
        column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
        column :record, weight: 2, expanded: true, components: [:pair]
        column :history, row: 2, weight: 2, components: [:events]
        column :totals, row: 2, weight: 1, components: [:counts]
      end

  Each row is divided by its own columns, so the two rows need not line up.
  A row has two or three columns; with two rows, a row may also be one
  column over the full width. One column is `expanded` in the whole layout.
  On a narrow container there is one tab strip over every column, in the
  order they are declared. A layout without `row` is one row, and encodes
  as it did before rows.

  A surface declares either a `layout` or a `document_pane`, never both.

  ## The shape of a page

  A page is read and decided on, or it is watched, and the two want their
  window used differently. `page_flow` on the surface says which (admin
  catalog 3.72):

      a2ui do
        page_flow :page

        layout :review do
          column :record, weight: 2, expanded: true, purpose: :evidence, components: [:pair]
          column :decision, weight: 1, purpose: :act, components: [:verdict]
        end
      end

    * `:page`: the page scrolls, and nothing in it has a scrollbar of its own
      from top to bottom. A matrix, a graph's table, a log and a table are as
      tall as what they hold, whatever height a theme gives them elsewhere.
      What is wider than the page still scrolls from side to side, in its own
      frame, so that the page does not.
    * `:fit`: the page fills its window, or the box that it scrolls in, and
      each column scrolls by itself. Without a `layout` the body of the page is
      the one that scrolls. In a window that is too small to be divided
      (`--ash-admin-fit-min-width`, 48rem, and `--ash-admin-fit-min-height`,
      24rem, which is also what a browser's zoom makes of a larger one) the page
      scrolls as `:page` does.
    * Without it: the page scrolls, and each component keeps its own height.

  A `document_pane` follows the window by itself, so a surface that has one takes
  no `page_flow`; and a `section_nav` goes through a page that scrolls, so it is
  not for `:fit`. The basic catalog does not read `page_flow`.

  A column may say its `purpose`: `:act`, where the reader decides, `:evidence`,
  what they decide it by, or `:watch`, what they keep an eye on. It changes how
  much the column stands out and nothing else. For each there are the tokens
  `--ash-admin-pane-<purpose>-ground`, `-padding`, `-edge` (the width of its
  line) and `-edge-color`. Their defaults draw what a column without a purpose
  has: no ground, no padding and no line.
  """

  alias AshA2ui.Label
  alias AshA2ui.Layout.Column
  alias Spark.Dsl.Extension

  defstruct [:name, :columns, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom(), columns: [AshA2ui.Layout.Column.t()]}

  @typedoc "How a page uses its window: it scrolls, or it fills it."
  @type page_flow :: :page | :fit

  @typedoc "What a column is for."
  @type purpose :: :act | :evidence | :watch

  @typedoc "A behavior a column carries beyond its components (`presets/0`)."
  @type preset :: :retained_inspector

  @doc "The values of a surface's `page_flow`."
  @spec page_flows() :: [page_flow]
  def page_flows, do: [:page, :fit]

  @doc "The values of a column's `purpose`."
  @spec purposes() :: [purpose]
  def purposes, do: [:act, :evidence, :watch]

  # What a layout column keeps (admin catalog 3.86): a `retained_inspector`
  # keeps its children mounted and its box reserved while the record it will
  # show is read.
  def presets, do: [:retained_inspector]

  @doc """
  The `layout` entity of `resource_or_ui_module`, or `nil` when it declares
  none.
  """
  @spec layout(module | Spark.Dsl.t()) :: t() | nil
  def layout(resource_or_ui_module) do
    if spark_module?(resource_or_ui_module) do
      resource_or_ui_module
      |> Extension.get_entities([:a2ui])
      |> Enum.find(&is_struct(&1, __MODULE__))
    else
      nil
    end
  end

  # A `LiveRenderer` whose `:ui` is no Spark module (a static page) has no
  # layout.
  defp spark_module?(dsl) when is_map(dsl), do: true

  defp spark_module?(module) do
    is_atom(module) and not is_nil(module) and Code.ensure_loaded?(module) and
      function_exported?(module, :spark_dsl_config, 0)
  end

  @doc """
  The column's label: its `label`, else the humanized name. Translated in
  the metadata domain like a field's `label`.
  """
  def label(%Column{label: nil, name: name}, _l10n), do: Label.humanize(name)
  def label(%Column{label: label}, l10n) when is_binary(label), do: Label.translate(l10n, label)

  @doc false
  # The components with the `world` of the column that holds them: a column's
  # `world :live` is that of everything in it.
  @spec put_worlds([AshA2ui.Component.t()], t() | nil) :: [AshA2ui.Component.t()]
  def put_worlds(components, nil), do: components

  def put_worlds(components, %__MODULE__{columns: columns}) do
    live = for %{world: :live, components: keys} <- columns, key <- keys, do: key

    Enum.map(components, fn component ->
      if AshA2ui.Component.key(component) in live,
        do: %{component | world: :live},
        else: component
    end)
  end

  @doc """
  The layout's column ids: `layout_<name>_<column>`, the anchors the
  manifest marks as tabs (`l.tab.<column>`).
  """
  def column_id(%__MODULE__{name: name}, %Column{name: column}), do: "layout_#{name}_#{column}"

  @doc """
  The columns of each row, top row first; inside a row they keep the
  declared order.
  """
  @spec rows(t()) :: [[Column.t()]]
  def rows(%__MODULE__{columns: columns}) do
    columns
    |> Enum.group_by(& &1.row)
    |> Enum.sort_by(fn {row, _columns} -> row end)
    |> Enum.map(fn {_row, columns} -> columns end)
  end

  @doc """
  The expanded column, or the first when none declares `expanded: true`
  (the verifier forbids that shape; this keeps the reader total).
  """
  def expanded_column(%__MODULE__{columns: [first | _]} = layout) do
    Enum.find(layout.columns, first, & &1.expanded)
  end

  @doc """
  The context the split view's `activateOn` binds: the first named across
  the columns, in declaration order.
  """
  def activate_context(%__MODULE__{} = layout) do
    layout.columns |> Enum.flat_map(& &1.contexts) |> List.first()
  end
end
