defmodule AshA2ui.Test.FilledAgreement do
  @moduledoc """
  Fixture resource for the `placed` review state (admin catalog 3.95): an
  agreement generated from a template, whose values the application wrote
  into the document rather than read from it. Each `*_review` holds a
  review in `AshA2ui.Review`'s shape; `document` is the generated file and
  `document_regions` the regions no field cites.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, public?: true, allow_nil?: false
    attribute :fee, :string, public?: true
    attribute :name_review, :map, public?: true
    attribute :fee_review, :map, public?: true
    attribute :document, :map, public?: true
    attribute :document_regions, {:array, :map}, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end
end
