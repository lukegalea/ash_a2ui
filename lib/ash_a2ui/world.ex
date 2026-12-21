defmodule AshA2ui.World do
  @moduledoc """
  Worlds: the same surface over records that are not the live ones, such as a
  simulation's, a plan's or a rehearsal's.

  A world is part of the address, as an instant (`AshA2ui.AsOf`) and a
  selection are: `?world=<ref>`. What a reference means is the host's business
  (`AshA2ui.World.Provider`). The library's is that every read of the page is
  of that world, that every action taken on it says so, and that a person can
  always tell.

      config :ash_a2ui, :world_provider, MyApp.Worlds

      use AshA2ui.LiveRenderer, ui: MyAppWeb.OrdersUI, worlds: true

  Outside a LiveView the opened world is passed as `as_of:` is:

      world = AshA2ui.World.open("sim:" <> run_id)
      AshA2ui.Info.build_surface(MyAppWeb.OrdersUI, actor: user, world: world)

  ## Live, refused, or of that world

  `open/1` answers with one of three things:

    * `nil`: the live world. No reference, or one the provider calls live. Nothing about the surface is different then: the messages are
      the ones it had before there were worlds.
    * an opened world. Every read goes through the provider.
    * a refused one: the reference is unknown or malformed, or the provider
      failed, or there is none. The surface says so and has no records. It is never the live
      surface under that reference's address.

  ## What a surface in a world shows

  A line at the top says which world it is and that it is not live, with a
  button to the live one. `/world` of the data model has the `ref` and the
  `label`.

  A component, or a column of a `layout`, may declare `world :live`: it reads the
  live records whatever the world, for a baseline beside a plan. It says that it
  does, over the component. It shows and does not act: it takes no actions, no
  form and no editable fields.

  ## Making a world

  A surface that declares `action :fork_world` has a button that makes a new world
  from the one it shows. The resource's generic action of that name does it:

      action :fork_world, :string do
        argument :from, :string   # the reference shown, nil for the live world
        run MyApp.Planning.Fork   # {:ok, "plan:" <> id}
      end

      # on the surface
      action :fork_world do
        label "Plan from here"
      end

  It answers with the reference of the new world, which `AshA2ui.LiveRenderer`
  with `worlds: true` puts in the address. `from` is the reference the server
  holds: the client names none. It runs as the actor, under the resource's
  policies, and in a world that is not live it carries the world's context as
  every action does. A live surface that declares it says that it is live, so the
  button has something to stand beside; every other live surface is unchanged.
  With `allow_nil? false` on `from` the live one offers none. Nothing here makes
  a world's records live: that is an action of the host on the live records.

  ## Reads

  Every read goes through the provider: the rows of tables, boards, calendars
  and dynamic sections, their counts, facets and filter values, the record of a
  context and its options, relationship options, loaded relationships, the
  record an action is taken on, the rows of an export and of a refresh, and the
  values of reports and charts. A filter or a search through a relationship goes
  by the related records of the world. Sources written by the host are given the world
  (`AshA2ui.World.Source`).

  These are not part of a surface and read the live records: the search of the
  shell (`AshA2ui.Shell.Search`), the references of a canvas document
  (`AshA2ui.Canvas.ObjectResolver`), the `render_a2ui` action of a resource,
  which is given no world, and a surface another page opens, whose address has
  no `?world=`.

  ## Actions

  An action runs in the tenant the world is read in, with the provider's
  `action_context/2`, and so do the reasons that refuse it (`AshA2ui.Refusal`). The record it is taken on, and every record a form, a cell or a
  prompt picks, is first looked for in the world, so that one of the live records the
  browser names is not found. An action that ran on a page whose world is then gone is
  said to be done, and the page not to have been read again.
  """

  import Ash.Expr, only: [expr: 1]

  alias Ash.Error.Query.NotFound
  alias Ash.Query.Exists
  alias Ash.Resource.Info, as: ResourceInfo
  alias AshA2ui.ReaderQuery
  alias AshA2ui.World.Refused

  require Logger

  @enforce_keys [:ref]
  defstruct [:ref, :provider, :value, :label, :refused]

  @typedoc """
  A world that is not live. `value` is the provider's own term and `label` what
  it calls it. `refused` says why it is not read: the provider's reason, or
  `:malformed` (the reference is not a text), `:failed` (the provider could not
  open it), `:unsupported` (the page shows the live one only),
  `:unreadable` (it could not say how to read it) or `:unrunnable` (it
  could not say what an action must carry). `nil` is the live world.
  """
  @type t :: %__MODULE__{
          ref: term,
          provider: module | nil,
          value: term,
          label: String.t() | nil,
          refused:
            nil
            | {:reason, String.t()}
            | :malformed
            | :failed
            | :unsupported
            | :unreadable
            | :unrunnable
        }

  # --- opening ---------------------------------------------------------------

  @doc """
  The world a `?world=` value names: `nil` for the live one, and for no value,
  else an opened or a refused world (see the moduledoc). Without a provider
  nothing can say what a value names, so every one is refused.
  """
  @spec open(term) :: t | nil
  def open(nil), do: nil

  def open(ref) do
    case provider() do
      nil ->
        Logger.error("world #{inspect(ref)}: no :world_provider is configured; refused")
        %__MODULE__{ref: ref, refused: :failed}

      provider ->
        open(provider, ref)
    end
  end

  @doc false
  def provider, do: ScopedEnv.get_env(:ash_a2ui, :world_provider)

  defp open(provider, ref) when is_binary(ref) do
    world = %__MODULE__{ref: ref, provider: provider}

    with true <- String.valid?(ref) || :malformed,
         {:ok, value} <- parsed(ask(world, :parse, fn -> provider.parse(ref) end)),
         {:ok, live?} when is_boolean(live?) <-
           ask(world, :live?, fn -> provider.live?(value) end),
         {:ok, label} <- ask(world, :label, fn -> provider.label(value) end),
         true <- says_something?(label) || :unnamed do
      if live?, do: nil, else: %{world | value: value, label: label}
    else
      :unnamed ->
        log(world, :label, "returned no text a person could read")
        %{world | refused: :failed}

      :malformed ->
        %{world | refused: :malformed}

      {:reason, reason} ->
        %{world | refused: {:reason, reason}}

      _failed ->
        %{world | refused: :failed}
    end
  end

  defp open(provider, ref),
    do: %__MODULE__{ref: ref, provider: provider, refused: :malformed}

  defp parsed({:ok, {:ok, value}}), do: {:ok, value}

  defp parsed({:ok, {:error, reason}}),
    do: if(says_something?(reason), do: {:reason, reason}, else: :failed)

  defp parsed(_failed), do: :failed

  # A text with at least one character that is drawn. Blanks and characters of
  # no width would leave "You are looking at , not at the live records."
  defp says_something?(text),
    do: is_binary(text) and String.valid?(text) and text =~ ~r/[^\p{Z}\p{C}]/u

  @doc false
  # The world a page that shows the live records only was asked for: `nil` for the
  # live one, else it is refused. Its rows would be taken for the world's.
  @spec open_unread(term) :: t | nil
  def open_unread(ref) do
    case open(ref) do
      %__MODULE__{refused: nil} = world -> %{world | refused: :unsupported}
      live_or_refused -> live_or_refused
    end
  end

  @doc "`open/1` for a params map: the world under `\"world\"`."
  @spec from_params(map | term) :: t | nil
  def from_params(%{"world" => ref}), do: open(ref)
  def from_params(_params), do: nil

  @doc """
  A path with its `world` query parameter set to a reference, or removed for
  `nil`. Every other parameter is kept.

      iex> AshA2ui.World.put_param("/app/orders?ctx[order]=1", "sim:7")
      "/app/orders?ctx%5Border%5D=1&world=sim%3A7"

      iex> AshA2ui.World.put_param("/app/orders?world=sim%3A7&q[f][]=a&q[f][]=b", nil)
      "/app/orders?q%5Bf%5D%5B%5D=a&q%5Bf%5D%5B%5D=b"
  """
  @spec put_param(String.t(), String.t() | nil) :: String.t()
  def put_param(path, ref) when is_binary(path) do
    %URI{path: base, query: query} = URI.parse(path)

    # In order, and every value of a repeated one.
    kept =
      (query || "")
      |> URI.query_decoder()
      |> Enum.reject(fn {key, _value} -> key == "world" or String.starts_with?(key, "world[") end)

    case URI.encode_query(if(ref, do: kept ++ [{"world", ref}], else: kept)) do
      "" -> base || "/"
      encoded -> (base || "/") <> "?" <> encoded
    end
  end

  # --- the `world:` option -----------------------------------------------------

  @doc false
  # The world of a set of options: `nil` when they name none. Anything but
  # what open/1 answers is the caller's mistake: a bare reference would
  # otherwise be read as no world at all.
  @spec of(keyword) :: t | nil
  def of(opts) do
    case Keyword.get(opts, :world) do
      nil ->
        nil

      %__MODULE__{} = world ->
        world

      other ->
        raise ArgumentError,
              ":world takes what AshA2ui.World.open/1 returns, got: #{inspect(other)}"
    end
  end

  @doc false
  # The option as it is carried beside `as_of:`, for the functions below.
  @spec read_opt(keyword) :: keyword
  def read_opt(opts) do
    case of(opts) do
      nil -> []
      world -> [world: world]
    end
  end

  @doc false
  @spec refused?(t | keyword | nil) :: boolean
  def refused?(nil), do: false
  def refused?(%__MODULE__{refused: refused}), do: refused != nil
  def refused?(opts) when is_list(opts), do: opts |> of() |> refused?()

  @doc false
  # The options of one component's reads: one that declares `world :live`
  # reads no world. Takes a component, or a map that has one (a table, a
  # detail).
  @spec for_component(keyword, term) :: keyword
  def for_component(opts, %{component: component}), do: for_component(opts, component)

  def for_component(opts, %AshA2ui.Component{world: :live}), do: Keyword.delete(opts, :world)
  def for_component(opts, _component), do: opts

  # --- reads -----------------------------------------------------------------

  # Where a query built by for_read/4 says which world it reads, for the
  # conditions the library adds to it.
  @query_world :ash_a2ui_world

  @doc false
  # `Ash.Query.for_read/4` in the world of `opts`: the one way a surface's
  # reads are built. Without a world it is that function.
  @spec for_read(module, atom, map, keyword) :: Ash.Query.t()
  def for_read(resource, action, args, opts) do
    world = of(opts)
    opts = Keyword.delete(opts, :world)

    if world do
      resource
      |> Ash.Query.new()
      |> prepare(world)
      |> Ash.Query.set_context(%{@query_world => world})
      |> Ash.Query.for_read(action, args, merge(opts, read_options(world, opts)))
    else
      Ash.Query.for_read(resource, action, args, opts)
    end
  end

  @doc false
  # `Ash.get/3` in the world of `opts`, which have the read `:action` and the
  # `:load`: a record the world does not have is not found, as one the actor
  # may not read is.
  @spec get(module, term, keyword) :: {:ok, Ash.Resource.record()} | {:error, term}
  def get(resource, id, opts) do
    if of(opts) do
      {action, opts} = Keyword.pop(opts, :action)
      {loads, opts} = Keyword.pop(opts, :load, [])

      with {:ok, key} <- Ash.Filter.get_filter(resource, id),
           {:ok, %{} = record} <-
             resource
             |> for_read(action, %{}, opts)
             |> Ash.Query.do_filter(key)
             |> load(loads, opts)
             |> Ash.read_one() do
        {:ok, record}
      else
        {:ok, nil} ->
          {:error, NotFound.exception(primary_key: id, resource: resource)}

        {:error, error} ->
          {:error, error}
      end
    else
      Ash.get(resource, id, Keyword.delete(opts, :world))
    end
  end

  @doc false
  # `Ash.Query.load/2` in the world of `opts`: a loaded relationship is read
  # through the provider as the rows are.
  @spec load(Ash.Query.t(), term, keyword) :: Ash.Query.t()
  def load(query, loads, opts) do
    case of(opts) do
      nil ->
        Ash.Query.load(query, loads)

      world ->
        context = world |> read_options(Keyword.delete(opts, :world)) |> Keyword.get(:context)
        Ash.Query.load(query, world_loads(query.resource, loads, world, context || %{}))
    end
  end

  # The statements of one relationship are read together, once.
  defp world_loads(resource, loads, world, context) do
    {related, own} =
      loads
      |> List.wrap()
      |> Enum.split_with(&(relationship(resource, &1) != nil))

    nested =
      related
      |> Enum.group_by(&load_name/1, &load_nested/1)
      |> Enum.map(fn {name, nested} ->
        destination = ResourceInfo.related(resource, name)

        {name,
         destination
         |> Ash.Query.new()
         |> prepare(world)
         |> Ash.Query.set_context(context)
         |> Ash.Query.load(world_loads(destination, Enum.concat(nested), world, context))}
      end)

    own ++ nested
  end

  defp relationship(resource, load) do
    case load_name(load) do
      name when is_atom(name) -> ResourceInfo.relationship(resource, name)
      _a_calculation_or_aggregate -> nil
    end
  end

  defp load_name({name, _nested}), do: name
  defp load_name(load), do: load

  defp load_nested({_name, nested}), do: List.wrap(nested)
  defp load_nested(_name), do: []

  @doc false
  # What a condition on a field of related records filters `query` by:
  # `condition` is given the reference to the field at the end of `path`. In a
  # world each relationship on the way is narrowed to that world's records, as
  # a loaded one is, so a live record is no reason for a row to be found.
  @spec related(Ash.Query.t(), [atom, ...], (term -> term)) :: term
  def related(%{resource: resource, context: context}, path, condition) do
    {relationships, [field]} = Enum.split(path, -1)

    case context do
      %{@query_world => world} when relationships != [] ->
        exists(resource, relationships, world, condition.(ReaderQuery.ref(field)))

      _live ->
        condition.(ReaderQuery.ref(relationships, field))
    end
  end

  defp exists(_resource, [], _world, condition), do: condition

  defp exists(resource, [name | rest], world, condition) do
    destination = ResourceInfo.related(resource, name)
    inner = exists(destination, rest, world, condition)

    narrowed =
      case own_filter(destination, world) do
        nil -> inner
        filter -> expr(^filter and ^inner)
      end

    Exists.new([name], narrowed)
  end

  @doc false
  # The same for an aggregate over `path`: the filters of the relationships on
  # the way to the last one, whose own query is built by for_read/4.
  @spec join_filters(module, [atom], keyword) :: %{[atom] => term}
  def join_filters(resource, path, opts) do
    case of(opts) do
      nil ->
        %{}

      world ->
        for length <- 1..(length(path) - 1)//1,
            step = Enum.take(path, length),
            filter = own_filter(ResourceInfo.related(resource, step), world),
            into: %{},
            do: {step, filter}
    end
  end

  defp own_filter(resource, world) do
    case resource |> Ash.Query.new() |> prepare(world) do
      %{filter: %Ash.Filter{expression: expression}} -> expression
      _unfiltered -> nil
    end
  end

  defp prepare(%{resource: resource} = query, world) do
    open!(world)

    case ask(world, :prepare_query, fn -> world.provider.prepare_query(query, world.value) end) do
      {:ok, %Ash.Query{resource: ^resource} = prepared} ->
        case unreadable(prepared) do
          nil -> prepared
          problem -> refuse!(world, :prepare_query, problem)
        end

      {:ok, _} ->
        refuse!(world, :prepare_query, "did not return a query of #{inspect(resource)}")

      :failed ->
        refuse!(world)
    end
  end

  # The tenant and the instant of a read are options: the surface's own would
  # win over those of the query, and an action would be given neither.
  defp unreadable(%{valid?: false, errors: errors}),
    do: "returned a query with errors: #{Enum.map_join(errors, "; ", &error_text/1)}"

  defp unreadable(%{tenant: tenant}) when tenant != nil,
    do: "set the tenant of the query, which read_options/2 names"

  defp unreadable(%{as_of: as_of}) when as_of != nil,
    do: "set the instant of the query, which read_options/2 names"

  defp unreadable(_query), do: nil

  defp error_text(error) when is_exception(error), do: Exception.message(error)
  defp error_text(error), do: inspect(error)

  defp read_options(world, opts) do
    open!(world)

    with {:ok, options} <-
           ask(world, :read_options, fn -> world.provider.read_options(world.value, opts) end),
         nil <- misread(options) do
      options
    else
      :failed -> refuse!(world)
      problem -> refuse!(world, :read_options, problem)
    end
  end

  @read_options [:tenant, :context, :as_of]

  defp misread(options) do
    if Keyword.keyword?(options) do
      Enum.find_value(options, fn
        {:tenant, nil} -> "returned no tenant as the `:tenant`"
        {:tenant, _tenant} -> nil
        {:context, %{} = context} when not is_struct(context) -> nil
        {:context, _other} -> "returned a `:context` that is not a map"
        {:as_of, as_of} when is_struct(as_of, DateTime) -> nil
        {:as_of, _other} -> "returned an `:as_of` that is not a DateTime"
        {name, _} -> "returned #{inspect(name)}; it can return #{inspect(@read_options)}"
      end)
    else
      "did not return a keyword list"
    end
  end

  defp merge(opts, world_opts) do
    Keyword.merge(opts, world_opts, fn
      :context, %{} = own, %{} = world -> deep_merge(own, world)
      _option, _own, world -> world
    end)
  end

  # --- sources of the host ------------------------------------------------------

  @doc false
  # What a source of the host (a module, or a module, function and arguments)
  # is told of the world, to be merged over what it is told of the surface: the
  # provider's own term as `:world`, with the `:tenant` and `:as_of` it names,
  # when the source has said that it reads worlds; nothing in the live world;
  # else why it is not asked.
  @spec source_opt(keyword, module | {module, atom, list}) ::
          {:ok, keyword} | {:error, String.t()}
  def source_opt(opts, {source, _function, _arguments}), do: source_opt(opts, source)

  def source_opt(opts, source) do
    case of(opts) do
      nil ->
        {:ok, []}

      world ->
        open!(world)

        if knows_worlds?(source),
          do: {:ok, [world: world.value] ++ place(world, opts)},
          else: {:error, "it does not say that it knows worlds (AshA2ui.World.Source)"}
    end
  end

  # One that cannot say is one that does not.
  defp knows_worlds?(source) do
    Code.ensure_loaded?(source) and function_exported?(source, :worlds?, 0) and
      source.worlds?() == true
  rescue
    error ->
      Logger.error("#{inspect(source)}.worlds? raised #{inspect(error.__struct__)}")
      false
  catch
    _kind, _reason -> false
  end

  # Where the world's records are, as its reads are told.
  defp place(world, opts) do
    world
    |> read_options(Keyword.delete(opts, :world))
    |> Keyword.take([:tenant, :as_of])
  end

  # --- actions --------------------------------------------------------------------

  @doc false
  # The options of an action on `resource`: in a world, with the provider's
  # `action_context/2` in their `context`, and in the tenant the world is read
  # in, so that it writes where the row it was taken on was read. The one way a
  # surface's actions get their options.
  @spec action_opts(keyword, module, atom) :: keyword
  def action_opts(opts, resource, action) do
    world = of(opts)
    opts = Keyword.delete(opts, :world)

    if world do
      opts = Keyword.merge(opts, writable!(world, resource, opts))
      context = action_context(world, [resource: resource, action: action] ++ opts)
      Keyword.update(opts, :context, context, &deep_merge(&1 || %{}, context))
    else
      opts
    end
  end

  # The tenant an action on `resource` writes in. A world that cannot be read is
  # not written to either: the page still shows what it read when it could be,
  # and a create reads nothing that would say so.
  defp writable!(world, resource, opts) do
    resource |> Ash.Query.new() |> prepare(world)
    world |> place(opts) |> Keyword.take([:tenant])
  rescue
    _unreadable in Refused ->
      reraise Refused, [world: %{world | refused: :unrunnable}], __STACKTRACE__
  end

  defp action_context(world, opts) do
    open!(world)

    case ask(world, :action_context, fn -> world.provider.action_context(world.value, opts) end) do
      {:ok, %{} = context} when map_size(context) > 0 and not is_struct(context) ->
        context

      {:ok, _} ->
        unrunnable!(
          world,
          "#{inspect(world.provider)}.action_context returned no map with a key in it"
        )

      :failed ->
        raise Refused, world: %{world | refused: :unrunnable}
    end
  end

  @doc false
  # What a host function that runs an action in place of the library (the `via`
  # of an `action` entity) is told: the world and what the action must carry.
  # One that does not say that it knows worlds is not called in one.
  @spec delegate_context(keyword, module, module, atom) :: map
  def delegate_context(opts, delegate, resource, action) do
    with world when world != nil <- of(opts),
         tenant = writable!(world, resource, opts),
         {:ok, told} <- source_opt(opts, delegate) do
      own = opts |> Keyword.delete(:world) |> Keyword.merge(tenant)

      told
      |> Map.new()
      |> Map.put(
        :action_context,
        action_context(world, [resource: resource, action: action] ++ own)
      )
    else
      nil ->
        %{}

      {:error, reason} ->
        unrunnable!(of(opts), "#{inspect(action)} runs #{inspect(delegate)}, and #{reason}")
    end
  end

  @spec unrunnable!(t, String.t()) :: no_return
  defp unrunnable!(world, problem) do
    Logger.error("world #{inspect(world.ref)}: #{problem}; the action was refused")
    raise Refused, world: %{world | refused: :unrunnable}
  end

  # --- refusing --------------------------------------------------------------------

  defp open!(%{refused: nil}), do: :ok
  defp open!(world), do: raise(Refused, world: world)

  @spec refuse!(t) :: no_return
  defp refuse!(world), do: raise(Refused, world: %{world | refused: :unreadable})

  @spec refuse!(t, atom, String.t()) :: no_return
  defp refuse!(world, function, problem) do
    log(world, function, problem)
    refuse!(world)
  end

  # The provider is the host's code: whatever it raises refuses the world. The
  # exception is logged by its name and message, never shown.
  defp ask(world, function, fun) do
    {:ok, fun.()}
  rescue
    error ->
      log(world, function, "raised #{inspect(error.__struct__)}: #{Exception.message(error)}")
      :failed
  catch
    kind, _reason ->
      log(world, function, "ended with #{inspect(kind)}")
      :failed
  end

  defp log(world, function, problem) do
    Logger.error(
      "world #{inspect(world.ref)}: #{inspect(world.provider)}.#{function} #{problem}; refused"
    )
  end

  defp deep_merge(left, right) do
    Map.merge(left, right, fn
      _key, %{} = left, %{} = right when not is_struct(left) and not is_struct(right) ->
        deep_merge(left, right)

      _key, _left, right ->
        right
    end)
  end
end
