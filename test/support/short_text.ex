defmodule AshA2ui.Test.ShortText do
  @moduledoc false
  # A string type of its own, with its own limit: the verifier sees through it.
  use Ash.Type.NewType, subtype_of: :string, constraints: [max_length: 40]
end
