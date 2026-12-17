# A surface over Postgres, on a page that a browser opens over a LiveView connection: what the test beside it drives.
# The test loads it, so that `mix test` has no surface whose records it cannot read.

defmodule AshA2ui.Test.Live.Repo do
  @moduledoc false

  use AshPostgres.Repo, otp_app: :ash_a2ui, warn_on_missing_ash_functions?: false

  @impl true
  def installed_extensions, do: []

  @impl true
  def min_pg_version, do: %Version{major: 16, minor: 0, patch: 0}

  @doc "The tables, made anew. There are no migrations: nothing but these tests uses them."
  def create_tables do
    for statement <- [
          "DROP TABLE IF EXISTS holds, orders",
          """
          CREATE TABLE orders (
            id uuid PRIMARY KEY, number text NOT NULL, paid boolean NOT NULL, released boolean NOT NULL)
          """,
          """
          CREATE TABLE holds (
            id uuid PRIMARY KEY, why text NOT NULL,
            order_id uuid NOT NULL REFERENCES orders (id) ON DELETE CASCADE)
          """
        ],
        do: query!(statement)
  end
end

defmodule AshA2ui.Test.Live.Domain do
  @moduledoc false

  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.Test.Live.Order
    resource AshA2ui.Test.Live.Hold
  end
end

defmodule AshA2ui.Test.Live.Hold do
  @moduledoc "Fixture: what holds an order back, in a table of its own."

  use Ash.Resource, domain: AshA2ui.Test.Live.Domain, data_layer: AshPostgres.DataLayer

  postgres do
    table "holds"
    repo(AshA2ui.Test.Live.Repo)
    migrate?(false)
  end

  attributes do
    uuid_primary_key :id
    attribute :why, :string, public?: true, allow_nil?: false
  end

  relationships do
    belongs_to :order, AshA2ui.Test.Live.Order, public?: true, allow_nil?: false
  end

  calculations do
    calculate :order_number, :string, expr("Order " <> order.number), public?: true
  end

  actions do
    defaults [:read, :destroy, create: [:why, :order_id]]
  end
end

defmodule AshA2ui.Test.Live.ReleaseReasons do
  @moduledoc "Fixture: the holds of an order, each as a reason."

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [holds: [:why]]

  @impl true
  def calculate(orders, _opts, _context),
    do: for(order <- orders, do: order.holds |> Enum.map(&"Held: #{&1.why}.") |> Enum.sort())
end

defmodule AshA2ui.Test.Live.ReleaseEffects do
  @moduledoc """
  Fixture: what a release does. While a process is registered as `:register`, the answer is
  the one that it sends, so that a test says when it comes.
  """

  use Ash.Resource.Calculation

  @impl true
  def load(_query, _opts, _context), do: [:number]

  @impl true
  def calculate(orders, _opts, _context), do: Enum.map(orders, &effects/1)

  defp effects(order) do
    if register = Process.whereis(:register) do
      send(register, {:asked, self(), order.number})

      receive do
        {:answer, effects} -> effects
      end
    else
      ["The carrier of #{order.number} is told by mail."]
    end
  end
end

defmodule AshA2ui.Test.Live.Order do
  @moduledoc "Fixture: an order that is released when nothing holds it, and recalled once it is paid."

  use Ash.Resource, domain: AshA2ui.Test.Live.Domain, data_layer: AshPostgres.DataLayer

  postgres do
    table "orders"
    repo(AshA2ui.Test.Live.Repo)
    migrate?(false)
  end

  attributes do
    uuid_primary_key :id
    attribute :number, :string, public?: true, allow_nil?: false
    attribute :paid, :boolean, public?: true, allow_nil?: false, default: true
    attribute :released, :boolean, public?: true, allow_nil?: false, default: false
  end

  relationships do
    has_many :holds, AshA2ui.Test.Live.Hold, public?: true
  end

  actions do
    defaults [:read, :destroy, create: :*, update: :*]

    update :release do
      accept []
      validate {AshA2ui.Refusal, reasons: :release_reasons}
      change set_attribute(:released, true)
    end

    update :recall do
      accept []
      validate {AshA2ui.Refusal, reasons: :recall_reasons}
      change set_attribute(:released, false)
    end

    # The scribble fixture: it waits for the test's answer (the `:register`
    # trick above) and then always refuses, so one action drives the busy
    # state, the outcome beside the row, and the optimistic restore.
    update :scribble do
      accept []
      require_atomic? false
      change AshA2ui.Test.Live.ScribbleEffect
    end
  end

  calculations do
    calculate :release_reasons, {:array, :string}, AshA2ui.Test.Live.ReleaseReasons, public?: true

    calculate :release_effects, {:array, :string}, AshA2ui.Test.Live.ReleaseEffects, public?: true

    # In the database, where the other two are not.
    calculate :recall_reasons,
              {:array, :string},
              expr(if paid, do: [], else: ["It is not paid."]),
              public?: true

    calculate :held, :boolean, expr(not released), public?: true

    # The address of the order's own page, for `row_opens` and link cells.
    calculate :page_url, :string, expr("/orders/" <> number), public?: true
  end
