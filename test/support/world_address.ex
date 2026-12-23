# The pages of a host that are no LiveRenderer, for `AshA2ui.World.Plug`.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.PlainNotesLive do
    @moduledoc "A hand-written LiveView: it reads the live records, and never looks at `?world=`."
    use Phoenix.LiveView

    def mount(_params, _session, socket), do: {:ok, socket}

    def handle_params(params, _uri, socket) do
      {:noreply, assign(socket, notes: Ash.read!(AshA2ui.Test.Worlds.Note), tab: params["tab"])}
    end

    def handle_event("patch", %{"to" => to}, socket), do: {:noreply, push_patch(socket, to: to)}

    def render(assigns) do
      ~H"""
      <p :for={note <- @notes}>{note.body}</p>
      <p id="tab">{@tab}</p>
      """
    end
  end

  defmodule AshA2ui.Test.IsolatedNoteLive do
    @moduledoc "One that is drawn inside another page, with the hook."
    use Phoenix.LiveView

    on_mount(AshA2ui.World.Plug)

    def render(assigns), do: ~H"<p>nested</p>"
  end

  defmodule AshA2ui.Test.PlainNotesController do
    @moduledoc "A controller that does the same."
    use Phoenix.Controller, formats: [:html]

    def index(conn, _params) do
      html(conn, Enum.map_join(Ash.read!(AshA2ui.Test.Worlds.Note), & &1.body))
    end
  end

  defmodule AshA2ui.Test.WorldRefusedHTML do
    @moduledoc "The host's page for an address that names a world where none are shown."
    use Phoenix.Component

    def page(assigns) do
      ~H"""
      <p id="refused">Only the live records</p>
      <a id="live" href={@address}>Show them</a>
      """
    end
  end
end
