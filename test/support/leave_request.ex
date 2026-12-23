defmodule AshA2ui.Test.LeaveRequest do
  @moduledoc """
  Fixture resource for lists with bulk actions: a request with a moment, a day and a
  long text, which belongs to a team (`AshA2ui.Test.BulkProject`).
  """

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false
    attribute :filed_at, :utc_datetime, public?: true
    attribute :starts_on, :date, public?: true
    attribute :days, :integer, public?: true
    attribute :reason, :string, public?: true

    attribute :state, :atom,
      public?: true,
      constraints: [one_of: [:waiting, :approved, :declined]],
      default: :waiting
  end

  relationships do
    belongs_to :team, AshA2ui.Test.BulkProject, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :approve do
      accept []
      change set_attribute(:state, :approved)
    end

    update :decline do
      accept [:reason]
      change set_attribute(:state, :declined)
    end

    update :send_back do
      accept []
    end

    update :ask do
      accept [:reason]
    end
  end
end