end

defmodule AshA2ui.Test.Live.ScribbleEffect do
  @moduledoc false

  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      if register = Process.whereis(:register) do
        send(register, {:scribble_asked, self()})

        receive do
          {:answer, _} -> :ok
        end
      end

      Ash.Changeset.add_error(changeset, field: :paid, message: "It did not stick.")
    end)
  end
end

defmodule AshA2ui.Test.Live.OrdersUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Live.Order
    surface_id "orders"

    context :order do
      resource AshA2ui.Test.Live.Order
      option_label :number
      picker false
    end

    pinned_acts do
      context :order
      label :number

      act :release do
        run :release
        key "v"
      end
    end

    query :main do
      default_sort number: :asc
    end

    component :table do
      fields [:number, :paid, :released]
      select_context :order
      row_actions [:release, :recall]
    end

    component :detail, :chosen do
      context :order
      fields [:number, :paid, :released]
      no_record_text "Choose an order to see it here."
    end

    action :release do
      visible_when held: true
      effects :release_effects
    end

    action :recall do
      key "r"
    end
  end
end

defmodule AshA2ui.Test.Live.OrdersLive do
  @moduledoc false

  use AshA2ui.LiveRenderer, ui: AshA2ui.Test.Live.OrdersUI
end

defmodule AshA2ui.Test.Live.ScribbleUI do
  @moduledoc """
  The responsiveness fixture: scoped pending, an outcome beside its row, the
  optimistic overlay and its restore, and a retained inspector — over the
  order fixture's controllable `:scribble`.
  """

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Live.Order
    surface_id "scribble"

    context :order do
      resource AshA2ui.Test.Live.Order
      option_label :number
      picker false
    end

    component :table do
      fields [:number, :paid]
      select_context :order
      row_actions [:recall, :scribble]
    end

    component :detail, :chosen do
      context :order
      fields [:number, :paid]
      no_record_text "Choose an order to see it here."
    end

    layout :main do
      column :queue, weight: 1, components: [:table]

      column :inspector,
        weight: 1,
        expanded: true,
        preset: :retained_inspector,
        components: [:chosen],
        contexts: [:order]
    end

    action :scribble do
      optimistic :remove
      on_failure :restore
    end

    action :recall do
      key "r"
    end
  end
end

defmodule AshA2ui.Test.Live.ScribbleLive do
  @moduledoc false

  use AshA2ui.LiveRenderer, ui: AshA2ui.Test.Live.ScribbleUI
end

defmodule AshA2ui.Test.Live.ScribbleLinksUI do
  @moduledoc "The `row_opens` fixture: a row click follows the order's own page."

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Live.Order
    surface_id "scribble_links"

    field :page_url do
      label "Page"
      link_url :page_url
    end

    component :table do
      fields [:number, :page_url]
      row_opens :page_url
    end
  end
end

defmodule AshA2ui.Test.Live.ScribbleLinksLive do
  @moduledoc false

  # The row follows its own page: the address is the order's `/orders/<n>`.
  use AshA2ui.LiveRenderer,
    ui: AshA2ui.Test.Live.ScribbleLinksUI,
    open_surface_url: "/orders/{recordId}"
end

defmodule AshA2ui.Test.Live.OrderFormsUI do
  @moduledoc false

  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.Test.Live.Order
    surface_id "order_forms"

    component :table do
      fields [:number, :paid]
      row_actions [:destroy]
    end

    component :form do
      fields [:number, :paid]
      create_action :create
      update_action :update
    end
  end
end

defmodule AshA2ui.Test.Live.OrderFormsLive do
  @moduledoc false

  # The page reads its orders again whenever anything is said on "orders".
  use AshA2ui.LiveRenderer,
    ui: AshA2ui.Test.Live.OrderFormsUI,
    pubsub: [module: AshA2ui.Test.PubSub, topics: ["orders"]]
end

defmodule AshA2ui.Test.Live.Shell do
  @moduledoc "Fixture: a shell that finds an order by its number, and a hold by why it is there."

  @behaviour AshA2ui.Shell.Host

  alias AshA2ui.Test.Live.{Hold, Order}

  @impl true
  def entries(_context) do
    surfaces =
      for {id, title} <- [{"orders", "Orders"}, {"holds", "Holds"}, {"reports", "Reports"}],
          do: %{"id" => id, "title" => title, "group" => "Work"}

    %{commands: [], surfaces: surfaces}
  end

  @impl true
  def searchable(_context) do
    [
      %{key: :orders, resource: Order, fields: [:number], path: &"/orders/#{&1}"},
      %{key: :holds, resource: Hold, fields: [:why], label: :order_number, path: &"/holds/#{&1}"}
    ]
  end

  @impl true
  def search_opts(_context), do: []

  @impl true
  def invoke({:open_surface, %{"id" => id}, target}, _context, socket) do
    record = with {:record, id} <- target, do: id
    {:ok, Phoenix.LiveView.push_event(socket, "opened", %{surface: id, record: record})}
  end
