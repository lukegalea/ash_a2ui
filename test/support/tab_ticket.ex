defmodule AshA2ui.Test.TabTicket do
  @moduledoc """
  Fixture resource for presets drawn as tabs with their counts: a ticket with
  a status and a priority, a team (a context's scope), an assignee (the
  `:mine` read, which only an actor may count) and a `secret` flag the read
  policy hides.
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

    attribute :title, :string, public?: true, allow_nil?: false

    attribute :status, :atom,
      public?: true,
      constraints: [one_of: [:open, :closed]],
      default: :open

    attribute :priority, :atom,
      public?: true,
      constraints: [one_of: [:low, :high]],
      default: :low

    attribute :team, :string, public?: true
    attribute :assignee_id, :string, public?: true
    attribute :secret, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, create: :*]

    read :mine do
      filter expr(assignee_id == ^actor(:id))
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if expr(secret == false)
    end

    policy action(:mine) do
      authorize_if actor_present()
    end

    policy action_type(:create) do
      authorize_if always()
    end
  end
end
