defmodule AshA2ui.Test.DossierApprover do
  @moduledoc """
  Fixture resource for row actions that ask first and say whom they reached,
  link-style buttons and badge helps with the row's values (admin catalog
  3.104): a person who approves a dossier. `:remind` counts a reminder,
  offered while they have not decided (`remindable`); `display_name` is a
  calculation, so the words that name it load it; `decided_by` and
  `decided_on` fill the status badge's help.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :dossier_id, :uuid, public?: true, allow_nil?: false
    attribute :name, :string, public?: true, allow_nil?: false
    attribute :company, :string, public?: true
    attribute :position, :integer, public?: true, default: 0

    attribute :status, :atom,
      public?: true,
      default: :waiting,
      constraints: [one_of: [:waiting, :signed, :declined]]

    attribute :decided_by, :string, public?: true
    attribute :decided_on, :string, public?: true
    attribute :reminded_count, :integer, public?: true, default: 0
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :remind do
      accept []
      require_atomic? false

      change fn changeset, _context ->
        Ash.Changeset.change_attribute(
          changeset,
          :reminded_count,
          changeset.data.reminded_count + 1
        )
      end
    end
  end

  calculations do
    calculate :display_name, :string, expr(name), public?: true
    calculate :remindable, :boolean, expr(status == :waiting), public?: true
  end
end
