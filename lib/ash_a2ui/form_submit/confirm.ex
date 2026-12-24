defmodule AshA2ui.FormSubmit.Confirm do
  @moduledoc """
  The question a `:form` asks before it submits (the `confirm_submit`
  entity of `component :form`, admin catalog 3.100): a dialog with the
  host's `title` and `body`, whose cancel (with Escape and the backdrop)
  returns to the form with nothing sent, and whose confirm submits. The
  submit it sends is the one the button would have sent.

  `title` and `body` may hold `%{field}` for any field of the form: the
  renderer fills it with the field's value as it stands
  (`"%{vendor_signer_name} and %{pmc_signer_name} will each get an
  email."`). See `AshA2ui.FormSubmit`.

  An `action`'s `confirmation` (admin catalog 3.106) is the same question
  before a row action or a field action's button runs: there `%{field}`
  names a field of the record the action runs on, filled in by the server
  for each record (`AshA2ui.ActionConfirmation`).
  """

  defstruct [:title, :body, :confirm_label, :cancel_label, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          title: String.t(),
          body: String.t() | nil,
          confirm_label: String.t() | nil,
          cancel_label: String.t() | nil
        }
end
