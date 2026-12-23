defmodule AshA2ui.Test.MarkedValueMark do
  @moduledoc false

  # A module calculation that says in `load/3` which field it is computed from.
  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:income]

  @impl true
  def calculate(records, _opts, _context) do
    Enum.map(records, &if(match?(income when is_integer(income), &1.income), do: :admitted))
  end
end

defmodule AshA2ui.Test.MarkedValue do
  @moduledoc """
  Fixture: a record whose values have marks of every kind. `income` and
  `income_mark` are for admins, and two marks are computed from `income`.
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
    attribute :name_mark, :string, public?: true
    attribute :score, :integer, public?: true
    attribute :score_mark, :string, public?: true
    attribute :status, :string, public?: true
    attribute :stage, :atom, public?: true, constraints: [one_of: [:todo, :done]]
    attribute :income, :integer, public?: true
    attribute :income_mark, :atom, public?: true
    attribute :name_evidence, :string, public?: true
    attribute :name_assurance, :integer, public?: true
    attribute :name_disagreement, :float, public?: true
    attribute :score_assurance, :term, public?: true
    attribute :score_disagreement, :term, public?: true
    attribute :status_evidence, :string, public?: true
  end

  actions do
    defaults [:read, create: :*, update: :*]
  end

  calculations do
    calculate :band, :string, expr(if(score > 50, do: "high", else: "low")), public?: true

    calculate :band_mark,
              :string,
              expr(if(income > 50, do: "admitted", else: "observed")),
              public?: true

    calculate :band_evidence,
              :string,
              expr(if(income > 50, do: "established", else: "conflicting")),
              public?: true

    calculate :band_assurance, :integer, expr(if(income > 50, do: 5, else: 1)), public?: true
    calculate :band_disagreement, :float, expr(if(income > 50, do: 0.9, else: 0.1)), public?: true

    calculate :quiet_mark, :string, expr(if(income > 50, do: "stale", else: "none")),
      public?: true

    calculate :through_mark, :string, expr(band_mark), public?: true
    calculate :module_mark, :atom, AshA2ui.Test.MarkedValueMark, public?: true
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy [:income, :income_mark] do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end

defmodule AshA2ui.Test.MarkedValuesUI do
  @moduledoc """
  Fixture surface: marks in a plain table, in a row layout, on a `:detail`
  card and in the form's record panel.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedValue
    surface_id "marked_values"

    context :value do
      resource AshA2ui.Test.MarkedValue
      option_label :name
      picker false
    end

    field :score do
      mark {:calc, :score_mark}
    end

    field :status do
      mark :admitted
    end

    field :income do
      mark {:calc, :income_mark}
    end

    field :band do
      mark {:calc, :band_mark}
    end

    component :table, :plain do
      fields [:name, :score, :status, :income, :band]
    end

    component :table, :cards do
      fields [:name, :score, :status]
      display :cards

      row_layout do
        title :name
        badge :status
        meta [:score]
        mark {:calc, :module_mark}
      end
    end

    component :detail, :facts do
      context :value
      fields [:name, :score, :status, :income, :band]
      hide_empty [:name, :status]
    end

    component :form do
      fields [:name, :score, :status]
      update_action :update
    end
  end
end

