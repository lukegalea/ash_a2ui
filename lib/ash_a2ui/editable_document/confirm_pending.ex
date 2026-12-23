defmodule AshA2ui.EditableDocument.ConfirmPending do
  @moduledoc """
  The confirmation an editable document asks for before a submit while
  values still wait for review (the `confirm_pending` entity of
  `editable_document`, admin catalog 3.30). Cancel returns to the document
  with nothing sent; confirm submits, and that submit only sets the boolean
  `argument` of the document's action to `true`. A submit with nothing
  waiting, and every submit of a document without the entity, leaves it
  unset. See `AshA2ui.EditableDocument`.
  """

  defstruct [
    :argument,
    :title,
    :title_one,
    :body,
    :body_one,
    :confirm_label,
    :cancel_label,
    __spark_metadata__: nil
  ]

  @type t :: %__MODULE__{
          argument: atom,
          title: String.t(),
          title_one: String.t() | nil,
          body: String.t() | nil,
          body_one: String.t() | nil,
          confirm_label: String.t() | nil,
          cancel_label: String.t() | nil
        }
end
