defmodule AshA2ui.EditableDocument.Carried do
  @moduledoc """
  A later page of a flow that runs an editable document's action with the
  drafts its `next_step` carried (the `carried_document` entity, admin
  catalog 3.40). `from` is the module (a resource or a UI module) that
  declares the `editable_document` of the same name; this surface draws
  only the document's bar: its submit, the dialogs the document declares,
  and an optional `secondary_action` of its own (back to the document,
  say). See `AshA2ui.EditableDocument`.
  """

  defstruct [:name, :from, :secondary_action, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          from: module,
          secondary_action: AshA2ui.EditableDocument.SecondaryAction.t() | nil
        }
end
