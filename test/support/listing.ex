defmodule AshA2ui.Test.Listing do
  @moduledoc """
  Fixture resource for a detail card whose records save through different
  update actions (admin catalog 3.11, `update_action_when`): a listing
  written here is corrected through `:correct`, which takes its summary too
  and marks it corrected; an imported one is edited through `:edit`, which
  takes no summary. An archived listing offers neither
  (`AshA2ui.Test.ListingEditUI`).
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, public?: true, allow_nil?: false
    attribute :price, :integer, public?: true
    attribute :summary, :string, public?: true
    attribute :imported, :boolean, public?: true, default: false
    attribute :archived, :boolean, public?: true, default: false
    attribute :corrected, :boolean, public?: true, default: false
    attribute :edited, :boolean, public?: true, default: false
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :correct do
      accept [:title, :price, :summary]
      change set_attribute(:corrected, true)
    end

    update :edit do
      accept [:title, :price]
      validate compare(:price, greater_than_or_equal_to: 0)
      change set_attribute(:edited, true)
    end
  end

  calculations do
    calculate :correctable, :boolean, expr(not imported and not archived), public?: true
    calculate :import_editable, :boolean, expr(imported and not archived), public?: true
  end
end
