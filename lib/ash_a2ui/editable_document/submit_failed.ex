defmodule AshA2ui.EditableDocument.SubmitFailed do
  @moduledoc """
  What an editable document shows when its submit fails for a reason that
  is not a value's error (the `submit_failed` entity of `editable_document`,
  admin catalog 3.28): a dialog with the host's `title` and `body`, a retry
  that sends the same submit again and a way back to the document, every
  value kept as it was. Errors that land on values show there, without the
  dialog. See `AshA2ui.EditableDocument`.
  """

  defstruct [:title, :body, :retry_label, :back_label, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          title: String.t(),
          body: String.t() | nil,
          retry_label: String.t() | nil,
          back_label: String.t() | nil
        }
end
