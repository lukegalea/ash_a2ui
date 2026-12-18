defmodule AshA2ui.Test.RowsTableUI do
  @moduledoc """
  Standalone UI fixture for the named-table address alias: a single-table
  surface whose table is not named `table` (`as`/key `:rows`), so an
  address like `?q[rows][search]=x` names the table while
  `?q[table][search]=x` does not.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Minimal
    surface_id "minimal_rows_standalone"

    component :table, :rows do
      fields [:name]
      read_action :read
    end

    field :name do
      label "Name"
    end
  end
end
