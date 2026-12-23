defmodule AshA2ui.Test.Worlds do
  @moduledoc """
  A world provider over the fixtures below. Its worlds are `sim:a` and `sim:b`;
  the other references are the ways a provider can fail. What it is asked is
  sent to the process registered as `:world_test`, if there is one.
  """

  @behaviour AshA2ui.World.Provider

  require Ash.Query

  alias Ash.DataLayer.Ets
  alias AshA2ui.Test.Worlds.{Customer, Note, Order}

  @doc "Forgets every record of the fixtures, in every world."
  def clear, do: Enum.each([Order, Customer, Note], &Ets.stop/1)

  def tell(message) do
    if pid = Process.whereis(:world_test), do: send(pid, message)
    :ok
  end

  @failing ~w(unreadable badquery badoptions readeroptions noaction emptyaction badaction)

  @impl true
  def parse("live"), do: {:ok, :live}
  def parse("sim:" <> name) when name in ~w(a b), do: {:ok, {:sim, name}}
  def parse("raise"), do: raise("the secret reason")
  def parse("exit"), do: exit(:the_secret_reason)
  def parse("odd"), do: :odd
  def parse(ref) when ref in ["mute", "unsure", "blank" | @failing], do: {:ok, {:failing, ref}}
  def parse(_ref), do: {:error, "There is no [such](http://example.com) world."}

  @impl true
  def label(:live), do: "Live"
  def label({:sim, name}), do: "Simulation #{name}"
  def label({:failing, "mute"}), do: raise("the secret reason")
  def label({:failing, "blank"}), do: ""
  def label({:failing, ref}), do: "Failing #{ref}"

  @impl true
  def live?({:failing, "unsure"}), do: :maybe
  def live?(world), do: world == :live

  @impl true
  def prepare_query(query, world) do
    # The store of the worlds is gone (a test says so).
    if :persistent_term.get({__MODULE__, :gone}, false), do: raise("the secret reason")
    prepared(query, world)
  end

  defp prepared(_query, {:failing, "unreadable"}), do: raise("the secret reason")
  defp prepared(_query, {:failing, "badquery"}), do: Ash.Query.new(Note)
  defp prepared(query, {:failing, _ref}), do: prepared(query, {:sim, "a"})

  defp prepared(%{resource: resource} = query, {:sim, name})
       when resource in [Order, Customer] do
    tell({:prepared, resource})

    query
    |> Ash.Query.set_context(%{world: name})
    |> Ash.Query.filter(world == ^name)
  end

  # Not a resource of the simulations: no rows, never the live ones.
  defp prepared(query, {:sim, name}) do
    tell({:prepared, query.resource})
    query |> Ash.Query.set_context(%{world: name}) |> Ash.Query.filter(false)
  end

  @impl true
  def read_options({:failing, "badoptions"}, _opts), do: %{tenant: "a"}
  def read_options({:failing, "readeroptions"}, _opts), do: [authorize?: false]
  def read_options(world, _opts), do: [context: %{shared: %{read_in: world}}]

  @impl true
  def action_context({:failing, "noaction"}, _opts), do: raise("the secret reason")
  def action_context({:failing, "emptyaction"}, _opts), do: %{}
  def action_context({:failing, "badaction"}, _opts), do: [:scenario]

  def action_context(world, opts) do
    tell({:action_context, opts[:resource], opts[:action]})
    %{shared: %{execution_context: :scenario, world: world}}
  end
end

defmodule AshA2ui.Test.Worlds.LiveRows do
  @moduledoc """
  The read of every fixture: the live rows, unless the provider prepared the
  query. Each read that no provider prepared is told to the test.
  """

  use Ash.Resource.Preparation

  alias AshA2ui.Test.Worlds

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context) do
    case query.context do
      %{world: name} when is_binary(name) ->
        query

      _not_prepared ->
        Worlds.tell({:live_read, query.resource})
        Ash.Query.filter(query, world == "live")
    end
  end
end

defmodule AshA2ui.Test.Worlds.Ran do
  @moduledoc "Tells the test which action ran, and what it carried."

  use Ash.Resource.Change

  alias AshA2ui.Test.Worlds

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      Worlds.tell({:ran, changeset.action.name, changeset.context[:execution_context]})

      world =
        case changeset.context[:shared][:world] do
          {:sim, name} -> name
          _live -> "live"
        end

      if changeset.action.type == :create,
        do: Ash.Changeset.force_change_attribute(changeset, :world, world),
        else: changeset
    end)
  end
end

defmodule AshA2ui.Test.Worlds.Customer do
  @moduledoc false

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :name, :string, public?: true
    attribute :world, :string, public?: true, default: "live"
  end

  relationships do
    has_many :orders, AshA2ui.Test.Worlds.Order
  end

  actions do
    defaults create: :*

    read :read do
      primary? true
      prepare AshA2ui.Test.Worlds.LiveRows
    end
  end
