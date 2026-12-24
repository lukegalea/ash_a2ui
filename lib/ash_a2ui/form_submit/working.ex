defmodule AshA2ui.FormSubmit.Working do
  @moduledoc """
  What a `:form` shows while its submit runs (the `submit_working` entity
  of `component :form`, admin catalog 3.100): a blocking dialog, with no
  close, until the outcome arrives. `title` and `body` may hold `%{field}`
  for any field of the form. The wire shape is the editable document's
  `submitWorking` (`AshA2ui.EditableDocument.SubmitWorking`). See
  `AshA2ui.FormSubmit`.
  """

  defstruct [:title, :body, __spark_metadata__: nil]

  @type t :: %__MODULE__{title: String.t(), body: String.t() | nil}
end
