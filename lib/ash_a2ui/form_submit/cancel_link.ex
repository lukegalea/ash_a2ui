defmodule AshA2ui.FormSubmit.CancelLink do
  @moduledoc """
  The way out of a `:form` (the `cancel_link` entity of `component :form`,
  admin catalog 3.100): a link in the form's action bar, before the
  submit, addressed as an editable document's `secondary_action` is: `href`,
  or the host page's value at `/page/<page>`, followed inside the LiveView
  with `live`. It replaces the stock Cancel button of a form that is not
  bound to a context. See `AshA2ui.FormSubmit`.
  """

  defstruct [:label, :href, :page, :live, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t() | nil,
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil
        }
end
