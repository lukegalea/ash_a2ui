defmodule AshA2ui.Test.ChoiceDomain do
  @moduledoc """
  Domain of the record-choice fixtures (admin catalog 3.23): an editable
  document whose values are records the reader may or may not read.
  """

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.ChoiceSite
    resource AshA2ui.Test.ChoiceService
    resource AshA2ui.Test.WorkOrder
  end
end

defmodule AshA2ui.Test.ChoiceSite do
  @moduledoc """
  A site a work order is for. A reader reads only the sites whose `owner`
  is their `name`; `:listed` reads the listed ones among those.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.ChoiceDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, public?: true, allow_nil?: false
    attribute :city, :string, public?: true
    attribute :owner, :string, public?: true
    attribute :listed, :boolean, public?: true, default: true
    attribute :rank, :integer, public?: true
  end

  actions do
    defaults [:read, create: :*]

    read :listed do
      filter expr(listed == true)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(owner == ^actor(:name))
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.ChoiceService do
  @moduledoc "A service a work order's line is for: anyone reads it."

  use Ash.Resource,
    domain: AshA2ui.Test.ChoiceDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false
  end

  actions do
    defaults [:read, create: :*]
  end
end

defmodule AshA2ui.Test.WorkOrder do
  @moduledoc """
  A work order drafted from a document: a site (`site_id`) and lines, each
  a service (`service_id`) and a price.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.ChoiceDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :site_id, :uuid, public?: true, allow_nil?: false
    attribute :note, :string, public?: true
    attribute :lines, {:array, :map}, public?: true, default: []
  end

  actions do
    defaults [:read]

    create :draft do
      accept [:site_id, :note]

      argument :lines, {:array, :map} do
        constraints items: [
                      fields: [
                        service_id: [type: :uuid],
                        price: [type: :decimal]
                      ]
                    ]
      end

      change fn changeset, _context ->
        lines = Ash.Changeset.get_argument(changeset, :lines) || []
        Ash.Changeset.force_change_attribute(changeset, :lines, lines)
      end
    end
  end
end

defmodule AshA2ui.Test.WorkOrderDocument do
  @moduledoc """
  The work order's document: a sentence naming the site, and the lines.
  The starting site and lines come from the actor (`:start_site`,
  `:start_lines`), filled in "From the request".
  """

  @behaviour AshA2ui.EditableDocument.Source

  @impl true
  def document(%{actor: actor}) do
    actor = actor || %{}

    {:ok,
     %{
       blocks: [
         %{kind: :paragraph, text: "Work at {site_id}. {note}"},
         %{kind: :rows, field: :lines}
       ],
       values: %{site_id: actor[:start_site], lines: actor[:start_lines] || []},
       filled: %{site_id: "From the request"}
     }}
  end
end

defmodule AshA2ui.Test.WorkOrderDocumentUI do
  @moduledoc """
  Standalone UI fixture for record choices (admin catalog 3.23): the site
  is a searchable choice of the listed sites the reader reads; each line's
  service a choice of every service.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WorkOrder
    surface_id "work_order_document"

    editable_document :order do
      source AshA2ui.Test.WorkOrderDocument
      action :draft
      fields [:site_id, :note]

      record_choice :site_id do
        resource AshA2ui.Test.ChoiceSite
        read_action :listed
        option_search [:name, :city]
      end

      rows :lines do
        columns [:service_id, :price]
        total :price
        add_label "Add line"

        record_choice :service_id do
          resource AshA2ui.Test.ChoiceService
        end
      end
    end

    field :site_id do
      label "Site"
    end

    field :service_id do
      label "Service"
    end
  end
end
