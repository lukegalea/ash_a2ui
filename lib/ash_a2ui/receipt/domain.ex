defmodule AshA2ui.Receipt.Domain do
  @moduledoc "The domain of `AshA2ui.Receipt.Address`."

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Receipt.Address
  end
end
