defmodule AshA2ui.Card do
  @moduledoc """
  Target struct for the `card` DSL entity nested inside a `query`: a summary
  card the page draws over a table, which filters the table when selected.

  A card names the filter values it selects, `filters: [status: [:open,
  :late]]`, each key a filter of the query (`filters` or `path_filters`) and
  each value one value or a list of them, as the query's `"filters"` state
  carries them. Selecting the card sets those filters and leaves the rest of
  the query as it was.

  Neither catalog draws a card: the page around the surface draws it and
  marks it `data-a2ui-card="<name>"` (see `AshA2ui.Manifest`, whose `anchors`
  list each declared card), the way a host-drawn grid marks its primary
  action. The declaration is what lets a tool name the card and check what
  selecting it does.
  """

  defstruct [:name, :label, filters: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          filters: keyword(term)
        }
end
