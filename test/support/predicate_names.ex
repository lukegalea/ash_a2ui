defmodule AshA2ui.Test.CheckRun do
  @moduledoc """
  A resource whose names are no identifiers: predicates (`:complete?` beside
  `:complete`), an action that ends in `!`, and an attribute called what
  `:complete?` is written as in a component's id.
  """

  use Ash.Resource, domain: AshA2ui.Test.Domain, data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  actions do
    defaults [:read, :destroy, create: :*]

    update :update do
      primary? true
      accept [:name, :complete, :complete?, :urgent?]
    end

    update :approve! do
      accept []
      argument :sure?, :boolean, allow_nil?: false
    end
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :complete, :string, public?: true
    attribute :complete?, :boolean, public?: true
    attribute :complete_x3F_, :string, public?: true
    attribute :urgent?, :boolean, public?: true

    attribute :stage?, :atom do
      public? true
      constraints one_of: [:planned, :done]
    end

    attribute :risk?, :atom do
      public? true
      constraints one_of: [:low, :high]
    end
  end
end

defmodule AshA2ui.Test.CheckRunUI do
  @moduledoc """
  A surface that names its context, components, query, steps and layout columns
  as predicates too.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.CheckRun
    surface_id "check_runs"
    title "Checks"

    context :run? do
      resource AshA2ui.Test.CheckRun
      option_label :name
      option_search [:name]
    end

    query :runs_q do
      search_fields [:name]
      filters [:complete?]
      sortable [:name, :complete?]
      page_size 5
    end

    component :table, :runs? do
      fields [:name, :complete, :complete?]
      query :runs_q
      row_actions [:approve!]

      export do
        column_select true
      end
    end

    component :table, :board? do
      fields [:name, :complete?]
      display :board

      row_layout do
        title :name
        badge :complete?
      end

      sections do
        scope_by :stage?
        swimlanes_by :risk?
        swimlane_tones high: :danger
      end
    end

    component :detail, :facts? do
      context :run?
      section "Facts"
      fields [:complete, :complete?, :complete_x3F_]
    end

    component :form do
      fields [:name, :complete, :complete?, :urgent?]
      create_action :create
      update_action :update

      step :what? do
        fields [:name, :complete]
      end

      step :sure? do
        fields [:complete?, :urgent?]
      end
    end

    action :approve! do
      prompt_fields [:sure?]
    end
  end
end

defmodule AshA2ui.Test.CheckRunListUI do
  @moduledoc "A list whose fields, filters and sorting are predicates: what a spec can say too."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.CheckRun
    surface_id "check_run_list"

    query :runs_q do
      search_fields [:name]
      filters [:complete?, :stage?]
      sortable [:name, :complete?]
      default_sort complete?: :desc

      preset :finished do
        filter complete?: true
      end
    end

    component :table, :runs do
      fields [:name, :complete?, :stage?]
      query :runs_q
    end

    field :complete? do
      label "Finished"
    end
  end
end