end

defmodule AshA2ui.Test.Worlds.Note do
  @moduledoc "A resource no simulation has rows of."

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :body, :string, public?: true
    attribute :world, :string, public?: true, default: "live"
  end

  actions do
    defaults create: :*

    read :read do
      primary? true
      prepare AshA2ui.Test.Worlds.LiveRows
    end
  end
end

defmodule AshA2ui.Test.Worlds.Order do
  @moduledoc false

  use Ash.Resource,
    domain: AshA2ui.Test.Domain,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  alias AshA2ui.Test.Worlds

  attributes do
    uuid_primary_key :id, writable?: true
    attribute :title, :string, public?: true
    attribute :world, :string, public?: true, default: "live"
    attribute :placed_on, :date, public?: true, default: ~D[2026-03-04]

    attribute :status, :atom,
      public?: true,
      default: :open,
      constraints: [one_of: [:open, :closed]]
  end

  relationships do
    belongs_to :customer, AshA2ui.Test.Worlds.Customer, public?: true
  end

  calculations do
    calculate :title_receipt, :string, expr("order/" <> title), public?: true
  end

  actions do
    defaults [:destroy, create: :*]

    read :read do
      primary? true
      prepare Worlds.LiveRows
    end

    create :place do
      accept [:title, :customer_id]
      change Worlds.Ran
    end

    update :rename do
      accept [:title, :customer_id]
      require_atomic? false
      change Worlds.Ran
    end

    update :close do
      accept []
      require_atomic? false
      change set_attribute(:status, :closed)
      change Worlds.Ran
    end

    action :recount, :map do
      argument :record_id, :uuid
      run fn input, _context -> ran(input, {:ok, %{}}) end
    end

    action :totals, {:array, :map} do
      run fn input, _context -> ran(input, {:ok, [%{"title" => "Total", "amount" => 3}]}) end
    end

    action :draft, :map do
      argument :title, :string
      run fn input, _context -> ran(input, {:ok, %{}}) end
    end

    # Simulations start from the live records or from simulation a. The world
    # made from any other cannot be opened.
    action :fork_world, :string do
      argument :from, :string

      run fn %{arguments: arguments} = input, _context ->
        from = Map.get(arguments, :from)
        if pid = Process.whereis(:world_test), do: send(pid, {:forked, from})
        ran(input, {:ok, Map.get(%{nil => "sim:a", "sim:a" => "sim:b"}, from, "sim:made")})
      end
    end
  end

  defp ran(input, answer) do
    Worlds.tell({:ran, input.action.name, input.context[:execution_context]})
    answer
  end
end

defmodule AshA2ui.Test.Worlds.Source do
  @moduledoc """
  Every source a surface can have, in one module. It says that it knows worlds,
  and draws the one it was given.
  """

  @behaviour AshA2ui.World.Source
  @behaviour AshA2ui.Tape.Source
  @behaviour AshA2ui.Receipt.Source
  @behaviour AshA2ui.LogTail.Source
  @behaviour AshA2ui.Board.Counts

  alias AshA2ui.Test.Worlds

  @impl AshA2ui.World.Source
  def worlds?, do: true

  @impl AshA2ui.Tape.Source
  def marks(_context, opts), do: [%{at: ~U[2026-01-02 00:00:00Z], label: drawn(opts)}]

  @impl AshA2ui.Tape.Source
  def window(_context, opts) do
    drawn(opts)
    {~U[2026-01-01 00:00:00Z], ~U[2026-02-01 00:00:00Z]}
  end

  @impl AshA2ui.Receipt.Source
  def explain(address, opts) do
    {:ok,
     %{
       address: address,
       subject_label: drawn(opts),
       cut?: false,
       bounds: %{max_depth: 1, max_steps: 1, depth: 0, step_count: 1},
       steps: [%{id: "1", what: drawn(opts), value: {:value, 1}, mark: :admitted}]
     }}
  end

  @impl AshA2ui.LogTail.Source
  def tail(_context, opts), do: {:ok, %{lines: [%{text: drawn(opts)}], cursor: "1"}}

  @impl AshA2ui.LogTail.Source
  def topic(_context, opts), do: "worlds:" <> drawn(opts)

  @impl AshA2ui.Board.Counts
  def counts(_resource, cells, opts) do
    drawn(opts)
    Map.new(cells, &{&1.key, 7})
  end

  def diagram(context) do
    marker = %{id: "m", node_id: "a", label: drawn(context), status: :waiting}
    {:ok, %{source: "graph TD\n  a[A]", markers: [marker]}}
  end

  def document(context),
    do: {:ok, %{blocks: [%{kind: :paragraph, text: drawn(context)}], values: %{}}}

  defp drawn(opts) do
    Worlds.tell({:source, opts[:world]})
    inspect(opts[:world])
  end
