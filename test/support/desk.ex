# Fixtures for a refresh beside a person at work (`AshA2ui.Refresh`): items of
# a desk that several people write to. Shared ETS, so that a test, a LiveView
# and a recorder see the same records.

defmodule AshA2ui.Test.Desk do
  @moduledoc "Domain of the desk fixtures."

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.Desk.Person
    resource AshA2ui.Test.Desk.Step
    resource AshA2ui.Test.Desk.Item
  end
end

defmodule AshA2ui.Test.Desk.Person do
  @moduledoc "Whom an item is given to."

  use Ash.Resource, domain: AshA2ui.Test.Desk, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true, allow_nil?: false
  end

  actions do
    defaults [:read, :destroy, create: :*]
  end
end

defmodule AshA2ui.Test.Desk.Step do
  @moduledoc "One step of an item, a row of its form."

  use Ash.Resource, domain: AshA2ui.Test.Desk, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
    attribute :body, :string, public?: true
    attribute :item_id, :uuid, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end
end

defmodule AshA2ui.Test.Desk.Item do
  @moduledoc """
  An item of the desk. One that is `kept_by` somebody is read by nobody else. A
  `closed` one is changed by nobody. The `fee` is read while it is not `sealed`.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Desk,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key :id
    attribute :title, :string, public?: true, allow_nil?: false, constraints: [min_length: 3]
    attribute :state, :atom, public?: true, default: :open, constraints: [one_of: [:open, :done]]
    attribute :due_on, :date, public?: true
    attribute :urgent, :boolean, public?: true, default: false
    attribute :fee, :string, public?: true
    attribute :reason, :string, public?: true
    attribute :version, :integer, public?: true, default: 1
    attribute :kept_by, :string, public?: true
    attribute :closed, :boolean, public?: true, default: false
    attribute :sealed, :boolean, public?: true, default: false
  end

  relationships do
    belongs_to :person, AshA2ui.Test.Desk.Person, public?: true
    has_many :steps, AshA2ui.Test.Desk.Step, public?: true
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      primary? true
      accept :*
      argument :steps, {:array, :map}
      argument :files, {:array, :file}
      change manage_relationship(:steps, type: :direct_control)
    end

    update :update do
      primary? true
      require_atomic? false
      accept :*
      argument :steps, {:array, :map}
      argument :files, {:array, :file}
      change manage_relationship(:steps, type: :direct_control)
      change optimistic_lock(:version)
    end

    update :complete do
      accept [:reason, :fee]
      validate present(:reason)
      change set_attribute(:state, :done)
    end

    update :rename do
      accept [:title]
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(is_nil(kept_by) or kept_by == ^actor(:id))
    end

    policy action_type([:create, :destroy]) do
      authorize_if always()
    end

    policy action_type(:update) do
      authorize_if expr(closed == false)
    end
  end

  field_policies do
    field_policy :fee do
      authorize_if expr(sealed == false)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.Desk.ItemsUI do
  @moduledoc "The list of the items, with a form, a prompt, a confirmation and filters."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Desk.Item
    surface_id "desk"

    query :default do
      search_fields [:title]
      filters [:state]
      default_sort title: :asc
      page_size 5
    end

    component :table do
      fields [:title, :state, :due_on]
      query :default
      row_actions [:complete, :destroy]
    end

    component :form do
      fields [:title, :due_on, :urgent, :fee, :person_id, :version, :files]
      create_action :create
      update_action :update

      nested_form :steps do
        fields [:body]
      end
    end

    field :person_id do
      label "Given to"
      option_search [:name]
      option_label :name
    end

    action :complete do
      prompt_fields [:reason, :fee]
      visible_when state: :open
    end
  end
end

defmodule AshA2ui.Test.Desk.ItemStepsUI do
  @moduledoc "The form of an item in two steps."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Desk.Item
    surface_id "desk_steps"

    component :table do
      fields [:title]
    end

    component :form do
      fields [:title, :due_on]
      create_action :create
      update_action :update

      step :what do
        fields [:title]
      end

      step :when do
        fields [:due_on]
      end
    end
  end
end

defmodule AshA2ui.Test.Desk.ItemCellsUI do
  @moduledoc "The items in a list whose titles are typed in place."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Desk.Item
    surface_id "desk_cells"

    component :table do
      fields [:title, :state]

      editable do
        fields [:title]
        update_action :rename
      end
    end
  end
end

defmodule AshA2ui.Test.Desk.ItemPageUI do
  @moduledoc "One item, chosen by the address, with its form open."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Desk.Item
    surface_id "desk_page"

    context :item do
      resource AshA2ui.Test.Desk.Item
      option_label :title
    end

    component :form do
      context :item
      fields [:title, :due_on]
      update_action :update
    end
  end
end
