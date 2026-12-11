defmodule AshA2ui.Test.TaggedTasksUI do
  @moduledoc """
  Standalone UI fixture for a column's status `tag`: the task list's title
  column carries the task's priority as a tag after the title, coloured
  and named per value.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.ColumnTask
    surface_id "tagged_tasks"

    component :table do
      fields [:title, :priority]

      column :title do
        tag :priority
        tag_labels high: "Urgent"
        tag_tones high: :danger, low: :success
      end
    end
  end
end
