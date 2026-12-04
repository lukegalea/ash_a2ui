defmodule AshA2ui.Test.GroupedBulkTasksUI do
  @moduledoc """
  Standalone UI fixture for a list grouped by its own rows (`from_rows?
  true`) with a prompting bulk action: the active tasks, one group per
  `kind`, each selectable into the `:task` context, approved or remarked
  on (with one note for the whole run) in bulk.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.BulkTask
    surface_id "grouped_bulk_tasks"

    context :task do
      resource AshA2ui.Test.BulkTask
      picker false
    end

    component :table, :work do
      fields [:title, :status, :note]
      read_action :active
      row_actions [:remark]
      bulk_actions [:approve, :remark]
      select_context :task

      sections do
        scope_by :kind
        from_rows?(true)
      end
    end

    component :detail, :task_detail do
      context :task
      fields [:title, :kind, :note]
    end

    action :remark do
      label "Remark"
      prompt_fields [:note]
      prompt_title "Add a note to every selected task"
    end
  end
end
