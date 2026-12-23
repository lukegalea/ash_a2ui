defmodule AshA2ui.EditableDocument.SubmitWorking do
  @moduledoc """
  What an editable document shows while its submit runs (the
  `submit_working` entity of `editable_document`, admin catalog 3.30): a
  blocking dialog with the host's `title` and `body`, with no way to close
  it, until the outcome arrives. `body` may hold `%{title}`, the text of the
  document's title block as it stands. See `AshA2ui.EditableDocument`.
  """

  defstruct [:title, :body, __spark_metadata__: nil]

  @type t :: %__MODULE__{title: String.t(), body: String.t() | nil}
end
