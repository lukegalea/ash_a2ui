defmodule AshA2ui.EditableDocument.LeaveGuard do
  @moduledoc """
  What an editable document asks before the person leaves the page with
  unsaved edits (the `leave_guard` entity of `editable_document`, admin
  catalog 3.31): a dialog with the host's `title` and `body`, a choice that
  stays on the document and one that drops the edits and follows the link.
  It asks only once the drafts differ from what the source loaded, and
  stands down after a successful submit. See `AshA2ui.EditableDocument`.
  """

  defstruct [:title, :body, :keep_label, :discard_label, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          title: String.t(),
          body: String.t() | nil,
          keep_label: String.t() | nil,
          discard_label: String.t() | nil
        }
end