end

defmodule AshA2ui.Test.Worlds.SilentSource do
  @moduledoc "The same sources, from a module that says nothing about worlds."

  alias AshA2ui.Test.Worlds.Source

  @behaviour AshA2ui.Tape.Source
  @behaviour AshA2ui.Receipt.Source
  @behaviour AshA2ui.LogTail.Source
  @behaviour AshA2ui.Board.Counts

  @impl AshA2ui.Tape.Source
  defdelegate marks(context, opts), to: Source
  @impl AshA2ui.Tape.Source
  defdelegate window(context, opts), to: Source
  @impl AshA2ui.Receipt.Source
  defdelegate explain(address, opts), to: Source
  @impl AshA2ui.LogTail.Source
  defdelegate tail(context, opts), to: Source
  @impl AshA2ui.LogTail.Source
  defdelegate topic(context, opts), to: Source
  @impl AshA2ui.Board.Counts
  defdelegate counts(resource, cells, opts), to: Source
  defdelegate diagram(context), to: Source
  defdelegate document(context), to: Source
end

defmodule AshA2ui.Test.WorldOrdersUI do
  @moduledoc "One of nearly everything that reads or acts, over records of several worlds."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_orders"
    title "Orders"

    context :order do
      resource AshA2ui.Test.Worlds.Order
      option_label :title
      option_search [:title]
    end

    query :orders do
      search_fields [:title]
      filters [:status]
      sortable [:title]
      default_sort title: :asc
      page_size 2
      facet_counts [:status]
    end

    field :customer_name do
      source [:customer, :name]
    end

    field :customer_id do
      option_label :name
      option_search [:name]
    end

    component :table, :orders do
      fields [:title, :status, :customer_name]
      query :orders
      row_actions [:close, :recount, :destroy]
      bulk_actions [:close]

      editable do
        fields [:title]
        update_action :rename
      end

      export do
        limit 100
      end
    end

    component :form do
      fields [:title, :customer_id]
      create_action :place
      update_action :rename
    end

    component :detail, :card do
      context :order
      fields [:title, :customer_name]
    end

    component :report, :totals do
      action :totals
      fields [:title, :amount]
    end
  end
end

defmodule AshA2ui.Test.WorldBaselineUI do
  @moduledoc "A world's records beside the live ones."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_baseline"

    context :order do
      resource AshA2ui.Test.Worlds.Order
      option_label :title
      picker false
    end

    field :customer_name do
      source [:customer, :name]
    end

    component :table, :orders do
      fields [:title, :customer_name]
      select_context :order
      row_actions [:close]
    end

    component :table, :live_orders do
      label "Orders now"
      fields [:title, :customer_name]
    end

    component :detail, :card do
      context :order
      fields [:title, :status]
    end

    component :detail, :live_card do
      context :order
      fields [:title, :status, :customer_name]
      world :live
    end

    component :log_tail, :live_log do
      source AshA2ui.Test.Worlds.SilentSource
      world :live
    end

    layout :compare do
      column :plan do
        components [:orders, :card]
        expanded true
      end

      column :now do
        components [:live_orders]
        world :live
      end
    end
  end
end

defmodule AshA2ui.Test.WorldSourcesUI do
  @moduledoc "The components the host's modules are read for, by one that knows worlds."

  use AshA2ui.Standalone

  alias AshA2ui.Test.Worlds.Source

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_sources"

    context :receipt do
      resource AshA2ui.Receipt.Address
      picker false
    end

    field :title do
      receipt true
    end

    query :cards do
      sortable [:title]
    end

    component :table, :board do
      fields [:title]
      query :cards
      display :board

      row_layout do
        title :title
      end

      sections do
        scope_by :status
        counts_source Source
      end
    end

    component :tape, :tape do
      source Source
    end

    component :receipt, :why do
      context :receipt
      source Source
    end

    component :log_tail, :log do
      source Source
    end

    diagram :flow do
      source {Source, :diagram, []}
    end

    editable_document :paper do
      source {Source, :document, []}
      action :draft
    end
  end
end

