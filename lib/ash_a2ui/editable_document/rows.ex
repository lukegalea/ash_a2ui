defmodule AshA2ui.EditableDocument.Rows do
  @moduledoc """
  A table of unsaved rows inside an editable document (the `rows` entity of
  `editable_document`): one action input holding a list of maps, drawn as a
  table whose every cell is a value edited in place. Rows can be removed
  (and added, when `add_label` is set and the source allows it), and the
  `total` column is summed by the server each time a value is kept, before
  anything is saved. A `record_choice` entity makes a column a choice of
  records (see `AshA2ui.EditableDocument.RecordChoice`). See
  `AshA2ui.EditableDocument`.
  """

  defstruct [
    :name,
    :label,
    :total,
    :total_label,
    :total_note,
    :add_label,
    columns: [],
    kinds: [],
    record_choices: [],
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          columns: [atom],
          kinds: keyword,
          record_choices: [AshA2ui.EditableDocument.RecordChoice.t()],
          total: atom | nil,
          total_label: String.t() | nil,
          total_note: String.t() | nil,
          add_label: String.t() | nil
        }
end
