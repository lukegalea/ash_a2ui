defmodule AshA2ui.EditableDocument.NextStep do
  @moduledoc """
  An editable document as a step of a flow (the `next_step` entity of
  `editable_document`, admin catalog 3.40): the bar's primary button goes
  to the next page of the flow instead of running the action, and carries
  the drafts there. Addressed as a breadcrumb step is: `href`, or the host
  page's value at `/page/<page>`, followed inside the LiveView with `live`.
  A later page's `carried_document` runs the action with them. See
  `AshA2ui.EditableDocument`.
  """

  defstruct [:label, :href, :page, :live, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t(),
          href: String.t() | nil,
          page: atom | nil,
          live: :navigate | :patch | nil
        }
end
