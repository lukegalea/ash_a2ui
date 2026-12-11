defmodule AshA2ui.EditableDocument.SecondaryAction do
  @moduledoc """
  A second action in an editable document's bar, before the submit (the
  `secondary_action` entity of `editable_document`, admin catalog 3.31): a
  link to another page, its address `href` or the host page's value at
  `/page/<page>`, followed inside the LiveView with `live`. 3.32: its words
  can be the entry of `labels` the host page's value at `/page/<label_page>`
  picks, else `label`. See `AshA2ui.EditableDocument`.
  """

  defstruct [:label, :href, :page, :live, :label_page, labels: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t(),
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil,
          label_page: atom | nil,
          labels: keyword(String.t())
        }
end
