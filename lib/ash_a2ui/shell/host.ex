defmodule AshA2ui.Shell.Host do
  @moduledoc """
  What a host application supplies to the shell (`AshA2ui.Shell`): the
  entries a person may use, and what an invocation does.

      defmodule MyAppWeb.Shell do
        @behaviour AshA2ui.Shell.Host

        @impl true
        def entries(actor) do
          %{commands: MyApp.commands_for(actor), surfaces: MyApp.surfaces_for(actor)}
        end

        @impl true
        def invoke({:open_surface, %{"id" => id}, _target}, _actor, socket),
          do: {:ok, Phoenix.LiveView.push_navigate(socket, to: "/app/" <> id)}

        def invoke({:prompt, text}, _actor, socket), do: ...

        # An entry with an "action" (`AshA2ui.Shell`).
        def invoke({:action, "tour", %{"guide" => guide}}, _actor, socket), do: ...
      end

  `context` is whatever the host passed the component as `context` —
  usually the actor. `entries/1` runs when the shell first opens, not when
  the page mounts, so a page that is never asked for its palette never reads
  anything for it.

  A host that finds records by a business reference also implements the
  optional `searchable/1`, and hands its entries to
  `AshA2ui.Shell.Search.find/3`. With the optional `search_opts/1` beside it,
  the launcher of `AshA2ui.Shell.Component` finds and lists them itself:

        @impl true
        def searchable(actor), do: MyApp.searchable_for(actor)

        @impl true
        def search_opts(actor), do: [actor: actor, tenant: actor.org_id]
  """

  @doc "The commands and surfaces `context` may use, in the ACP wire shapes."
  @callback entries(context :: term()) :: AshA2ui.Shell.entries()

  @doc """
  Run an invocation. `{:ok, socket}` closes the shell (navigate, push an
  event, send the parent a message); `{:error, message}` keeps it open and
  shows the message.
  """
  @callback invoke(AshA2ui.Shell.invocation(), context :: term(), socket :: term()) ::
              {:ok, term()} | {:error, String.t()}

  @doc """
  The surfaces `context` may search, as `AshA2ui.Shell.Search` entries.
  Build them from the same registry and doors as `entries/1`: list only
  surfaces the person may open, each with the attributes that identify one
  of its records and the deep link a hit opens.
  """
  @callback searchable(context :: term()) :: [AshA2ui.Shell.Search.entry()]

  @doc """
  As whom the launcher looks records up: the options of `Ash.read/2`
  (`actor:`, `tenant:`, ...) and `limit:`, the most records listed of one
  surface (5 by default). `nil` looks nothing up.

  Implementing it is what makes `AshA2ui.Shell.Component` list records. A host
  that only implements `searchable/1` has the launcher it had. Both are called
  in the page's process, once for a `context`, when the first text is looked
  up. The reading is not.
  """
  @callback search_opts(context :: term()) :: keyword() | nil

  @optional_callbacks searchable: 1, search_opts: 1
end
