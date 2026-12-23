defmodule AshA2ui.Test.ServiceVisit do
  @moduledoc """
  Fixture resource for an act that asks for input first (admin catalog 3.91): a
  visit that a manager dismisses while it is planned, with a reason (`:dismiss`'s
  argument) and a note for the next visit (an attribute it accepts). `:sign_off`
  dismisses it too, and also takes the notes as the page showed them
  (`shown_notes`, an act's `inputs`): it refuses a visit whose notes changed since
  (`AshA2ui.Test.ServiceVisit.SignsOffWhatWasShown`), and is not offered where
  they were shown as "Sealed" (`AshA2ui.Test.ServiceVisit.NotSealed`).
  Also, `:put_off` does the same as a generic action given the visit's id, as an act may run one; `:remind`
  is a generic action that takes no id, which an act cannot run.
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

    attribute :name, :string, public?: true, allow_nil?: false

    attribute :state, :atom,
      public?: true,
      default: :planned,
      constraints: [one_of: [:planned, :dismissed]]

    attribute :notes, :string, public?: true
    attribute :dismiss_reason, :string, public?: true
    attribute :dossier_id, :uuid, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :dismiss do
      accept [:notes]
      argument :reason, :string, allow_nil?: false, constraints: [min_length: 3]

      change set_attribute(:state, :dismissed)
      change set_attribute(:dismiss_reason, arg(:reason))
    end

    update :close do
      accept [:notes]
    end

    update :sign_off do
      accept [:notes]
      require_atomic? false

      argument :shown_notes, :string
      argument :reason, :string, allow_nil?: false, constraints: [min_length: 3]

      change AshA2ui.Test.ServiceVisit.SignsOffWhatWasShown
      change set_attribute(:state, :dismissed)
      change set_attribute(:dismiss_reason, arg(:reason))
    end

    action :put_off do
      argument :record_id, :uuid, allow_nil?: false
      argument :reason, :string, allow_nil?: false, constraints: [min_length: 3]

      run fn input, _context ->
        __MODULE__
        |> Ash.get!(input.arguments.record_id, authorize?: false)
        |> Ash.Changeset.for_update(:dismiss, %{reason: "Put off: " <> input.arguments.reason},
          authorize?: false
        )
        |> Ash.update!()

        :ok
      end
    end

    action :remind do
      run fn _input, _context -> :ok end
    end
  end

  policies do
    policy action(:dismiss) do
      authorize_if actor_attribute_equals(:role, :manager)
    end

    policy action(:sign_off) do
      authorize_if AshA2ui.Test.ServiceVisit.NotSealed
    end

    # Asked with the visit's id, as it is run: a manager may put off the visit it names.
    policy action(:put_off) do
      authorize_if AshA2ui.Test.ServiceVisit.NamesAVisit
    end

    policy action(:remind) do
      authorize_if always()
    end

    policy action_type([:read, :create, :update, :destroy]) do
      authorize_if always()
    end
  end

  calculations do
    calculate :planned?, :boolean, expr(state == :planned) do
      public? true
    end
  end
end
