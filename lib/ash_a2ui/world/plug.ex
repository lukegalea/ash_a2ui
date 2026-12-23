# Compiled only with Phoenix LiveView, which is an optional dependency.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.World.Plug do
    @moduledoc """
    Refuses an address that names a world (`?world=`, see `AshA2ui.World`) on a page
    that does not show worlds.

    An `AshA2ui.LiveRenderer` answers for itself. The other pages of an application do
    not: a hand-written LiveView or a controller ignores the parameter, and shows the
    live records under the address of a plan. This answers for them, with a page of the
    host's that has no records.

        # the browser pipeline, after what the page needs (a locale, a session)
        plug AshA2ui.World.Plug, html: {MyAppWeb.WorldRefused, :page}

        # each live_session: a live navigation makes no request
        live_session :app, on_mount: [AshA2ui.World.Plug] do

    `:html` is the function component of that page, drawn in the root layout with status
    404. Its `@address` is the same address without the world, for a link to the live
    records:

        def page(assigns) do
          ~H\"""
          <p>This page only shows the live records, and its address asks for others.</p>
          <a href={@address}>Show the live records</a>
          \"""
        end

    ## What is refused

    A request goes through when

      * its address names no world, or
      * it names one, once, and that is the live one, or
      * it names one, once, and its route is a `LiveRenderer` with `worlds: true`, which
        opens that world or says why it cannot (`AshA2ui.LiveRenderer.worlds?/1`).

    Any other is refused: a world that is not live, one the provider does not know or
    cannot read, `?world[]=`, and an address that names two. Without a provider every
    world is.

    ## Live navigation

    The `on_mount` hook asks the same of each address a LiveView is given, when it is
    mounted and on every patch. For one that is refused it sends the browser to that
    address again, as a request, which the plug answers: nothing the LiveView read is
    drawn. A route that has the hook must have the plug in its pipeline. Without it the
    request raises.
    """

    @behaviour Plug

    alias AshA2ui.{LiveRenderer, World}

    @impl Plug
    def init(opts) do
      {_module, _function} = Keyword.fetch!(opts, :html)
      opts
    end

    @impl Plug
    def call(conn, opts) do
      if refused?(conn.query_string, fn -> view(conn) end) do
        {module, function} = opts[:html]

        conn
        |> Plug.Conn.put_status(:not_found)
        |> Phoenix.Controller.put_format("html")
        |> Phoenix.Controller.put_view(html: module)
        |> Phoenix.Controller.render(function,
          address: World.put_param(address(conn.request_path, conn.query_string), nil)
        )
        |> Plug.Conn.halt()
      else
        conn
      end
    end

    @doc false
    def on_mount(:default, :not_mounted_at_router, _session, socket), do: {:cont, socket}

    def on_mount(:default, _params, _session, socket) do
      {:cont,
       Phoenix.LiveView.attach_hook(socket, :ash_a2ui_world_plug, :handle_params, &follow/3)}
    end

    defp follow(_params, uri, socket) do
      %URI{path: path, query: query} = URI.parse(uri)

      cond do
        not refused?(query || "", fn -> socket.view end) ->
          {:cont, socket}

        Phoenix.LiveView.connected?(socket) ->
          {:halt, Phoenix.LiveView.redirect(socket, to: address(path || "/", query))}

        true ->
          raise "#{inspect(socket.view)} does not show worlds, and its address names one: " <>
                  "add `plug AshA2ui.World.Plug` to the pipeline of its route"
      end
    end

    # Read from the address itself: the params keep only the last of two worlds.
    defp refused?(query, view) do
      named =
        for {key, value} <- URI.query_decoder(query),
            key == "world" or String.starts_with?(key, "world["),
            do: {key, value}

      case named do
        [] -> false
        [{"world", ref}] -> World.open(ref) != nil and not LiveRenderer.worlds?(view.())
        [_malformed] -> not LiveRenderer.worlds?(view.())
        _two_or_more -> true
      end
    end

    defp view(%{private: %{phoenix_router: router}} = conn) do
      case Phoenix.Router.route_info(router, conn.method, conn.request_path, conn.host) do
        %{phoenix_live_view: {view, _action, _opts, _session}} -> view
        _controller_or_none -> nil
      end
    end

    defp address(path, ""), do: path
    defp address(path, query), do: path <> "?" <> query
  end
end
