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

  A surface declares either a `layout` or a `document_pane`, never both.
  """

  alias AshA2ui.Layout.Column
  alias AshA2ui.Label
  alias Spark.Dsl.Extension

  defstruct [:name, :columns, __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom(), columns: [AshA2ui.Layout.Column.t()]}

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

  @doc """
  The layout's column ids: `layout_<name>_<column>`, the anchors the
  manifest marks as tabs (`l.tab.<column>`).
  """
  def column_id(%__MODULE__{name: name}, %Column{name: column}), do: "layout_#{name}_#{column}"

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
