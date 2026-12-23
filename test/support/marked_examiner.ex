defmodule AshA2ui.Test.MarkedExaminer do
  @moduledoc """
  Fixture: who read a case, for `AshA2ui.Test.MarkedResult`. A reader who is no
  admin does not see a `withheld` one, nor the name of a `sealed` one.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :withheld, :boolean, public?: true, default: false
    attribute :sealed, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, :destroy, create: :*]
  end

  policies do
    policy action_type(:read) do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(withheld == false)
    end

    policy action_type([:create, :destroy]) do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :name do
      authorize_if actor_attribute_equals(:role, :admin)
      authorize_if expr(sealed == false)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.MarkedNote do
  @moduledoc "Fixture: a value that its JSON encoder sends only a part of."

  use Ash.Resource, data_layer: :embedded

  @derive {Jason.Encoder, only: [:shown]}

  attributes do
    attribute :shown, :string, public?: true
    attribute :kept, :string
  end
end