defmodule AshA2ui.Test.WorldSilentSourcesUI do
  @moduledoc "The same, by a module that does not say it knows worlds."

  use AshA2ui.Standalone

  alias AshA2ui.Test.Worlds.SilentSource, as: Source

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_silent_sources"

    context :receipt do
      resource AshA2ui.Receipt.Address
      picker false
    end

    query :cards do
      sortable [:title]
    end

    component :table, :board do
      fields [:title]
      query :cards
      display :board

      row_layout do
        title :title
      end

      sections do
        scope_by :status
        counts_source Source
      end
    end

    component :tape, :tape do
      source Source
    end

    component :receipt, :why do
      context :receipt
      source Source
    end

    component :log_tail, :log do
      source Source
    end

    diagram :flow do
      source {Source, :diagram, []}
    end

    editable_document :paper do
      source {Source, :document, []}
      action :draft
    end
  end
end

defmodule AshA2ui.Test.WorldNotesUI do
  @moduledoc "A resource no simulation has, grouped and dated, with a chart."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_notes"

    query :dated do
      sortable [:title]
    end

    component :table, :notes do
      resource AshA2ui.Test.Worlds.Note
      fields [:body]
    end

    component :table, :calendar do
      fields [:title]
      query :dated
      display :calendar
      date_field :placed_on
    end

    component :table, :by_customer do
      fields [:title]

      sections do
        source AshA2ui.Test.Worlds.Customer
        scope_by :customer_id
        label :name
      end
    end

    component :table, :groups do
      fields [:title]

      sections do
        from_rows? true
        scope_by :title
      end
    end

    component :chart, :trend do
      action :totals
      type :stacked_bar
      x :title
      y [:amount]
    end
  end
end

# One of a record's actions done by the host (`via`): by a module that says it
# knows worlds, and by one that does not.
defmodule AshA2ui.Test.Worlds.Delegate do
  @moduledoc false

  @behaviour AshA2ui.World.Source

  alias AshA2ui.Test.Worlds

  @impl true
  def worlds?, do: true

  def run(context) do
    Worlds.tell({:delegate, context[:world], context[:action_context]})
    :ok
  end
end

defmodule AshA2ui.Test.Worlds.SilentDelegate do
  @moduledoc false
  defdelegate run(context), to: AshA2ui.Test.Worlds.Delegate
end

defmodule AshA2ui.Test.WorldDelegatesUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_delegates"

    context :order do
      resource AshA2ui.Test.Worlds.Order
      option_label :title
      picker false
    end

    page_header do
      context :order
      title :title

      header_action :rename do
        label "Rename"
        run :rename
      end
    end

    field :title do
      field_action :rename
    end

    component :table do
      fields [:title]
      context_filter id: :order
      row_actions [:close, :recount]
      bulk_actions [:close, :recount]
    end

    component :detail, :card do
      context :order
      fields [:title]
    end

    action :close do
      via {AshA2ui.Test.Worlds.Delegate, :run, []}
    end

    action :recount do
      via {AshA2ui.Test.Worlds.SilentDelegate, :run, []}
    end
  end
end

defmodule AshA2ui.Test.WorldForkUI do
  @moduledoc "A surface a world can be made from."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Worlds.Order
    surface_id "world_fork"
    title "Orders"

    component :table do
      fields [:title]
    end

    action :fork_world do
      label "Plan from here"
    end
  end
end

if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.WorldForkLive do
    @moduledoc false
    use AshA2ui.LiveRenderer, ui: AshA2ui.Test.WorldForkUI, worlds: true, time_travel: true
  end

  defmodule AshA2ui.Test.WorldForkUnreadLive do
    @moduledoc "A page that does not read `?world=`."
    use AshA2ui.LiveRenderer, ui: AshA2ui.Test.WorldForkUI
  end

  defmodule AshA2ui.Test.WorldsLive do
    @moduledoc false
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.WorldBaselineUI,
      surfaces: [sources: [ui: AshA2ui.Test.WorldSourcesUI]],
      worlds: true,
      time_travel: true,
      deep_link: true,
      refresh_debounce_ms: 20,
      pubsub: [module: AshA2ui.Test.PubSub, topics: ["worlds:changed"]]
  end

  defmodule AshA2ui.Test.WorldsPageLive do
    @moduledoc "A page whose own values are of the world it shows."
    use AshA2ui.LiveRenderer,
      ui: AshA2ui.Test.WorldNotesUI,
      worlds: true,
      page_fn: &__MODULE__.page/1

    alias AshA2ui.Test.Worlds

    def page(socket) do
      ref = socket.assigns.ash_a2ui_world && socket.assigns.ash_a2ui_world.ref
      # The test endpoint gives the first, static render no query.
      if Phoenix.LiveView.connected?(socket), do: Worlds.tell({:page, ref})
      %{world: ref}
    end
  end

  defmodule AshA2ui.Test.WorldsUnreadLive do
    @moduledoc "A page that does not read `?world=`."
    use AshA2ui.LiveRenderer, ui: AshA2ui.Test.WorldNotesUI, deep_link: true
  end
end
