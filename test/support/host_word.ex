defmodule AshA2ui.Test.HostWord do
  @moduledoc """
  Fixtures for the host's word on the actions of a composed surface
  (`AshA2ui.Dynamic.HostActions`): accounts, and the declared surfaces that say how their
  actions are drawn.
  """

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered? true
    end
  end

  defmodule Steward do
    @moduledoc "Who can be given an account."
    use Ash.Resource, domain: Domain, data_layer: Ash.DataLayer.Ets

    ets do
      private? false
    end

    attributes do
      uuid_primary_key :id
      attribute :name, :string, public?: true
    end

    actions do
      defaults [:read, create: :*]

      read :for_account do
        argument :account_id, :uuid, allow_nil?: false
      end

      update :archive do
        accept []
      end
    end
  end

  defmodule CloseEffects do
    @moduledoc false
    use Ash.Resource.Calculation

    @impl true
    def load(_query, _opts, _context), do: [:name]

    @impl true
    def calculate(accounts, _opts, _context),
      do: for(%{name: name} <- accounts, do: ["#{name} can no longer sign in."])
  end

  defmodule Account do
    @moduledoc "An account, with actions of every kind a host has a word on."
    use Ash.Resource,
      domain: Domain,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer]

    ets do
      private? false
    end

    attributes do
      uuid_primary_key :id
      attribute :name, :string, public?: true

      attribute :state, :atom,
        public?: true,
        default: :active,
        constraints: [one_of: [:active, :archived]]
    end

    relationships do
      belongs_to :steward, Steward, public?: true, attribute_public?: true
    end

    actions do
      defaults [:read, :destroy, create: :*, update: :*]

      update :rename do
        accept [:name]
      end

      update :greet do
        accept []
      end

      update :archive do
        accept []
        change set_attribute(:state, :archived)
      end

      update :close do
        accept []
        change set_attribute(:state, :archived)
      end

      update :refuse do
        accept []
        require_atomic? false
        argument :reason, :string, allow_nil?: false
      end

      update :hand_over do
        accept [:steward_id]
      end

      update :sync do
        accept []
      end

      # No surface of the host offers this one.
      update :wipe do
        accept []
      end
    end

    calculations do
      calculate :close_effects, {:array, :string}, CloseEffects, public?: true
    end

    policies do
      policy always() do
        authorize_if always()
      end
    end

    field_policies do
      field_policy :name do
        forbid_if actor_attribute_equals(:role, :visitor)
        authorize_if always()
      end

      field_policy :* do
        authorize_if always()
      end
    end
  end

  defmodule AccountUI do
    @moduledoc "The host's own page of accounts."
    use AshA2ui.Standalone

    a2ui do
      for_resource Account
      surface_id "accounts"

      context :account do
        resource Account
        picker false
      end

      page_header do
        context :account
        title :name
        eyebrow("Account")
        crumb "Accounts", href: "/accounts"
        tag :state

        header_action :greet do
          run :greet
          title "Says hello"
        end

        header_action :close do
          run :close
          variant :primary
        end
      end

      component :table do
        fields [:name, :state]
        row_actions [:greet, :archive, :close, :refuse, :hand_over, :sync, :destroy]
      end

      action :archive do
        label "Archive account"
        tone :danger
        confirm :destructive
        visible_when state: :active
        refreshes []
        key "r"
      end

      action :close do
        tone :danger
        effects :close_effects
      end

      action :refuse do
        prompt_fields [:reason]
        prompt_title "Why is it refused?"
      end

      argument :reason do
        label "Reason, which the holder reads"
      end

      action :hand_over do
        prompt_fields [:steward_id]

        prompt_options :steward_id do
          read_action :for_account
          record_argument :account_id
        end
      end

      field :steward_id do
        label "New steward"
        option_label :name
      end

      action :sync do
        via {AshA2ui.Test.HostWord, :sync, ["host"]}
      end
    end
  end

  defmodule LaxUI do
    @moduledoc "Another page of accounts, which says nothing of what archiving is."
    use AshA2ui.Standalone

    a2ui do
      for_resource Account
      surface_id "accounts_lax"

      component :table do
        fields [:name]
        row_actions [:archive, :wipe]
      end
    end
  end

  defmodule StewardUI do
    @moduledoc "The page of another resource."
    use AshA2ui.Standalone

    a2ui do
      for_resource Steward
      surface_id "stewards"

      component :table do
        fields [:name]
        row_actions [:archive]
      end
    end
  end

  @doc false
  def sync(%{record: record}, "host"), do: {:ok, record}
end
