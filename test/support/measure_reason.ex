defmodule AshA2ui.Test.Asked do
  @moduledoc """
  Fixture: questions whose answers differ, and questions that nobody has answered. Why
  nobody has is for admins where it is `sealed`, and so is `weight`.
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
    attribute :name, :string, public?: true
    attribute :topic, :string, public?: true
    attribute :split, :float, public?: true
    attribute :why_no_split, :string, public?: true
    attribute :passed, :integer, public?: true
    attribute :sealed, :string, public?: true
    attribute :weight, :float, public?: true
    attribute :rests_on, :string, public?: true
  end

  calculations do
    calculate :why_not_passed, :string, expr(sealed), public?: true
    calculate :weighed, :float, expr(weight), public?: true
    calculate :heavy, :string, expr(if(weight > 0.5, do: "stale", else: "none")), public?: true
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy [:sealed, :weight] do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.AskedUI do
  @moduledoc "Fixture surface: why a measure is not known, and evidence that needs no mark."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Asked
    surface_id "asked"

    context :asked do
      resource AshA2ui.Test.Asked
      option_label :name
      picker false
    end

    field :name do
      disagreement {:calc, :split}
      disagreement_empty_text {:calc, :why_no_split}
    end

    field :topic do
      evidence {:calc, :heavy}
      assurance {:calc, :passed}
      assurance_empty_text {:calc, :why_not_passed}
      disagreement {:calc, :weighed}
      disagreement_empty_text {:calc, :why_no_split}
    end

    component :table do
      display :rows
      fields [:name, :topic]

      row_layout do
        title :name
        evidence {:calc, :rests_on}
        gauges :foot
      end
    end

    component :detail, :facts do
      context :asked
      fields [:name, :topic]
    end
  end
end

defmodule AshA2ui.Test.AskedMatrixUI do
  @moduledoc "Fixture surface: a matrix whose cells have the measure and the evidence of its field."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Asked
    surface_id "asked_matrix"

    field :rests_on do
      disagreement {:calc, :split}
      disagreement_empty_text {:calc, :why_no_split}
    end

    component :table do
      display :matrix
      fields [:name, :topic, :rests_on]
      row_field :name
      column_field :topic
      cell_field :rests_on
      cell_evidence {:calc, :rests_on}
      cell_disagreement {:calc, :split}
    end
  end
end
