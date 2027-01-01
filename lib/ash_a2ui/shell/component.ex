# The component is a Phoenix rendering, guarded like the LiveView transport
# for the NO_PHOENIX CI job.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Shell.Component do
    @moduledoc """
    The shell in a page: a command palette (`ctrl+p`) and a surface launcher
    (`ctrl+k`) over whatever LiveView renders it. Mount it once, in the
    app layout:

        <.live_component
          module={AshA2ui.Shell.Component}
          id="a2ui-shell"
          host={MyAppWeb.Shell}
          context={@current_user}
        />

    and add the hook (`priv/js/ash_a2ui_shell_hook.js`) to the LiveSocket:

        import {AshA2uiShell} from "../../deps/ash_a2ui/priv/js/ash_a2ui_shell_hook.js"
        let liveSocket = new LiveSocket("/live", Socket, {hooks: {AshA2uiShell, ...}})

    ## Attributes

      * `:id` (required) — the DOM id. The input, list and rows derive theirs.
      * `:host` (required) — a module implementing `AshA2ui.Shell.Host`.
      * `:context` — passed to the host's callbacks; usually the actor. A
        changed context drops the entries the shell had read. A host that
        offers surfaces for where the person is (`here`) passes that place
        in it too, so another page reads them again.
      * `:keys` — the key table, default `AshA2ui.Shell.keys/0`.
      * `:locale`, `:gettext_backend`, `:gettext_fn` — translate the shell's
        own words (`AshA2ui.L10n`), from the `ash_a2ui` domain. The words of
        the host's entries are the host's.

    ## Records

    When the host says as whom to read them (`c:AshA2ui.Shell.Host.search_opts/1`),
    the launcher also looks the typed text up as a reference
    (`AshA2ui.Shell.Search`), and lists the records it names under the
    surfaces. Choosing one is `{:open_surface, entry, {:record, id}}`, as
    `/open` gives it, and the host authorizes it again.

      * Typing never waits for it. The read is in a task, once typing has
        paused for 150 ms. Text under three characters is not looked up.
      * Enter before the answer opens the record, when the answer is one
        record and no surface matched.
      * At most 5 records of one surface are listed, and 8 in all. The line
        under the list says when there are more.
      * That no record was found, and that a surface could not be searched,
        are two different lines (`#<id>-status` and `#<id>-failed`). The
        second has a button that looks again. A screen reader reads both as
        they come.

    ## Events

    The hook pushes these to the component; a test can push them with
    `render_hook/3` on the component's root:

      * `"shell:open"` `%{"mode" => "palette" | "launcher"}`, optionally with
        `"query"` to start from;
      * `"shell:move"` `%{"by" => 1 | -1}` — the arrow keys;
      * `"shell:close"` — escape.

    ## DOM ids

    The input, list and rows take theirs from `:id` (`<id>-input`,
    `<id>-list`, `<id>-item-<n>`). The heading of the records is
    `<id>-records`. The heading of the host's `here` group
    (`t:AshA2ui.Shell.entries/0`) is `<id>-here`, in whatever language the host
    wrote it; there is no such element when the host offers nothing here.

    The input posts `"shell:filter"` as it changes and `"shell:run"` on
    enter, which runs the highlighted row; clicking a row posts
    `"shell:choose"`.

    Anything can open the shell without a key: `open/1` is a `JS` command
    that dispatches the window event the hook listens for.

    It renders in the shared neobrutalist vocabulary (2px borders, hard
    shadows, `--a2ui-*` tokens with fallbacks) and needs no host CSS.
    """

    use Phoenix.LiveComponent

    import AshA2ui.Gettext, only: [msg: 1]

    alias AshA2ui.{L10n, Shell, TaskWrapper}
    alias AshA2ui.Shell.Records
    alias Phoenix.LiveView.JS

    # A lookup waits for a pause in typing this long, and for this many characters.
    @pause 150
    @shortest 3

    # `text` is what is being looked up or was, `ref` tells its answer from that of a lookup
    # before it, `enter?` is an Enter that came before the answer.
    @no_lookup %{
      text: nil,
      ref: nil,
      waiting?: false,
      enter?: false,
      rows: [],
      status: "",
      failed: ""
    }

    @doc """
    A `JS` command that opens the shell in `mode` (`"palette"` or
    `"launcher"`), for a button: `phx-click={AshA2ui.Shell.Component.open("launcher")}`.
    """
    @spec open(String.t(), JS.t()) :: JS.t()
    def open(mode \\ "palette", js \\ %JS{}) when mode in ["palette", "launcher"] do
      JS.dispatch(js, "ash_a2ui:shell", detail: %{mode: mode})
    end

    @impl true
    def mount(socket) do
      {:ok,
       assign(socket,
         open?: false,
         mode: :palette,
         query: "",
         items: [],
         active: 0,
         entries: nil,
         searched: nil,
         lookup: @no_lookup,
         error: nil
       )}
    end

    @impl true
    def update(assigns, socket) do
      socket =
        socket
        |> assign(:id, assigns.id)
        |> assign(:host, assigns.host)
        |> assign(:context, Map.get(assigns, :context))
        |> assign(:keys, Map.get(assigns, :keys) || Shell.keys())
        |> assign(:l10n, l10n(assigns))

      # Another actor's entries and records are not this one's.
      socket =
        if changed?(socket, :context),
          do: socket |> assign(entries: nil, searched: nil) |> drop_lookup() |> again(),
          else: socket

      {:ok, socket}
    end

    @impl true
    def handle_event("shell:open", params, socket) do
      socket =
        socket
        |> ensure_entries()
        |> assign(open?: true, mode: mode(params["mode"]), error: nil)
        |> filter(params["query"] || "")

      {:noreply, socket}
    end

    def handle_event("shell:close", _params, socket), do: {:noreply, close(socket)}

    def handle_event("shell:filter", %{"query" => query}, socket),
      do: {:noreply, socket |> assign(:error, nil) |> filter(query)}

    def handle_event("shell:move", %{"by" => by}, socket) do
      count = length(socket.assigns.items)
      step = if by in [-1, "-1"], do: -1, else: 1

      active =
        if count == 0, do: 0, else: Integer.mod(socket.assigns.active + step, count)

      {:noreply, assign(socket, :active, active)}
    end

    def handle_event("shell:choose", %{"index" => index}, socket) do
      case Integer.parse(to_string(index)) do
        {i, ""} -> run(Enum.at(socket.assigns.items, i), socket)
        _bad -> {:noreply, socket}
      end
    end

    def handle_event("shell:run", params, socket) do
      query = params["query"]

      # Enter can arrive before the last change did: route what was typed.
      socket =
        if is_binary(query) and query != socket.assigns.query,
          do: filter(socket, query),
          else: socket

      case socket.assigns do
        %{items: [], lookup: %{waiting?: true} = lookup} ->
          {:noreply, assign(socket, :lookup, %{lookup | enter?: true})}

        %{items: items, active: active} ->
          run(Enum.at(items, active), socket)
      end
    end

    def handle_event("shell:look-again", _params, socket),
      do: {:noreply, socket |> drop_lookup() |> filter(socket.assigns.query)}

    # -- records -------------------------------------------------------------

    @impl true
    def handle_async({:pause, ref}, {:ok, _slept}, %{assigns: %{lookup: %{ref: ref}}} = socket) do
      text = socket.assigns.lookup.text

      case ensure_searched(socket) do
        %{assigns: %{searched: {[_ | _] = entries, opts}}} = socket ->
          {:noreply,
           start_async(
             socket,
             {:records, ref},
             TaskWrapper.bind(fn -> Records.find(text, entries, opts) end)
           )}

        # There is nothing this person may look in, so nothing is said of it.
        socket ->
          {:noreply, answer(socket, %{rows: [], status: "", failed: ""})}
      end
    end

    def handle_async({:records, ref}, {:ok, found}, %{assigns: %{lookup: %{ref: ref}}} = socket) do
      %{lookup: lookup, entries: entries, l10n: l10n} = socket.assigns
      surfaces = Map.get(entries || %{}, :surfaces, [])
      socket = answer(socket, Records.found(found, lookup.text, surfaces, l10n))

      case socket.assigns do
        %{items: [%{section: "records"} = record], lookup: %{failed: ""}} when lookup.enter? ->
          run(record, socket)

        _listed ->
          {:noreply, socket}
      end
    end

    def handle_async(
          {:records, ref},
          {:exit, _reason},
          %{assigns: %{lookup: %{ref: ref}}} = socket
        ),
        do: {:noreply, answer(socket, Records.unavailable(socket.assigns.l10n))}

    # A pause that the next key ended, or the answer to what was typed before it.
    def handle_async(_name, _result, socket), do: {:noreply, socket}

    defp run(nil, socket), do: {:noreply, socket}
    defp run(%{action: :none}, socket), do: {:noreply, socket}

    defp run(%{action: {:complete, text}}, socket),
      do: {:noreply, socket |> filter(text) |> push_event("ash_a2ui:shell:input", %{value: text})}

    defp run(%{action: {:mode, mode}}, socket),
      do: {:noreply, socket |> assign(:mode, mode) |> filter("")}

    defp run(%{action: {:invoke, :launcher}}, socket),
      do: run(%{action: {:mode, :launcher}}, socket)

    defp run(%{action: {:invoke, invocation}}, socket) do
      %{host: host, context: context} = socket.assigns

      case host.invoke(invocation, context, close(socket)) do
        {:ok, socket} -> {:noreply, socket}
        {:error, message} -> {:noreply, assign(socket, :error, message)}
      end
    end

    # What is open lists what the new context may use.
    defp again(%{assigns: %{open?: true, query: query}} = socket),
      do: socket |> ensure_entries() |> filter(query)

    defp again(socket), do: socket

    defp ensure_entries(%{assigns: %{entries: nil}} = socket) do
      %{host: host, context: context} = socket.assigns
      assign(socket, :entries, host.entries(context))
    end

    defp ensure_entries(socket), do: socket

    defp filter(socket, query) do
      socket
      |> assign(query: query, active: 0)
      |> look_up(reference(socket, query))
      |> list()
    end

    # The records follow the rows of the shell, so that their coming moves no row.
    defp list(%{assigns: assigns} = socket) do
      items = Shell.items(assigns.mode, assigns.query, assigns.entries || %{}, assigns.l10n)
      assign(socket, :items, items ++ assigns.lookup.rows)
    end

    # The text to look up, if it can be a reference and the host has its records looked up.
    defp reference(%{assigns: %{mode: :launcher, host: host}}, query) do
      text = String.trim(query)

      if String.length(text) >= @shortest and not String.starts_with?(text, "/") and
           searches?(host),
         do: text
    end

    defp reference(_socket, _query), do: nil

    defp searches?(host) do
      Code.ensure_loaded?(host) and function_exported?(host, :search_opts, 1) and
        function_exported?(host, :searchable, 1)
    end

    defp look_up(%{assigns: %{lookup: %{text: text}}} = socket, text), do: socket
    defp look_up(socket, nil), do: drop_lookup(socket)

    # The next key ends a pause, but not a read: that would drop its database connection.
    defp look_up(socket, text) do
      ref = make_ref()
      waiting = Map.merge(@no_lookup, Records.waiting(socket.assigns.l10n))

      socket
      |> drop_lookup()
      |> assign(:lookup, %{waiting | text: text, ref: ref, waiting?: true})
      |> start_async({:pause, ref}, fn -> Process.sleep(@pause) end)
    end

    defp drop_lookup(%{assigns: %{lookup: %{ref: ref}}} = socket),
      do: socket |> cancel_async({:pause, ref}) |> assign(:lookup, @no_lookup)

    defp answer(%{assigns: %{lookup: lookup}} = socket, said) do
      socket
      |> assign(:lookup, Map.merge(%{lookup | waiting?: false, enter?: false}, said))
      |> list()
    end

    defp ensure_searched(%{assigns: %{searched: nil, host: host, context: context}} = socket) do
      case host.search_opts(context) do
        nil -> assign(socket, :searched, {[], []})
        opts -> assign(socket, :searched, {host.searchable(context), opts})
      end
    end

    defp ensure_searched(socket), do: socket

    defp l10n(assigns) do
      assigns
      |> Map.take([:locale, :gettext_backend, :gettext_fn, :metadata_domain])
      |> Enum.reject(fn {_option, value} -> is_nil(value) end)
      |> L10n.new()
    end

    defp close(socket) do
      socket
      |> drop_lookup()
      |> assign(open?: false, query: "", items: [], active: 0, error: nil)
    end

    defp mode("launcher"), do: :launcher
    defp mode(_palette), do: :palette

    @impl true
    def render(assigns) do
      assigns =
        assigns
        |> assign(:keys_json, Jason.encode!(assigns.keys))
        |> assign(:rows, rows(assigns.items))
        |> assign(:palette_key, Shell.key_for(:palette, assigns.keys))
        |> assign(:launcher_key, Shell.key_for(:launcher, assigns.keys))
        |> assign(
          :searches?,
          assigns.mode == :launcher and assigns.open? and searches?(assigns.host)
        )

      ~H"""
      <div
        id={@id}
        phx-hook="AshA2uiShell"
        phx-target={@myself}
        data-keys={@keys_json}
        data-open={to_string(@open?)}
        data-mode={@mode}
      >
        <div
          :if={@open?}
          id={"#{@id}-overlay"}
          style="position:fixed;inset:0;z-index:1000;display:flex;align-items:flex-start;justify-content:center;padding:10vh 1rem 1rem;"
        >
          <div
            id={"#{@id}-backdrop"}
            aria-hidden="true"
            phx-click="shell:close"
            phx-target={@myself}
            style="position:absolute;inset:0;background:rgba(0,0,0,0.45);"
          >
          </div>
          <div
            id={"#{@id}-dialog"}
            role="dialog"
            aria-modal="true"
            aria-label={title(@mode, @l10n)}
            style="position:relative;width:100%;max-width:40rem;max-height:75vh;display:flex;flex-direction:column;
                   background:var(--a2ui-color-surface, #fff);color:var(--a2ui-color-on-surface, #111827);
                   border:2px solid var(--a2ui-color-border, #111827);border-radius:var(--a2ui-border-radius, 5px);
                   box-shadow:4px 4px 0 0 var(--a2ui-color-border, #111827);
                   font-family:var(--a2ui-font-family, inherit);font-size:var(--a2ui-font-size-m, 0.875rem);"
          >
            <form
              id={"#{@id}-form"}
              phx-change="shell:filter"
              phx-submit="shell:run"
              phx-target={@myself}
              style="margin:0;padding:0.75rem;border-bottom:2px solid var(--a2ui-color-border, #111827);"
            >
              <label for={"#{@id}-input"} style="display:block;font-weight:700;margin-bottom:0.375rem;">
                {title(@mode, @l10n)}
              </label>
              <input
                id={"#{@id}-input"}
                name="query"
                type="text"
                value={@query}
                autocomplete="off"
                spellcheck="false"
                role="combobox"
                aria-expanded={to_string(@rows != [])}
                aria-controls={"#{@id}-list"}
                aria-activedescendant={@rows != [] && "#{@id}-item-#{@active}"}
                placeholder={placeholder(@mode, @searches?, @l10n)}
                phx-debounce="50"
                style="width:100%;box-sizing:border-box;padding:0.5rem 0.625rem;
                       background:var(--a2ui-color-input, #fff);color:var(--a2ui-color-on-input, #111827);
                       border:2px solid var(--a2ui-color-border, #111827);border-radius:var(--a2ui-textfield-border-radius, 5px);
                       font:inherit;"
              />
              <p
                :if={@error}
                id={"#{@id}-error"}
                role="alert"
                style="margin:0.5rem 0 0;color:var(--a2ui-marker-danger-background, #dc2626);font-weight:700;"
              >
                {@error}
              </p>
            </form>

            <ul
              id={"#{@id}-list"}
              role={if @rows == [], do: "presentation", else: "listbox"}
              aria-label={if @rows != [], do: title(@mode, @l10n)}
              style="list-style:none;margin:0;padding:0.375rem;overflow-y:auto;flex:1 1 auto;"
            >
              <%= for row <- @rows do %>
                <li
                  :if={row.header}
                  id={row.item[:section] && "#{@id}-#{row.item.section}"}
                  data-shell-section={row.item[:section]}
                  role="presentation"
                  style="padding:0.5rem 0.625rem 0.25rem;font-size:var(--a2ui-font-size-xs, 0.75rem);font-weight:700;text-transform:uppercase;letter-spacing:0.04em;opacity:0.7;"
                >
                  {row.header}
                </li>
                <li
                  id={"#{@id}-item-#{row.index}"}
                  role="option"
                  aria-selected={to_string(row.index == @active)}
                  aria-disabled={row.item.action == :none && "true"}
                  data-shell-item
                  phx-click="shell:choose"
                  phx-value-index={row.index}
                  phx-target={@myself}
                  style={row_style(row.item, row.index == @active)}
                >
                  <span style={label_style(row.item)}>{row.item.label}</span>
                  <span
                    :if={row.item[:hint]}
                    style={"white-space:nowrap;font-family:var(--a2ui-font-family-mono, ui-monospace, monospace);font-size:var(--a2ui-font-size-xs, 0.75rem);" <> faint(row.index == @active, "0.8")}
                  >
                    {row.item.hint}
                  </span>
                  <span
                    :if={row.item[:detail]}
                    style={"min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;" <> faint(row.index == @active, "0.75")}
                  >
                    {row.item.detail}
                  </span>
                </li>
              <% end %>
              <li :if={@rows == []} id={"#{@id}-empty"} role="presentation" style="padding:0.75rem 0.625rem;opacity:0.7;">
                {empty(@mode, @l10n)}
              </li>
            </ul>

            <div :if={@searches?} style="flex:none;">
              <p id={"#{@id}-status"} role="status" style={said_style(@lookup.status)}>
                {@lookup.status}
              </p>
              <div
                :if={@lookup.failed != ""}
                id={"#{@id}-failed"}
                role="alert"
                style={said_style(@lookup.failed) <> "display:flex;flex-wrap:wrap;align-items:center;gap:0.375rem 0.75rem;"}
              >
                <span style="flex:1 1 12rem;font-weight:700;">{@lookup.failed}</span>
                <button
                  id={"#{@id}-look-again"}
                  type="button"
                  phx-click="shell:look-again"
                  phx-target={@myself}
                  style="flex:none;padding:0.25rem 0.625rem;cursor:pointer;font:inherit;
                         background:var(--a2ui-color-surface, #fff);color:var(--a2ui-color-on-surface, #111827);
                         border:2px solid var(--a2ui-color-border, #111827);border-radius:var(--a2ui-border-radius, 5px);"
                >
                  {look_again(@l10n)}
                </button>
              </div>
            </div>

            <p style="margin:0;padding:0.5rem 0.75rem;border-top:2px solid var(--a2ui-color-border, #111827);font-size:var(--a2ui-font-size-xs, 0.75rem);opacity:0.75;">
              {keys_help(@l10n)}<span :if={@mode == :palette && @launcher_key}> · {opens_surfaces(@launcher_key, @l10n)}</span><span :if={@mode == :launcher && @palette_key}> · {opens_commands(@palette_key, @l10n)}</span>
            </p>
          </div>
        </div>
      </div>
      """
    end

    # Rows with a group header wherever the group changes.
    defp rows(items) do
      {rows, _last} =
        items
        |> Enum.with_index()
        |> Enum.map_reduce(nil, fn {item, index}, last ->
          header = if item.group != last, do: item.group
          {%{item: item, index: index, header: header}, item.group}
        end)

      rows
    end

    defp said_style(""), do: "margin:0;"

    defp said_style(_text),
      do:
        "margin:0;padding:0.5rem 0.75rem;border-top:2px solid var(--a2ui-color-border, #111827);"

    # A record is named by its own text, of any length, and what it was found by goes under it
    # where the two do not fit on a line.
    defp label_style(%{section: "records"}),
      do:
        "font-weight:700;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;"

    defp label_style(_item), do: "font-weight:700;white-space:nowrap;"

    # Faint words are not read on the colour of the highlighted row.
    defp faint(true, _opacity), do: ""
    defp faint(false, opacity), do: "opacity:#{opacity};"

    defp row_style(item, active?) do
      Enum.join([
        "display:flex;align-items:baseline;gap:0.625rem;padding:0.375rem 0.625rem;" <>
          "border:2px solid transparent;border-radius:3px;",
        if(item.action != :none, do: "cursor:pointer;", else: ""),
        if(item[:section] == "records", do: "flex-wrap:wrap;row-gap:0;", else: ""),
        if(active?,
          do:
            "border-color:var(--a2ui-color-border, #111827);" <>
              "background:var(--a2ui-color-primary, #2563eb);color:var(--a2ui-color-on-primary, #fff);",
          else: ""
        )
      ])
    end

    # `mix ash_a2ui.gettext.extract` reads no template, so no `msg/1` is in one.
    defp look_again(l10n), do: L10n.t(l10n, msg("Look again"))
    defp keys_help(l10n), do: L10n.t(l10n, msg("enter runs · ↑ ↓ move · esc closes"))
    defp opens_surfaces(key, l10n), do: L10n.t(l10n, msg("%{key} surfaces"), key: key)
    defp opens_commands(key, l10n), do: L10n.t(l10n, msg("%{key} commands"), key: key)

    defp title(:launcher, l10n), do: L10n.t(l10n, msg("Open a surface"))
    defp title(:palette, l10n), do: L10n.t(l10n, msg("Commands"))

    defp placeholder(:launcher, true, l10n),
      do: L10n.t(l10n, msg("Type to filter your surfaces, or the reference of a record"))

    defp placeholder(:launcher, false, l10n),
      do: L10n.t(l10n, msg("Type to filter your surfaces"))

    defp placeholder(:palette, _searches?, l10n),
      do: L10n.t(l10n, msg("Type a command, /open <surface>, or ask the agent"))

    defp empty(:launcher, l10n), do: L10n.t(l10n, msg("No surface matches."))
    defp empty(:palette, l10n), do: L10n.t(l10n, msg("Nothing matches."))
  end
end
