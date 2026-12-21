defmodule AshA2ui.Test.PageItem do
  @moduledoc """
  The `Paginated` fixture's twin, for the LiveRenderer tests: the same
  `query` DSL and components, but a SHARED ETS table (`private? false`).
  The renderer's reads run in tasks (ADR 0058), and a task cannot see a
  private table made in the LiveView's process dictionary - so the pages
  whose refreshes read real records need this one. Everything else keeps
  `Paginated`, whose private table isolates each async test.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui]

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, public?: true, allow_nil?: false

    attribute :status, :atom,
      public?: true,
      constraints: [one_of: [:open, :closed]],
      default: :open

    attribute :category, :atom,
      public?: true,
      constraints: [one_of: [:bug, :feature]],
      default: :bug

    create_timestamp :inserted_at, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end

  a2ui do
    surface_id "paginated"

    query :default do
      search_fields [:name]
      sortable [:name, :inserted_at]
      filters [:status, :category]
      default_sort name: :asc
      page_size 5
      max_page_size 10
    end

    component :table do
      fields [:name, :status, :category]
      read_action :read
      row_actions [:destroy]
      query :default
    end

    component :form do
      fields [:name, :status, :category]
      create_action :create
      update_action :update
    end
  end
end

defmodule AshA2ui.Test.PageReviewItem do
  @moduledoc """
  The `ReviewItem` fixture's twin, for `AshA2ui.Test.MultiTableLive`: the
  same two tables and the `:approve` action, over a SHARED ETS table, for
  the reason `PageItem` gives.
  """

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshA2ui]

  ets do
    private? false
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, public?: true, allow_nil?: false
    attribute :count, :integer, public?: true, default: 0

    attribute :state, :atom,
      public?: true,
      constraints: [one_of: [:new, :done]],
      default: :new
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    read :new_items do
      filter expr(state == :new)
    end

    read :done_items do
      filter expr(state == :done)
    end

    update :approve do
      accept []
      change set_attribute(:state, :done)
    end
  end

  a2ui do
    surface_id "review"

    query :new_q do
      search_fields [:name]
      sortable [:name]
      default_sort name: :asc
      page_size 5
      max_page_size 10
    end

    component :table, :new_items do
      fields [:name, :count]
      read_action :new_items
      row_actions [:approve, :destroy]
      query :new_q
    end

    component :table, :done_items do
      fields [:name, :state]
      read_action :done_items
    end

    component :form do
      fields [:name, :count]
      create_action :create
      update_action :update
    end

    action :approve do
      refreshes [:new_items]
    end
  end
end
