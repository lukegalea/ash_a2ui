defmodule AshA2ui.Receipt.Address.Read do
  @moduledoc false

  use Ash.Resource.ManualRead

  alias AshA2ui.Receipt.Address

  @impl true
  def read(query, _data_layer_query, _opts, _context) do
    case Ash.Filter.fetch_simple_equality_predicate(query.filter, :id) do
      {:ok, address} when is_binary(address) and address != "" -> {:ok, [%Address{id: address}]}
      _no_address -> {:ok, []}
    end
  end
end
