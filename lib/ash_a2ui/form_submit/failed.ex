defmodule AshA2ui.FormSubmit.Failed do
  @moduledoc """
  What a `:form` shows when its submit fails for a reason that is not a
  field's error (the `submit_failed` entity of `component :form`, admin
  catalog 3.100): a dialog with a retry, which sends the same submit again,
  and a way back to the form, every value kept. Errors that land on fields
  show there, without the dialog. When every field-less message of the
  failure was written for the person to read, the dialog shows those words
  in place of `body`. The wire shape is the editable document's
  `submitFailed` (`AshA2ui.EditableDocument.SubmitFailed`). See
  `AshA2ui.FormSubmit`.
  """

  defstruct [:title, :body, :retry_label, :back_label, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          title: String.t(),
          body: String.t() | nil,
          retry_label: String.t() | nil,
          back_label: String.t() | nil
        }
end
