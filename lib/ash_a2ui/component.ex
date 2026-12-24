defmodule AshA2ui.Component do
  @moduledoc """
  Target struct for the `component` DSL entity.

  FROZEN CONTRACT — parallel tracks code against these fields; do not change
  outside an integration commit.
  """

  # One key per option and entity of the `component` DSL entity (Spark sets
  # each by name), so the struct is as wide as the DSL. Narrowing it means
  # moving an option out of the public DSL.
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct [
    :name,
    :as,
    :label,
    :section,
    :section_note,
    :heading,
    :description,
    :footer_note,
    :footer_link,
    :fields,
    :resource,
    :read_action,
    :create_action,
    :update_action,
    :submit_label,
    :success_from,
    :action,
    :params,
    :param_placeholders,
    :query,
    :row_layout,
    :sections,
    :editable,
    :export,
    :primary_action,
    :row_link,
    :select_context,
    :row_opens,
    :context,
    :date_field,
    :end_date_field,
    :row_field,
    :column_field,
    :cell_field,
    :cell_mark,
    :cell_evidence,
    :cell_assurance,
    :cell_disagreement,
    :cell_receipt,
    :cell_sign,
    :granularity,
    :granularities,
    :type,
    :x,
    :y,
    :band,
    :rules,
    :events,
    :synthetic,
    :source,
    :window,
    :limit,
    :follow,
    :alert,
    :review_summary,
    :visible,
    :confirm_submit,
    :submit_working,
    :submit_failed,
    :cancel_link,
    submit_while_empty: true,
    pin_action_bar: false,
    cell_sign_words: [],
    simulated: false,
    live_end?: false,
    world: :current,
    lead: false,
    select_row: false,
    hide_when_empty: false,
    context_filter: [],
    require_context: [],
    context_record: [],
    hide_empty: [],
    no_record_text: nil,
    success_messages: [],
    row_actions: [],
    columns: [],
    bulk_actions: [],
    bulk_selection: :list,
    display: :list,
    column_order: :layout,
    nested_forms: [],
    groups: [],
    steps: [],
    __spark_metadata__: nil
  ]

  # `as` is an atom in the DSL; the per-section component copies
  # `AshA2ui.Sections.expand/2` produces carry their runtime string name.
  @type t :: %__MODULE__{
          name:
            :table
            | :form
            | :detail
            | :report
            | :chart
            | :tape
            | :receipt
            | :log_tail
            | :tree
            | :diff
            | :graph,
          as: atom | String.t() | nil,
          label: String.t() | nil,
          section: String.t() | nil,
          section_note: atom | nil,
          heading: String.t() | nil,
          description: String.t() | nil,
          footer_note: atom | nil,
          footer_link: [href: String.t(), label: String.t()] | nil,
          fields: [atom] | nil,
          resource: module | nil,
          read_action: atom | nil,
          create_action: atom | nil,
          update_action: atom | nil,
          submit_label: String.t() | nil,
          success_from: atom | nil,
          success_messages: keyword(String.t()),
          confirm_submit: AshA2ui.FormSubmit.Confirm.t() | nil,
          submit_working: AshA2ui.FormSubmit.Working.t() | nil,
          submit_failed: AshA2ui.FormSubmit.Failed.t() | nil,
          cancel_link: AshA2ui.FormSubmit.CancelLink.t() | nil,
          submit_while_empty: boolean,
          pin_action_bar: boolean,
          action: atom | nil,
          params: [atom] | nil,
          param_placeholders: keyword | nil,
          query: atom | nil,
          row_layout: AshA2ui.RowLayout.t() | nil,
          columns: [AshA2ui.Column.t()],
          sections: AshA2ui.Sections.t() | nil,
          editable: AshA2ui.Editable.t() | nil,
          export: AshA2ui.Export.t() | nil,
          primary_action: AshA2ui.PrimaryAction.t() | nil,
          row_link: AshA2ui.RowLink.t() | nil,
          select_context: atom | nil,
          row_opens: atom | nil,
          select_row: boolean,
          context: atom | nil,
          context_filter: [{atom, atom}],
          require_context: [atom],
          context_record: [{atom, list}],
          hide_empty: [atom],
          no_record_text: :default | String.t() | nil,
          hide_when_empty: boolean,
          row_actions: [atom],
          bulk_actions: [atom],
          bulk_selection: :list | :grid,
          display: :list | :rows | :cards | :compact | :board | :calendar | :timeline | :matrix,
          column_order: :layout | :fields,
          date_field: atom | nil,
          end_date_field: atom | nil,
          row_field: atom | nil,
          column_field: atom | nil,
          cell_field: atom | nil,
          cell_mark: {:calc, atom} | nil,
          cell_evidence: {:calc, atom} | nil,
          cell_assurance: {:calc, atom} | nil,
          cell_disagreement: {:calc, atom} | nil,
          cell_receipt: {:calc, atom} | nil,
          cell_sign: :yes_no | nil,
          cell_sign_words: [yes: String.t(), no: String.t()] | [],
          granularity: :day | :week | :month | nil,
          granularities: [:day | :week | :month] | nil,
          source: module | nil,
          window: {atom, pos_integer} | nil,
          live_end?: boolean,
          limit: pos_integer | nil,
          follow: boolean | nil,
          world: :current | :live,
          nested_forms: [AshA2ui.NestedForm.t()],
          groups: [AshA2ui.Group.t()],
          steps: [AshA2ui.Step.t()],
          alert: AshA2ui.Alert.t() | nil,
          review_summary: AshA2ui.ReviewSummary.t() | nil,
          lead: boolean,
          visible: atom | nil
        }

  @doc """
  The distinguishing key of the component: its `as` name when given
  (`component :table, :new_items`), otherwise its kind
  (`:table` / `:form` / `:detail`).

  Component keys are unique per surface (verified at compile time) and are
  the `<component_name>` segment of multi-table data-model paths
  (`/records/<component_name>`, `/query/<component_name>`). On the
  per-section component copies `AshA2ui.Sections.expand/2` produces, the
  key is the runtime string name.
  """
  @spec key(t()) :: atom | String.t()
  def key(%__MODULE__{as: nil, name: name}), do: name
  def key(%__MODULE__{as: as}), do: as

  @doc """
  The context whose record supplies a component's `section_note`: a
  `:detail`'s `context`, or the one context a related table's
  `context_filter` names. `nil` when there is no single context.
  """
  @spec note_context(t()) :: atom | nil
  def note_context(%__MODULE__{name: :detail, context: context}), do: context

  def note_context(%__MODULE__{context_filter: filter}) do
    case filter |> Keyword.values() |> Enum.uniq() do
      [context] -> context
      _none_or_many -> nil
    end
  end

  @doc """
  The resource a component reads: a related `:table`'s own `resource`, else
  `surface_resource` (the surface's `for_resource` / the resource itself).
  """
  @spec resource(t(), module | nil) :: module | nil
  def resource(%__MODULE__{name: :table, resource: resource}, _surface_resource)
      when not is_nil(resource),
      do: resource

  def resource(%__MODULE__{}, surface_resource), do: surface_resource

  @doc "Whether this is a related table (a `:table` over another resource)."
  @spec related?(t(), module | nil) :: boolean
  def related?(%__MODULE__{name: :table, resource: resource}, surface_resource)
      when not is_nil(resource),
      do: resource != surface_resource

  def related?(%__MODULE__{}, _surface_resource), do: false

  @doc false
  # The first of `options` the component sets to something else than its
  # default: how a verifier finds an option that its kind does not take.
  @spec set_option(t, [atom]) :: atom | nil
  def set_option(component, options) do
    defaults = %__MODULE__{}
    Enum.find(options, &(Map.get(component, &1) not in [nil, [], Map.get(defaults, &1)]))
  end
end