end

defmodule AshA2ui.Test.Live.ShellLive do
  @moduledoc false

  use Phoenix.LiveView

  @impl true
  def render(assigns) do
    ~H"""
    <main>
      <h1>Shell</h1>
      <button id="all" phx-click={AshA2ui.Shell.Component.open("launcher")}>All surfaces</button>
      <.live_component module={AshA2ui.Shell.Component} id="shell" host={AshA2ui.Test.Live.Shell} />
    </main>
    """
  end
end

defmodule AshA2ui.Test.Live.Layout do
  @moduledoc false

  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <title>Orders</title>
        <link rel="stylesheet" href="/assets/page.css" />
        <script type="module" src="/assets/page.js">
        </script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end
end

defmodule AshA2ui.Test.Live.Router do
  @moduledoc false

  use Phoenix.Router

  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:put_root_layout, html: {AshA2ui.Test.Live.Layout, :root})
    plug(:protect_from_forgery)
  end

  scope "/" do
    pipe_through :browser
    live("/orders", AshA2ui.Test.Live.OrdersLive)
    live("/scribble", AshA2ui.Test.Live.ScribbleLive)
    live("/scribble-links", AshA2ui.Test.Live.ScribbleLinksLive)
    live("/shell", AshA2ui.Test.Live.ShellLive)
    live("/order-forms", AshA2ui.Test.Live.OrderFormsLive)
  end
end

defmodule AshA2ui.Test.Live.Endpoint do
  @moduledoc false

  use Phoenix.Endpoint, otp_app: :ash_a2ui

  @session_options [store: :cookie, key: "_live", signing_salt: "aaaaaaaa", same_site: "Lax"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])

  plug(Plug.Static, at: "/assets", from: {:ash_a2ui, "../../../../storybook/dist-live"})
  plug(Plug.Session, @session_options)
  plug(AshA2ui.Test.Live.Router)
end

defmodule AshA2ui.Test.Live.Browser do
  @moduledoc """
  A Chromium with one page (storybook/live/browser.js). `run/1` evaluates the body of an
  async JavaScript function of `page`, Playwright's, and returns what it returned.
  """

  use GenServer

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def run(javascript) do
    case GenServer.call(__MODULE__, {:run, javascript}, 60_000) do
      %{"ok" => value} -> value
      %{"error" => error} -> raise "#{error}\n\nin\n\n#{javascript}"
    end
  end

  @impl true
  def init(nil) do
    script = Path.expand("../../storybook/live/browser.js", __DIR__)
    node = System.find_executable("node")
    {:ok, Port.open({:spawn_executable, node}, [:binary, line: 1_000_000, args: [script]])}
  end

  @impl true
  def handle_call({:run, javascript}, _from, port) do
    Port.command(port, [Jason.encode!(javascript), "\n"])

    receive do
      {^port, {:data, {:eol, line}}} -> {:reply, Jason.decode!(line), port}
    end
  end
end

defmodule AshA2ui.Test.Live do
  @moduledoc "What each of these test modules starts: the database, the page and the browser."

  import ExUnit.Callbacks

  alias AshA2ui.Test.Live.{Browser, Endpoint, Repo}

  @doc "Starts them for a test module, in its `setup_all`. Returns the address of the pages."
  def start! do
    catalog = Application.get_env(:ash_a2ui, :catalog)
    Application.put_env(:ash_a2ui, :catalog, :admin_v1)
    on_exit(fn -> Application.put_env(:ash_a2ui, :catalog, catalog || :basic) end)

    Application.put_env(:ash_a2ui, Repo,
      socket_dir: System.fetch_env!("ASH_A2UI_LIVE_SOCKET_DIR"),
      username: "live",
      database: "postgres",
      pool_size: 4,
      log: false
    )

    Application.put_env(:ash_a2ui, Endpoint,
      secret_key_base: String.duplicate("a", 64),
      live_view: [signing_salt: "aaaaaaaaaaaaaaaa"],
      pubsub_server: AshA2ui.Test.PubSub,
      render_errors: [formats: [html: AshA2ui.Test.ErrorHTML], layout: false],
      server: false
    )

    start_supervised!(Repo)
    start_supervised!(Endpoint)

    server =
      start_supervised!({Bandit, plug: Endpoint, port: 0, ip: :loopback, startup_log: false})

    start_supervised!(Browser)
    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)

    "http://localhost:#{port}"
  end
end
