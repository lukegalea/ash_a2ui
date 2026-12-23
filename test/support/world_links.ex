defmodule AshA2ui.Test.WorldLinks do
  @moduledoc """
  A world provider over records that point at each other, of the live world and
  of `sim:a`. Unlike those of `AshA2ui.Test.Worlds`, their reads say nothing of
  worlds: only the provider keeps them apart.
  """

  @behaviour AshA2ui.World.Provider

  require Ash.Query

  alias Ash.DataLayer.Ets
  alias AshA2ui.Test.WorldLinks.{Client, Job}

  def clear, do: Enum.each([Client, Job], &Ets.stop/1)

  @impl true
  def parse("sim:" <> name), do: {:ok, name}

  @impl true
  def label(name), do: "Simulation #{name}"

  @impl true
  def live?(_name), do: false

  @impl true
  def prepare_query(query, name), do: Ash.Query.filter(query, world == ^name)

  @impl true
  def read_options(_name, _opts), do: []

  @impl true
  def action_context(name, _opts), do: %{shared: %{world: name}}
end

defmodule AshA2ui.Test.WorldLinks.Client do
  @moduledoc false

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :name, :string, public?: true
    attribute :world, :string, public?: true, default: "live"
  end

  relationships do
    has_many :jobs, AshA2ui.Test.WorldLinks.Job, public?: true
  end

  actions do
    defaults [:read, create: :*]

    update :update do
      primary? true
      accept [:name]
      require_atomic? false
      argument :jobs, {:array, :uuid}
      change manage_relationship(:jobs, type: :append)
    end

    # Takes jobs that exist: each is written to.
    create :gather do
      accept [:name]
      argument :jobs, {:array, :uuid}
      change manage_relationship(:jobs, type: :append)
      change set_attribute(:world, "a")
    end
  end
end

defmodule AshA2ui.Test.WorldLinks.Job do
  @moduledoc false

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :title, :string, public?: true
    attribute :world, :string, public?: true, default: "live"
  end

  relationships do
    belongs_to :client, AshA2ui.Test.WorldLinks.Client, public?: true
  end

  actions do
    defaults [:read, create: :*, update: []]

    create :place do
      accept [:title, :client_id]
      change set_attribute(:world, "a")
    end

    update :assign do
      accept [:title, :client_id]
    end

    # Writes to its client.
    update :correct do
      accept [:title]
      require_atomic? false
      argument :client, :map

      change manage_relationship(:client,
               on_match: :update,
               on_no_match: :error,
               on_lookup: :ignore
             )
    end
  end
end

defmodule AshA2ui.Test.WorldLinksUI do
  @moduledoc "Jobs found, chosen and changed by their client (`AshA2ui.Test.WorldLinks`)."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WorldLinks.Job
    surface_id "world_links"

    context :job do
      resource AshA2ui.Test.WorldLinks.Job
      option_label :title
      picker false
    end

    context :client do
      resource AshA2ui.Test.WorldLinks.Client
      option_label :name
      picker false
    end

    # The jobs of a client, through the job's own.
    context :client_job do
      resource AshA2ui.Test.WorldLinks.Job
      option_label :title
      depends_on :client
      depends_on_path [:client, :id]
    end

    query :jobs do
      search_fields [:title, [:client, :name]]
      path_filters client: [:client, :name], region: [:client, :jobs, :title]
      facet_counts [:client]
      page_size 10
    end

    field :client_name do
      source [:client, :name]
      edit [:client, :name]
    end

    field :client_id do
      option_label :name
    end

    component :table, :jobs do
      fields [:title, :client_id, :client_name]
      query :jobs

      editable do
        fields [:client_id]
        update_action :assign
      end
    end

    component :form do
      fields [:title, :client_id]
      create_action :place
      update_action :assign
    end

    save_bar do
      context :job
    end

    component :detail, :card do
      context :job
      fields [:title, :client_name]

      editable do
        fields [:title, :client_name]
        update_action :correct
      end
    end
  end
end

defmodule AshA2ui.Test.WorldClientsUI do
  @moduledoc "A form that takes records of another resource."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.WorldLinks.Client
    surface_id "world_clients"

    component :table do
      fields [:name]
    end

    component :form do
      fields [:name]
      create_action :gather

      nested_form :jobs do
        option_label :title
      end
    end
  end
end