defmodule AshA2ui.Test.QuietRowsUI do
  @moduledoc """
  Fixture surface: a list whose rows are opened by a button that is seen while it has the focus,
  whose title has its gauge at the foot, and whose values can say that they have no mark.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedValue
    surface_id "quiet_rows"

    context :value do
      resource AshA2ui.Test.MarkedValue
      option_label :name
      picker false
    end

    field :score do
      mark {:calc, :score_mark}
      assurance {:calc, :score_assurance}
    end

    field :status do
      mark {:calc, :quiet_mark}
    end

    component :table do
      fields [:name, :score, :status]
      display :rows
      select_context :value

      row_layout do
        title :name
        meta [:score, :status]
        mark {:calc, :name_mark}
        disagreement {:calc, :name_disagreement}
        gauges :foot
      end

      primary_action do
        label "Show its history"
        icon :chevron_right
        icon_position :only
        shown :on_focus
      end
    end
  end
end

defmodule AshA2ui.Test.EvidencedValuesUI do
  @moduledoc "Fixture surface: values whose evidence decides their mark."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedValue
    surface_id "evidenced_values"

    field :status do
      evidence {:calc, :status_evidence}
    end

    field :band do
      evidence {:calc, :band_evidence}
    end

    component :table do
      fields [:name, :status, :band]

      row_layout do
        title :name
        meta [:status, :band]
        evidence {:calc, :name_evidence}
      end
    end
  end
end

defmodule AshA2ui.Test.GaugedValuesUI do
  @moduledoc "Fixture surface: how far values were tested, and how far their sources disagree."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedValue
    surface_id "gauged_values"

    field :score do
      mark {:calc, :score_mark}
      assurance {:calc, :score_assurance}
      disagreement {:calc, :score_disagreement}
    end

    field :band do
      assurance {:calc, :band_assurance}
      disagreement {:calc, :band_disagreement}
    end

    context :value do
      resource AshA2ui.Test.MarkedValue
      picker false
    end

    component :table do
      fields [:name, :score, :band]

      row_layout do
        title :name
        meta [:score, :band]
        assurance {:calc, :name_assurance}
      end
    end

    component :detail, :facts do
      context :value
      fields [:name, :score]
      hide_empty [:score]

      editable do
        fields [:score]
        update_action :update
      end
    end

    component :form do
      fields [:name, :score]
    end

    save_bar do
      context :value
    end
  end
end

defmodule AshA2ui.Test.EffectsDsl do
  @moduledoc false

  # An extension with an `effects` section, as a package that declares the
  # effects of actions has. The library knows the section and not the package.
  defmodule Effect do
    @moduledoc false
    defstruct [:name, __identifier__: nil, __spark_metadata__: nil]
  end

  @effect %Spark.Dsl.Entity{
    name: :action,
    args: [:name],
    identifier: :name,
    target: Effect,
    schema: [name: [type: :atom, required: true]]
  }

  use Spark.Dsl.Extension, sections: [%Spark.Dsl.Section{name: :effects, entities: [@effect]}]
end

defmodule AshA2ui.Test.MarkedGrant do
  @moduledoc "Fixture: a record that is a grant, since its resource declares effects."

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui.Test.EffectsDsl]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :right, :string, public?: true
    attribute :right_mark, :string, public?: true
  end

  actions do
    defaults [:read, create: :*]
  end

  effects do
    action :create
  end
end

defmodule AshA2ui.Test.MarkedGrantsUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.MarkedGrant
    surface_id "marked_grants"

    field :right do
      mark {:calc, :right_mark}
    end

    component :table do
      fields [:right]
    end
  end
end

defmodule AshA2ui.Test.MarkedLease do
  @moduledoc """
  Fixture: marks that are computed from fields of other records, some of which
  a field policy hides. `guarded` is one that has a field policy of its own.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  alias AshA2ui.Test.SecureLease

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
  end

  relationships do
    belongs_to :lease, SecureLease
    has_many :leases, SecureLease, destination_attribute: :id
  end

  actions do
    defaults [:read]
  end

  aggregates do
    max :top, :leases, :rate, public?: true
  end

  calculations do
    calculate :direct, :atom, expr(if(lease.rate > 1, do: :admitted)), public?: true
    calculate :any, :atom, expr(if(exists(leases, rate > 1), do: :admitted)), public?: true

    calculate :inline, :atom, expr(if(sum(leases, field: :rate) > 1, do: :admitted)),
      public?: true

    calculate :over, :atom, expr(if(top > 1, do: :admitted)), public?: true
    calculate :guarded, :atom, expr(if(lease.rate > 1, do: :admitted)), public?: true
    calculate :open_to_all, :atom, expr(if(lease.name == "x", do: :admitted)), public?: true
  end

  policies do
    policy always() do
      authorize_if always()
    end
  end

  field_policies do
    field_policy :guarded do
      authorize_if actor_attribute_equals(:role, :admin)
    end

    field_policy :* do
      authorize_if always()
    end
  end
end
