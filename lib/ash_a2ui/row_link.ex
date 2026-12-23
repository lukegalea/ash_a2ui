defmodule AshA2ui.RowLink do
  @moduledoc """
  Target struct for the `row_link` DSL entity — a `:table`'s secondary link
  per row ("Preview"), drawn by the admin data grid before the row's
  primary action.

  `href` names a public attribute, calculation or aggregate of the table's
  resource whose value is the row's address (a path such as
  `/records/42/preview`, or an absolute address); a `nil` or `""` value
  means no link on that row. `label` is the link's words, `icon` an
  optional icon from `AshA2ui.Column.icons/0` drawn after them, and
  `new_tab` opens the address in a new browser tab.
  """

  defstruct [:label, :icon, :href, new_tab: false, __spark_metadata__: nil]

  @type t :: %__MODULE__{
          label: String.t(),
          icon: atom | nil,
          href: atom,
          new_tab: boolean
        }

  @doc """
  The computed row data a serialized record carries when its table declares
  a `row_link`: `%{"_row_link_href" => href}`, `""` when the record's
  `href` value is `nil` or `""` (no link on that row). Empty for tables
  without one.

  Shared by the initial render and every refresh (`serialize_row`), so a
  refreshed row links where the row it replaces did.
  """
  @spec row_data(t() | nil, Ash.Resource.record() | map) :: %{String.t() => String.t()}
  def row_data(nil, _record), do: %{}

  def row_data(%__MODULE__{href: field}, record) do
    href =
      case Map.get(record, field) do
        nil -> ""
        value when is_binary(value) -> value
        value -> to_string(value)
      end

    %{"_row_link_href" => href}
  end
end
