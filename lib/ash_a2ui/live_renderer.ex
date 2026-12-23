# AshA2ui.LiveRenderer is the optional LiveView transport. The whole module is
# guarded so the protocol core compiles when phoenix_live_view is absent
# (proven by the NO_PHOENIX CI job).
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRenderer do
    @moduledoc """
    Batteries-included LiveView transport for A2UI surfaces:

        defmodule MyAppWeb.PromotionsProviderA2uiLive do
          use AshA2ui.LiveRenderer,
            ui: MyApp.UI.PromotionsProviderUI,
            actor_fn: &(&1.assigns.current_admin)
        end

    - `mount/3` derives the actor/tenant (via `:actor_fn` / `:tenant_fn`) and,
      on the connected mount, starts the surface build as an async task —
      the LiveView process stays free (coordinator, not worker) and the
      container renders instantly, so the shipped JS hook's bootstrap
      skeleton (`priv/js/ash_a2ui_hook.js`) is visible from the first paint.
      When the task completes, the surface messages are pushed as the
      `"a2ui:messages"` event to the hook (`priv/js/ash_a2ui_hook.js`)
      hosting `<a2ui-surface>`, hydrating the surface over the skeleton. On
      the static (disconnected) render only the introspection assigns are
      set — the surface is built once, on the connected mount. A failed
      bootstrap crashes the LiveView, matching the synchronous behavior
      (a silent no-op would leave the skeleton up forever).
    - `render/1` renders the hook container
      (`<div id="ash-a2ui-surface" phx-hook="AshA2ui" phx-update="ignore">`).
    - `handle_event("a2ui:message", message, socket)` takes one A2UI 1.0
      renderer-to-agent message, verbatim (less any top-level key that
      starts with `_`, which is the transport's: see
      `AshA2ui.ActionHandler.drop_transport_keys/1`), routes it through
      `AshA2ui.ActionHandler.handle/3` and pushes the follow-up messages,
      for both `{:ok, messages}` and `{:error, messages}` results (an
      action's error messages carry validation feedback on the reserved
      `/errors/<field>` and `/ui/feedback` data-model paths, and a function
      call's end with its `agentFunctionResponse`). A
      `rendererFunctionResponse` is matched to the `callRendererFunction`
      this LiveView pushed (see "Renderer function calls" below).
    - With `:pubsub` configured it subscribes on the connected mount and
      pushes debounced `AshA2ui.Info.build_data_model/2` refreshes when
      broadcasts arrive (see "PubSub live refresh" below).
    - With `:surfaces` it does all of the above for more than one surface
      on the page (see "Additional surfaces" below).

    All injected callbacks (`mount/3`, `render/1`, `handle_event/3`,
    `handle_info/2`, `handle_async/3`) are `defoverridable`. If you override
    `handle_async/3`, delegate the `:ash_a2ui_surface` key (and, with
    `:surfaces`, the `{:ash_a2ui_surface, name}` keys) to
    `AshA2ui.LiveRenderer.handle_async/4` — it delivers the bootstrap
    messages; dropping it strands the client on the skeleton.

    ## Options

      * `:ui` (required unless `:surface_fn` is given) — the resource or
        standalone UI module whose `a2ui` section defines the surface. With a
        `:surface_fn` it may be omitted, or be any value that is not a Spark
        module, for a static page (see the usage rules, "A page with no
        DSL"): it has no document panes and answers no actions.
      * `:actor_fn` (optional) — a 1-arity function `socket -> actor` used to
        derive the actor on mount; the actor is passed to every surface,
        data-model and action call. Defaults to `nil` (no actor).
      * `:tenant_fn` (optional) — a 1-arity function `socket -> tenant`,
        same semantics as `:actor_fn`. Defaults to `nil` (no tenant).
      * `:deep_link` (optional, default `false`) — keep the URL in step with
        the surface's context selections (see "Deep links" below). Requires
        the LiveView to be mounted at the router (it injects
        `handle_params/3`).
      * `:time_travel` (optional, default `false`) — read the surface as of
        the URL's `?as_of=` instant (see "Time travel" below). Requires the
        LiveView to be mounted at the router (it injects `handle_params/3`).
      * `:worlds` (optional, default `false`) — show the world the URL's
        `?world=` names (see "Worlds" below). Requires the LiveView to be
        mounted at the router (it injects `handle_params/3`).
      * `:query_in_url` (optional, default `false`) — keep the URL's `q`
        params in step with the surface's `/query` state (see "Deep links"
        below), so going back to the page restores its preset, filters,
        search, sort and page. Requires the LiveView to be mounted at the
        router (it injects `handle_params/3`).
      * `:open_surface` (optional) — a 2-arity function `(args, socket) ->
        {:noreply, socket}` handling reference-link navigation (the
        `"a2ui:open_surface"` event, `args = %{"surface" => _, "recordId" =>
        _, "query" => _}`). Defaults to navigating to `:open_surface_url`.
      * `:open_surface_url` (optional) — the navigation URL template for
        reference links, with `{surface}` and `{recordId}` placeholders
        (e.g. `"/app/r/{surface}/{recordId}"`). Defaults to
        `config :ash_a2ui, :open_surface_url`; without either, link
        activations are acknowledged and ignored. With either this or
        `:open_surface`, the initial surface is built with
        `link_buttons: true`, so basic-catalog to-one links render as
        link Buttons; without both they stay plain text.
      * `:header` (optional, default `true`) — `false` when the page
        around the surface already owns its heading: the surface is built
        with `header: false` (see `AshA2ui.Info.build_surface/2`), so it
        does not render a second `<h1>`.
      * `:read_errors` (optional, default `:raise`) — `:show` makes a failed
        read of one table a state of that table: it says that it could not be
        read, and the rest of the page stays (see `AshA2ui.ReadErrors`).
      * `:page_fn` (optional) — a 1-arity function `socket -> map`: the
        host page's values (`%{back: "/orders?q=late"}`), written to the
        main surface's `/page` for its `page_header` to read (see
        `AshA2ui.Info.build_surface/2`'s `:page`). Called on mount and on
        every `handle_params/4`; a change once the surface is built is
        pushed as an `updateDataModel` of `/page`.
      * `:inputs_fn` (optional) — a 1-arity function `socket -> %{action =>
        %{input => value}}`: inputs the host supplies to a form's action (and
        a document's), which the person cannot edit, e.g. `fn socket ->
        %{attach_copy: %{user_agent: socket.assigns.user_agent}} end`. Called
        on every action call and passed as `AshA2ui.ActionHandler.handle/3`'s
        `:inputs`, which merges them on the server over the client's values.
        Never sent to the browser.
      * `:locale_fn` (optional) — a 1-arity function `socket -> locale`
        (`"fr"`), called on mount. The locale is assigned as
        `:ash_a2ui_locale` and passed to every surface, data-model and
        action call as `:locale`; ash_a2ui never reads the ambient Gettext
        locale. Defaults to `nil` (no locale).
      * `:gettext_backend` / `:gettext_fn` / `:metadata_domain` / `:errors_domain` (optional)
        — the translator for the library's own strings and the host's
        display labels, passed to every call (see
        `AshA2ui.Info.build_surface/2` and `AshA2ui.L10n`), e.g.
        `gettext_backend: {MyAppWeb.Gettext, "ash_a2ui"}`. Without either
        translator nothing is translated.
      * `:on_function_response` (optional) — a 3-arity function
        `(response, function_name, socket) -> socket` called with each
        `rendererFunctionResponse` body that answers a
        `callRendererFunction` this LiveView pushed. See "Renderer function
        calls".
      * `:on_document_submit` (optional) — a 3-arity function
        `(result, document_name, socket) -> socket` called after an
        editable document's submit succeeds, with the action's result as
        the outcome carries it. See "Editable documents".
      * `:on_form_submit` (optional) — a 3-arity function `(result, action,
        socket) -> socket` called after a form's submit succeeds, with the
        record the form's action returned (`__metadata__` included) and the
        action's name. See "Form submits".
      * `:surfaces` (optional) — more surfaces this LiveView builds, pushes,
        answers and refreshes beside the main one, as `name: [ui: module,
        context: fun]`. `:ui` is required; `:context` is an optional
        2-arity function `(params, socket) -> %{"<context>" => id} | nil`.
        See "Additional surfaces".
      * `:pubsub` (optional) — enables live refresh:
        `pubsub: [module: MyApp.PubSub, topics: ["providers:created", ...]]`.
        Topics are explicit configuration: pass the topics your resource's
        `Ash.Notifier.PubSub` notifier publishes (the extension does not try
        to introspect them). `cell_topics: [board: ["tasks", :status]]`
        subscribes to one topic per cell of a board. See "PubSub live
        refresh" and "A board's cells".

    ## PubSub live refresh

    When `:pubsub` is configured, the connected mount subscribes to every
    listed topic via `Phoenix.PubSub.subscribe/2`. Ash's PubSub notifier
    broadcasts a `%Ash.Notifier.Notification{}` by default (`broadcast_type
    :notification`), but may also send `%Phoenix.Socket.Broadcast{}` or a
    plain `%{topic: _, event: _, payload: _}` map depending on
    `broadcast_type` — so `handle_info/2` treats *any* message it receives
    (other than its internal refresh timer) as a data-change signal.
    Notifications are debounced: the first one schedules a refresh 150 ms
    out (`Process.send_after/3`) and further notifications coalesce into it. The refresh calls `AshA2ui.Info.build_data_model/2` with the
    mounted actor/tenant and pushes what the server owns of it as
    `"a2ui:messages"`, one `updateDataModel` for each path. What the person
    has open (a form, a dialog, filters they typed) is not among it, and the
    record that they have open is read again: see `AshA2ui.Refresh`.

    For surfaces with a `query`, the LiveView tracks the last `/query` state
    it pushed (from the mount payload and every action follow-up) and passes
    it to the refresh as `:query_state`, so a PubSub refresh re-runs the
    user's current search/filters/sort/page instead of resetting the surface
    to the query defaults. Surfaces with `context` entities get the same
    treatment for `/context` (passed as `:context_state`), so refreshes keep
    the user's selections, dependent option lists, details, and table
    scoping.

    Override `handle_info/2` if your LiveView receives unrelated messages.

    ### A board's cells

    A full refresh reads every cell of a board. With `:cell_topics` a change
    to one task reads only the cells it left and entered:

        pubsub: [
          module: MyApp.PubSub,
          cell_topics: [board: ["tasks", :status, :severity]]
        ]

    The key is the board's component name. The value is the topic as the
    resource's notifier writes it, an atom standing for the cell's value of
    the board's `scope_by` or `swimlanes_by` attribute, joined with `":"`:

        pub_sub do
          module MyAppWeb.Endpoint
          prefix "tasks"
          publish_all :update, [:status, :severity], previous_values?: true
        end

    `previous_values?: true` sends the old cell's topic beside the new one.
    The message must say which topic it came on, as an endpoint's broadcast
    does. A notifier that publishes through `Phoenix.PubSub` itself (with
    `name`) needs `broadcast_type :phoenix_broadcast` or `:broadcast`: the
    bare `%Ash.Notifier.Notification{}` it sends by default has no topic, and
    refreshes everything.

    A message on a cell's topic re-reads that cell's rows and the totals of
    the cells in its row and column, and the additional surfaces; nothing
    else on the main surface. Other tables that show the same records need a
    topic in `:topics`, and a message on one of those still refreshes
    everything. Messages are debounced and coalesced the same way.

    ## Additional surfaces

    A page can show more than one surface, say a small summary card above
    the main one. List the others under `:surfaces`:

        use AshA2ui.LiveRenderer,
          ui: MyApp.UI.OrderUI,
          actor_fn: & &1.assigns.current_user,
          surfaces: [
            order_summary: [
              ui: MyApp.UI.OrderSummaryUI,
              context: &MyAppWeb.OrderLive.summary_context/2
            ]
          ]

        def summary_context(params, _socket), do: %{"order" => params["id"]}

    For each one:

      * **Build.** The connected mount starts its build in its own async
        task (`{:ash_a2ui_surface, name}`), as the same actor, tenant,
        `as_of` and locale/translator as the main surface, with `header:
        false`. The result is pushed as `"a2ui:messages"`.
      * **Selection.** `:context` is called with the mount's params and the
        socket. The ids it returns are validated through
        `AshA2ui.Info.context_state_for/3` (the same authorized reads a
        deep link takes) and the surface is built with that context. With
        no `:context`, or `nil` / `%{}`, it is built with none.
        `handle_params/4` (injected by `deep_link`/`time_travel`, or called
        by a host's own) calls it again and rebuilds the surface when the
        selection changed.
      * **Calls.** `"a2ui:message"` calls are routed by their
        `surfaceId` (`callAgentFunction.surfaceId`): the surface's UI
        answers through the same handler and options, and its follow-ups
        (ending in the call's `agentFunctionResponse`) are pushed. Its query and
        context state are tracked in `:ash_a2ui_surfaces` (by name), never in
        the main surface's state or the URL. Everything else goes to the
        main UI as before.
      * **Refresh.** A PubSub refresh rebuilds every built surface's data
        model with its own tracked state, in the same push as the main
        one. The summary on a page usually shows the same records the
        topics announce changes to, so it should not go stale. A surface
        still bootstrapping is skipped.

    The surface id is the UI's `surface_id`. `render/1` still renders the
    one default container; a page with more surfaces renders its own
    layout, with a container per surface and `primary` on the main one:

        <AshA2ui.LiveRenderer.surface_container id="order-summary" surface="order_summary" />
        <AshA2ui.LiveRenderer.surface_container id="order" surface="order" primary />

    Without `:surfaces`, nothing changes.

    ## Renderer function calls

    An action can answer with a `callRendererFunction` (an export's
    `downloadFile`). The LiveView remembers the `functionCallId` of every
    call it pushes, and the renderer answers each with a
    `rendererFunctionResponse`. A response settles its call: an `error`
    response is logged at warning level, and the `:on_function_response`
    callback, when set, receives it. A response whose id matches no pending
    call (a duplicate, a late answer to a settled call, or an id this
    LiveView never sent) is logged and dropped.

    ## Deep links

    The connected mount reads the surface's initial state from the URL:

      * `?ctx[<context>]=<record id>` — context selections. Each id is
        validated through the same **authorized** read a `"context_select"`
        performs (in declaration order, dependency filters included), so a
        link can only ever select what the actor may read; unknown names
        and unreadable ids are dropped silently. Labels are derived
        server-side.
      * `?q[search]=…&q[page]=2&q[sort][field]=…&q[sort][dir]=desc&q[filters][<f>]=…`
        — the `/query` state (on multi-table surfaces keyed by table:
        `?q[<table>][page]=2`), validated against the query allowlist like
        any client input (invalid state falls back to the defaults).
      * `?report[<report>][<param>]=<value>` — a `:report` component's
        params. Once the surface is built, the named params of a report the
        surface declares are filled in and the report is run, as a Run click
        with those values would run it: the same param allowlist, the same
        cast against the action's arguments, as the actor. Unknown report
        names and params are dropped silently; a value that does not cast
        comes back as the Run click's error would.

    With `deep_link: true` the LiveView also writes context changes back:
    after an action changes `/context` (e.g. a master/detail row select),
    it `push_patch`es the current path with the new `ctx` params (other
    params kept), and browser back/forward re-applies the URL's selections —
    so a detail view is a shareable, back-button-friendly URL.

    With `query_in_url: true` the LiveView writes the `/query` state the same
    way: after an action changes a table's preset, filters, ranges, search,
    sort or page, it `push_patch`es the current path with those values as
    `q` params (other params kept; blank values left out; a multi-table
    surface's state keyed by table). It replaces the current history entry
    rather than adding one, so the browser's Back button still leaves the
    page, and going back to the page mounts it with the `q` it was left
    with. The `/query` state's derived keys (`pageSize`, `totalCount`,
    `hasMore` and the `_`-prefixed visibility keys) never go in the URL.

    ## Document panes

    A surface declaring a `document_pane` (see `AshA2ui.DocumentPane`) keeps
    the pane open in the address: the connected mount reads
    `?<url_param>=shown` and builds the surface with the pane open, and when
    a person shows or hides it (the `"document_pane"` action) the LiveView
    `push_patch`es the current path with the parameter added or removed
    (closed is the default, so it leaves no parameter; other params are
    kept). The patch needs the current URI, which `handle_params/4` records:
    a LiveView without `deep_link: true` or `time_travel: true` calls
    `AshA2ui.LiveRenderer.handle_params/4` from its own `handle_params/3`.
    Browser back/forward to a different parameter shows or hides the pane
    again. The state is assigned as `:ash_a2ui_document_state`
    (`%{"<pane>" => true}` while open), so the page around the surface can
    follow it.

    A pane with `shown_when` (catalog 3.94) opens by default on a record
    whose field is true. The address decides where it says so
    (`?<url_param>=shown` or `=hidden`, the words that pane's switch
    writes); where it says nothing, the record does, from the moment it
    arrives (the bootstrap, a refresh, a context change). Until then such a
    pane follows the address alone. `:ash_a2ui_document_state` and
    `:ash_a2ui_document_shown` report the pane as drawn, and a record that
    arrives later and changes it (a context change to a record that opens
    it) shows or hides the pane.

    The address alone can hold a pane open on a record with no document (an
    old or shared link: the switch is not drawn there, see
    `AshA2ui.DocumentPane`). `:ash_a2ui_document_shown` (same shape) holds
    only the panes open *with a document to draw*: until the surface has
    built it follows the address, so the usual case lays out once; once the
    record arrives (the bootstrap, a refresh, a context change, an action
    that re-sends it) a pane whose `_document_<name>` is `nil` drops out. A
    page whose layout follows the pane (wider while it is drawn) reads this
    one.

    ## Editable documents

    When an `editable_document`'s submit succeeds (`"document_submit"`,
    see `AshA2ui.EditableDocument`), the `:on_document_submit` callback,
    when set, is called with the action's result, the document's name and
    the socket, after the outcome is pushed. The result is the one the
    outcome's `/ui/feedback` carries: `%{"id" => id}` for the record a
    create action made, or a generic action's map result. Return the
    socket, so a create flow can open what it made:

        use AshA2ui.LiveRenderer,
          ui: MyApp.UI.AgreementDraftUI,
          on_document_submit: &__MODULE__.open_created/3

        def open_created(%{"id" => id}, "agreement", socket),
          do: Phoenix.LiveView.push_navigate(socket, to: ~p"/agreements/\#{id}")

        def open_created(_result, _document, socket), do: socket

    A refused or failed submit never calls it. The same applies to the
    documents of the `:surfaces`.

    ## Log tails

    The topics of a surface's `:log_tail` components (see
    `AshA2ui.LogTail.Source`) are subscribed to on the `pubsub:` module, and
    need no entry in `topics:`. They follow the surface's contexts: another
    selection is another topic. `AshA2ui.LogTail.broadcast/2` on one reads what
    is new in that log, as this LiveView's actor, and pushes `/log_tail/<name>`
    and nothing else. Messages within `:refresh_debounce_ms` are one read. A
    surface pinned to an instant subscribes to none.

    ## Form submits

    When a form's `"submit_form"` succeeds, the `:on_form_submit` callback,
    when set, is called with the record the form's action returned (its
    `__metadata__` included, so whatever the action decided reaches the
    host), the action's name and the socket, after the outcome is pushed.
    Return the socket: the host can show its own outcome, assign what it
    needs or navigate:

        use AshA2ui.LiveRenderer,
          ui: MyApp.UI.RegistrationUI,
          on_form_submit: &__MODULE__.submitted/3

        def submitted(record, :register, socket),
          do: Phoenix.LiveView.push_navigate(socket, to: ~p"/members/\#{record.id}")

        def submitted(_record, _action, socket), do: socket

    A refused or failed submit never calls it. The same applies to the forms
    of the `:surfaces`. The surface's own success words come from the form's
    `success_from`/`success_messages` when it declares them (see
    `AshA2ui.ActionHandler.handle/3`'s `:on_form_submit`, which this uses).

    ## File uploads

    A form field that takes files (`AshA2ui.Upload`, admin catalog 3.41)
    goes through LiveView's own uploads. For each upload field of the main
    surface's form, `mount/3` calls `Phoenix.LiveView.allow_upload/3` under
    the field's name (an atom, `:attachments`), with the field's `accept`,
    `max_file_size` and `max_files` (as `max_entries`) and `auto_upload:
    true`, and assigns the names as `:ash_a2ui_upload_names`. `render/1`
    draws a hidden form holding one `live_file_input` per field after the
    container. A page with its own `render/1` draws it too:

        <AshA2ui.LiveRenderer.upload_inputs uploads={@uploads} names={@ash_a2ui_upload_names} />

    The renderer keeps the chosen files until the form is submitted. Then
    it hands them to the hidden inputs and sends the `submit_form` with
    how many files each field sends (`_uploads`, a transport key). The
    LiveView holds the submit until every one of them has arrived, consumes
    them into `Plug.Upload` structs (copies in the LiveView's own temporary
    files, removed once the action has run) and runs the submit with them
    (`AshA2ui.ActionHandler.handle/3`'s `:uploads`). A file LiveView refused
    (its type, its size, one too many) or one that failed in transit
    refuses the submit with the field's error naming the file, and nothing
    runs. Every entry is settled with the submit: the next submit sends
    the files again.

    Only the main surface takes files; the `:surfaces` do not.

    ## Time travel

    With `time_travel: true` the surface reads as of the instant in the
    URL's `?as_of=` parameter (`AshA2ui.AsOf.parse/1`; absent or
    unparseable means now). Every read — tables, options, contexts, details
    and the PubSub refreshes — runs at that instant
    (`AshA2ui.Info.build_surface/2`'s `:as_of`), and a pinned surface is
    view-only: its row and bulk actions are stripped and
    `AshA2ui.ActionHandler` refuses writes. The instant is assigned as
    `:ash_a2ui_as_of` (`nil` for now), so the host can render
    `AshA2ui.TimeScrubber` above the surface. A surface's own `:tape`
    (`AshA2ui.Tape`) writes the same parameter. When `?as_of=` changes (a
    scrubber patch, a tape, back/forward) the LiveView navigates to the new URL,
    which rebuilds the surface: a pinned surface and a live one have
    different controls, not only different data.

    ## Worlds

    With `worlds: true` the surface shows the world the URL's `?world=`
    parameter names (`AshA2ui.World.from_params/1`): every read of the page,
    its extra surfaces and its refreshes is of that world, and every action
    carries its context. A reference no world is opened for shows no records.
    The world is assigned as `:ash_a2ui_world` (`nil` for the live one). When
    `?world=` changes (a link, the surface's own button to the live records,
    back/forward) the LiveView navigates to the new URL, which rebuilds the
    surface.

    A LiveView without `worlds: true` shows the live records only. When a
    provider is configured and the address names a world that is not the live
    one, it shows none: it says that it cannot show that world, with the button
    to the live records. Live rows under such an address would be taken for the
    world's. Give `worlds: true` to every page a world is linked to. The pages of
    the application that are no LiveRenderer have `AshA2ui.World.Plug` for it. Without a
    provider it ignores the parameter, which a page with `worlds: true` then
    refuses, as there is nothing to open it.

    A `:surface_fn`, `:data_model_fn` or `:action_fn` of your own is
    given the world as `opts[:world]` and must pass it on. A page another one
    opens (a reference link) is opened on the live records.

    What the page does itself is not the library's to narrow. `:page_fn`,
    `:inputs_fn`, `:on_form_submit`, `:on_document_submit`, `:open_surface`, the
    `:context` of an extra surface and the LiveView's own callbacks are given the
    socket: those that read, show or write records must look at
    `ash_a2ui_world`. A LiveView nested in the page has no address of its own,
    and shows the live records unless its session tells it otherwise.

    ## Reference links

    The shipped JS hook pushes `"a2ui:open_surface"` when an admin-catalog
    reference link is activated (see `AshA2ui.Links`). Basic-catalog link
    Buttons call `ashAction` with the name `"open_surface"` instead, which
    `AshA2ui.ActionHandler` validates against the surface's link fields;
    an accepted one takes the same path. Those Buttons are only rendered
    when this LiveView can navigate (an `:open_surface` callback or an
    `:open_surface_url` template, see `AshA2ui.Info.build_surface/2`'s
    `:link_buttons`). The default handling navigates
    (`push_navigate`) to the `:open_surface_url` template; pass
    `:open_surface` to do anything else.

    ## The tab's title

    `mount/3` assigns `:page_title`, which a root layout's `live_title` shows,
    to the surface's heading in the reader's language
    (`AshA2ui.Experience.surface_title/2`), so the browser's tab and its history
    name the page. A title the host assigned before calling `mount/4` is kept.

    ## Introspection assigns

    `mount/3` assigns `:ash_a2ui_ui`, `:ash_a2ui_actor`,
    `:ash_a2ui_tenant`, `:ash_a2ui_locale`, `:ash_a2ui_as_of` (always `nil` without
    `time_travel: true`) and `:ash_a2ui_world` (`nil` for the
    live one) on the socket, and `:ash_a2ui_surfaces`: each
    additional surface's `selection`, `query_state` and `context_state`, by
    name (`%{}` without `:surfaces`).

    ## Test seams (not public API)

    Internal override options used by the test suite to inject stubs while
    the encoder and action handler are built in parallel — do not rely on
    them in applications:

      * `:surface_fn` — `(ui, opts -> [message])`, defaults to
        `AshA2ui.Info.build_surface/2`. Public for a static page, which has
        no `:ui` (see `:ui`).
      * `:data_model_fn` — `(ui, opts -> message)`, defaults to
        `AshA2ui.Info.build_data_model/2`.
      * `:action_fn` — `(ui, message, opts -> {:ok, [message]} |
        {:error, [message]})`, defaults to `AshA2ui.ActionHandler.handle/3`.
      * `:refresh_debounce_ms` — PubSub refresh debounce window, defaults
        to `150`.

    FROZEN CONTRACT — the `use` options (`:ui`, `:actor_fn`) are the interface
    Track 6 codes against; do not change outside an integration commit.
    """

    use Phoenix.Component

    alias AshA2ui.LiveRenderer.Scheduler

    import Phoenix.LiveView,
      only: [
        attach_hook: 4,
        cancel_async: 2,
        connected?: 1,
        push_event: 3,
        push_navigate: 2,
        push_patch: 2,
        start_async: 3
      ]

    alias Plug.Conn.Query

    require Logger

    @messages_event "a2ui:messages"
    @refresh_message {:ash_a2ui, :refresh}

    # The query controls an address carries: what a person chose, not what
    # the query derived.
    @url_query_keys ~w(preset filters ranges search sort page)
    @log_message {:ash_a2ui, :logs}
    @form_submitted :ash_a2ui_form_submitted
    @default_debounce_ms 150

    defmacro __using__(opts) do
      quote do
        use Phoenix.LiveView

        @doc false
        def __ash_a2ui_config__ do
          AshA2ui.LiveRenderer.build_config(unquote(opts))
        end

        unquote(
          if Keyword.get(opts, :time_travel, false) != true do
            quote do
              @after_verify {AshA2ui.LiveRenderer, :verify_time_travel}

              # The options the check reads, and no others: it runs while the
              # host compiles.
              @doc false
              def __ash_a2ui_time_travel__ do
                {unquote(Keyword.get(opts, :time_travel, false)), unquote(Keyword.get(opts, :ui)),
                 unquote(Keyword.get(opts, :surfaces, []))}
              end
            end
          end
        )

        unquote(
          if is_nil(Keyword.get(opts, :pubsub)) do
            quote do
              @after_verify {AshA2ui.LiveRenderer, :verify_log_tails}

              @doc false
              def __ash_a2ui_drawn__,
                do: {unquote(Keyword.get(opts, :ui)), unquote(Keyword.get(opts, :surfaces, []))}
            end
          end
        )

        @impl true
        def mount(params, session, socket) do
          AshA2ui.LiveRenderer.mount(__ash_a2ui_config__(), params, session, socket)
        end

        @impl true
        def render(assigns) do
          # Only change tracking passes through: the LiveView's own assigns
          # (an `:id`, say) must not reach the container's attrs. A surface
          # whose form takes files draws its hidden upload inputs after it.
          AshA2ui.LiveRenderer.default_render(
            Map.take(assigns, [:__changed__, :uploads, :ash_a2ui_upload_names])
          )
        end

        @impl true
        def handle_event("a2ui:message", message, socket) do
          AshA2ui.LiveRenderer.handle_message(__ash_a2ui_config__(), message, socket)
        end

        @impl true
        def handle_event("a2ui:open_surface", args, socket) do
          AshA2ui.LiveRenderer.handle_open_surface(__ash_a2ui_config__(), args, socket)
        end

        @impl true
        def handle_event("a2ui:uploads", _params, socket) do
          AshA2ui.LiveRenderer.handle_upload_change(__ash_a2ui_config__(), socket)
        end

        unquote(
          if Keyword.get(opts, :deep_link, false) or Keyword.get(opts, :time_travel, false) or
               Keyword.get(opts, :query_in_url, false) or Keyword.get(opts, :worlds, false) do
            quote do
              @impl true
              def handle_params(params, uri, socket) do
                AshA2ui.LiveRenderer.handle_params(__ash_a2ui_config__(), params, uri, socket)
              end

              defoverridable handle_params: 3
            end
          end
        )

        @impl true
        def handle_info(message, socket) do
          AshA2ui.LiveRenderer.handle_notification(__ash_a2ui_config__(), message, socket)
        end

        @impl true
        def handle_async(:ash_a2ui_surface, result, socket) do
          AshA2ui.LiveRenderer.handle_async(
            __ash_a2ui_config__(),
            :ash_a2ui_surface,
            result,
            socket
          )
        end

        def handle_async({:ash_a2ui_surface, _name} = key, result, socket) do
          AshA2ui.LiveRenderer.handle_async(__ash_a2ui_config__(), key, result, socket)
        end

        defoverridable mount: 3, render: 1, handle_event: 3, handle_info: 2, handle_async: 3
      end
    end

    @doc """
    Whether `module` is a LiveView of this renderer with `worlds: true`: one that shows
    the world its address names. `false` for anything else, `nil` included.
    """
    @spec worlds?(module | nil) :: boolean
    def worlds?(module) do
      Code.ensure_loaded?(module) and function_exported?(module, :__ash_a2ui_config__, 0) and
        Map.get(module.__ash_a2ui_config__(), :worlds) == true
    end

    @doc false
    # A `:log_tail` that follows its log hears of new lines through PubSub:
    # without it the log would stand still.
    def verify_log_tails(module) do
      {ui, surfaces} = module.__ash_a2ui_drawn__()

      for ui <- [ui | Enum.map(normalize_surfaces(surfaces), & &1.ui)],
          %{follow: follow} = tail when follow != false <- components(ui, :log_tail) do
        IO.warn(
          "#{inspect(module)} draws #{inspect(ui)}, whose :log_tail " <>
            "#{inspect(AshA2ui.Component.key(tail))} follows its log, but has no PubSub to hear " <>
            "of new lines from. Add `pubsub: [module: MyApp.PubSub]` to " <>
            "`use AshA2ui.LiveRenderer`, or `follow false` to the log of something finished",
          warning_location(module)
        )
      end

      :ok
    end

    defp warning_location(module) do
      [{module, :__ash_a2ui_config__, 0, [file: module.__info__(:compile)[:source], line: 1]}]
    end

    @doc false
    # A `:tape` moves the page by its address, which only `time_travel: true`
    # reads: without it the tape would do nothing. A compile-time warning, as
    # the DSL's own verifiers give.
    def verify_time_travel(module) do
      {time_travel, ui, surfaces} = module.__ash_a2ui_time_travel__()

      for ui <- [ui | Enum.map(normalize_surfaces(surfaces), & &1.ui)],
          time_travel != true,
          tape <- components(ui, :tape) do
        IO.warn(
          "#{inspect(module)} draws #{inspect(ui)}, whose :tape " <>
            "#{inspect(AshA2ui.Component.key(tape))} moves the " <>
            "page through time, but does not read the moment from the address. Add " <>
            "`time_travel: true` to `use AshA2ui.LiveRenderer`",
          warning_location(module)
        )
      end

      :ok
    end

    # The components of a kind a surface declares. A `:ui` that is no module of
    # the DSL (see fetch_ui!/1) has none.
    defp components(ui, kind) do
      if is_atom(ui) and Code.ensure_loaded?(ui) and function_exported?(ui, :spark_dsl_config, 0),
        do: Enum.filter(AshA2ui.Info.components(ui), &(&1.name == kind)),
        else: []
    end

    # `:ui` is a resource or UI module of the AshA2ui DSL, or, with a
    # `:surface_fn`, anything the host's callbacks understand (a static page
    # has no DSL).
    defp fetch_ui!(opts) do
      case {Keyword.fetch(opts, :ui), Keyword.get(opts, :surface_fn)} do
        {{:ok, ui}, _surface_fn} -> ui
        {:error, surface_fn} when is_function(surface_fn) -> nil
        {:error, _none} -> raise KeyError, key: :ui, term: opts
      end
    end

    @doc false
    def build_config(opts) do
      %{
        ui: fetch_ui!(opts),
        actor_fn: Keyword.get(opts, :actor_fn) || fn _socket -> nil end,
        tenant_fn: Keyword.get(opts, :tenant_fn) || fn _socket -> nil end,
        pubsub: normalize_pubsub(Keyword.get(opts, :pubsub)),
        refresh_debounce_ms: Keyword.get(opts, :refresh_debounce_ms, @default_debounce_ms),
        deep_link: Keyword.get(opts, :deep_link, false),
        time_travel: Keyword.get(opts, :time_travel, false),
        worlds: Keyword.get(opts, :worlds, false),
        query_in_url: Keyword.get(opts, :query_in_url, false),
        open_surface: Keyword.get(opts, :open_surface),
        open_surface_url: Keyword.get(opts, :open_surface_url),
        on_function_response: Keyword.get(opts, :on_function_response),
        on_document_submit: Keyword.get(opts, :on_document_submit),
        on_form_submit: Keyword.get(opts, :on_form_submit),
        on_settled: Keyword.get(opts, :on_settled),
        defer_surface: Keyword.get(opts, :defer_surface, false),
        header: Keyword.get(opts, :header, true),
        page_fn: Keyword.get(opts, :page_fn),
        inputs_fn: Keyword.get(opts, :inputs_fn),
        surfaces: normalize_surfaces(Keyword.get(opts, :surfaces, [])),
        locale_fn: Keyword.get(opts, :locale_fn) || fn _socket -> nil end,
        read_errors: AshA2ui.ReadErrors.of(opts),
        l10n:
          Keyword.take(opts, [:gettext_backend, :gettext_fn, :metadata_domain, :errors_domain]),
        surface_fn: Keyword.get(opts, :surface_fn, &AshA2ui.Info.build_surface/2),
        data_model_fn: Keyword.get(opts, :data_model_fn, &AshA2ui.Info.build_data_model/2),
        action_fn: Keyword.get(opts, :action_fn, &AshA2ui.ActionHandler.handle/3)
      }
    end

    @doc false
    def mount(config, params, _session, socket) do
      actor = config.actor_fn.(socket)
      tenant = config.tenant_fn.(socket)
      locale = config.locale_fn.(socket)
      url_state = config.ui |> url_state(params)
      as_of = url_as_of(config, params)
      world_ref = url_world(config, params)
      world = open_world(config, world_ref)
      logs = logs(config, as_of)
      log_opts = logs_opts(logs)

      socket =
        assign(socket,
          ash_a2ui_ui: config.ui,
          ash_a2ui_actor: actor,
          ash_a2ui_tenant: tenant,
          ash_a2ui_as_of: as_of,
          ash_a2ui_world: world,
          ash_a2ui_world_ref: world_ref,
          ash_a2ui_locale: locale,
          ash_a2ui_l10n: l10n_opts(config, locale),
          ash_a2ui_read_errors: config.read_errors,
          ash_a2ui_refresh_scheduled?: false,
          ash_a2ui_refresh_cells: [],
          ash_a2ui_cell_topics: %{},
          ash_a2ui_logs: logs,
          ash_a2ui_query_state: nil,
          ash_a2ui_context_state: nil,
          ash_a2ui_tree_state: %{},
          ash_a2ui_diff_state: %{},
          ash_a2ui_uri: nil,
          ash_a2ui_url_ctx: url_state.ctx,
          ash_a2ui_document_address: url_state.documents,
          ash_a2ui_document_default: %{},
          ash_a2ui_url_reports: url_state.reports,
          ash_a2ui_document_present: %{},
          ash_a2ui_pending_calls: %{},
          ash_a2ui_surfaces: %{},
          ash_a2ui_held: AshA2ui.Refresh.new(),
          ash_a2ui_preview: nil,
          ash_a2ui_page: nil,
          ash_a2ui_page_sent: nil,
          ash_a2ui_scheduler: Scheduler.new(),
          ash_a2ui_job: 0,
          ash_a2ui_form_submitted: []
        )
        |> sync_document_state()
        |> put_page_title(config)
        |> allow_uploads(config)
        |> follow_world_uri(config)
        |> attach_hook(:ash_a2ui_preview, :handle_async, &preview_read/3)
        |> attach_hook(:ash_a2ui_scheduler, :handle_async, fn key, result, socket ->
          deliver_job(config, key, result, socket)
        end)

      # Once the world is on the socket, for the values to be of it.
      page = page_values(config, socket)
      socket = assign(socket, :ash_a2ui_page, page)

      socket =
        if connected?(socket) and not config.defer_surface do
          # Zero jank: the surface build is a DB read (records + options +
          # contexts) and must not block the mount — the container renders
          # now, the JS hook shows its skeleton, and the bootstrap messages
          # hydrate the surface when the task lands. URL-carried state is
          # validated inside the task (authorized context reads).
          socket
          |> subscribe(config)
          |> async_task(:ash_a2ui_surface, fn ->
            opts =
              [actor: actor, tenant: tenant] ++
                AshA2ui.AsOf.read_opt(as_of) ++
                AshA2ui.World.read_opt(world: world) ++
                l10n_opts(config, locale) ++ log_opts ++ read_errors_opt(config.read_errors)

            config.surface_fn.(
              config.ui,
              opts ++
                initial_state_opts(config.ui, url_state, opts) ++
                link_button_opts(config) ++ header_opts(config) ++ page_opts(page)
            )
          end)
          |> start_surfaces(config, params)
        else
          socket
        end

      {:ok, socket}
    end

    # The additional surfaces (`:surfaces`): each built in its own async
    # task, as the same actor/tenant/as_of/l10n as the main surface, with its
    # context selection from the host's `context` function.
    defp start_surfaces(socket, config, params) do
      Enum.reduce(config.surfaces, socket, fn surface, socket ->
        start_surface(socket, config, surface, surface_selection(surface, params, socket))
      end)
    end

    defp start_surface(socket, config, surface, selection) do
      opts = call_opts(socket)

      socket
      |> put_surface_state(surface.name, %{
        selection: selection,
        built?: false,
        query_state: nil,
        context_state: nil,
        tree_state: %{},
        diff_state: %{},
        held: AshA2ui.Refresh.new()
      })
      |> async_task({:ash_a2ui_surface, surface.name}, fn ->
        context =
          if selection == %{},
            do: [],
            else: [context_state: AshA2ui.Info.context_state_for(surface.ui, selection, opts)]

        config.surface_fn.(
          surface.ui,
          opts ++ context ++ link_button_opts(config) ++ [header: false]
        )
      end)
    end

    defp surface_selection(%{context: nil}, _params, _socket), do: %{}

    defp surface_selection(%{context: context}, params, socket) do
      case context.(params, socket) do
        selection when is_map(selection) ->
          for {key, id} <- selection, is_binary(id) and id != "", into: %{} do
            {to_string(key), id}
          end

        _none ->
          %{}
      end
    end

    # A params change (live navigation, back/forward) that changes an extra
    # surface's selection rebuilds that surface.
    defp restart_changed_surfaces(socket, config, params) do
      Enum.reduce(config.surfaces, socket, fn surface, socket ->
        name = surface.name
        selection = surface_selection(surface, params, socket)

        case socket.assigns.ash_a2ui_surfaces do
          %{^name => %{selection: ^selection}} ->
            socket

          %{^name => %{built?: true} = state} ->
            reread_built_surface(socket, config, surface, state, selection)

          _changed ->
            start_surface(socket, config, surface, selection)
        end
      end)
    end

    # A surface that is built keeps its element: its selection is re-read in
    # a task and pushed as one root write, so the browser never remounts it
    # (no createSurface).
    defp reread_built_surface(socket, config, surface, state, selection) do
      name = surface.name
      n = socket.assigns.ash_a2ui_job + 1
      key = {:ash_a2ui, :model, {:surface, name}, n}
      opts = state_opts(call_opts(socket), state) ++ [scope: :full]
      fun = retained_surface_fun(name, surface.ui, config.data_model_fn, opts)

      {scheduler, starts} =
        Scheduler.push(socket.assigns.ash_a2ui_scheduler, :model, key, name, bind_task(fun))

      socket
      |> assign(ash_a2ui_scheduler: scheduler, ash_a2ui_job: n)
      |> update_surface_state(name, &%{&1 | selection: selection})
      |> start_model_jobs(starts)
    end

    defp retained_surface_fun(name, surface_ui, data_model_fn, opts) do
      fn -> {nil, {:retained_surface, name, data_model_fn.(surface_ui, opts)}} end
    end

    defp put_surface_state(socket, name, state) do
      assign(socket, :ash_a2ui_surfaces, Map.put(socket.assigns.ash_a2ui_surfaces, name, state))
    end

    # Every task the renderer starts goes through here, so a host can carry what the process
    # holds into it: `config :ash_a2ui, :task_wrapper, {Module, :function}` (or a 1-arity
    # function) is called with the task's function, in the process that starts the task, and
    # returns the function to run. Without it the task runs as it is — and an OpenTelemetry
    # context, a correlation id or a logger's metadata does not cross into it.
    #
    # A job the scheduler holds may start long after the event that asked for it: from the
    # message that frees its lane. So a job is a function of no arguments, built when it is
    # pushed, in the event's own process: bound there, and carrying its own inputs, never those
    # of the job whose delivery frees its lane. It returns `{inputs, payload}`: its inputs, for
    # a read that has to run again, and what it found.
    defp async_task(socket, key, fun) do
      start_async(socket, key, bind_task(fun))
    end

    defp bind_task(fun) do
      case ScopedEnv.get_env(:ash_a2ui, :task_wrapper) do
        nil -> fun
        {module, function} -> apply(module, function, [fun])
        wrapper when is_function(wrapper, 1) -> wrapper.(fun)
      end
    end

    defp update_surface_state(socket, name, fun) do
      case socket.assigns.ash_a2ui_surfaces do
        %{^name => state} -> put_surface_state(socket, name, fun.(state))
        _unknown -> socket
      end
    end

    # The URL's ctx/q params and the document panes it holds open (anything
    # else — including a LiveView not mounted at the router — carries no
    # state).
    defp url_state(ui, params) when is_map(params) do
      %{
        ctx: string_map(Map.get(params, "ctx")),
        query: params |> Map.get("q") |> unwrap_named_table(ui) |> query_params(),
        documents: AshA2ui.DocumentPane.url_state(ui, params),
        reports: params |> Map.get("report") |> report_params()
      }
    end

    defp url_state(_ui, _not_mounted_at_router),
      do: %{ctx: %{}, query: nil, documents: %{}, reports: %{}}

    # time_travel: the URL's ?as_of= instant, nil (now) otherwise.
    defp url_as_of(%{time_travel: true}, params), do: AshA2ui.AsOf.from_params(params)
    defp url_as_of(_config, _params), do: nil

    # What the URL's ?world= holds, whatever it is, for a provider to say what it
    # names; `nil` for none. Without a provider it is only read by a page that
    # says it shows worlds: to any other it may mean something else.
    defp url_world(%{worlds: worlds?}, %{"world" => ref}),
      do: if(worlds? or AshA2ui.World.provider(), do: ref)

    defp url_world(_config, _params), do: nil

    defp open_world(%{worlds: true}, ref), do: AshA2ui.World.open(ref)
    defp open_world(_config, ref), do: AshA2ui.World.open_unread(ref)

    # The button to the live records needs the address. A LiveView that follows
    # its own has it from handle_params/4; any other is told here, and only
    # when there is such a button, for a nested one cannot be told at all.
    defp follow_world_uri(%{assigns: %{ash_a2ui_world: world}} = socket, %{worlds: false})
         when world != nil do
      Phoenix.LiveView.attach_hook(socket, :ash_a2ui_world, :handle_params, fn _params,
                                                                               uri,
                                                                               socket ->
        {:cont, assign(socket, :ash_a2ui_world_uri, uri)}
      end)
    end

    defp follow_world_uri(socket, _config), do: socket

    defp string_map(map) when is_map(map) do
      for {key, value} <- map, is_binary(key) and is_binary(value) and value != "", into: %{} do
        {key, value}
      end
    end

    defp string_map(_other), do: %{}

    # `?report[<report>][<param>]=<value>`: string values only, blanks dropped,
    # and a report with no value left out.
    defp report_params(map) when is_map(map) do
      for {name, params} <- map,
          is_binary(name),
          values = string_map(params),
          values != %{},
          into: %{} do
        {name, values}
      end
    end

    defp report_params(_other), do: %{}

    # URL values are strings; the /query state's page/pageSize are integers.
    defp query_params(map) when is_map(map) and map_size(map) > 0 do
      Map.new(map, fn
        {key, value} when key in ["page", "pageSize"] and is_binary(value) ->
          case Integer.parse(value) do
            {int, ""} -> {key, int}
            _not_an_integer -> {key, value}
          end

        {key, value} when is_map(value) and key not in ["sort", "filters", "ranges"] ->
          {key, query_params(value)}

        pair ->
          pair
      end)
    end

    defp query_params(_none), do: nil

    # Named-table address alias: on a single-table surface an address that
    # wraps the whole query under the table's own name
    # (`?q[table][preset]=archived`) names the same state the flat form
    # (`?q[preset]=archived`) does — hosts that render several surfaces
    # write the named shape everywhere, and a single table has no other
    # table to be ambiguous with. Only an unambiguous alias unwraps: one
    # key, equal to the surface's single table's name, holding a map, and
    # not itself one of the reserved query keys. Anything else — flat `q`,
    # a key that is not the table's name, extra keys — reads as before,
    # and multi-table surfaces keep `q[<table>]` per table (the flat form
    # stays dropped there).
    @reserved_query_keys ~w(preset filters ranges search sort page pageSize)

    defp unwrap_named_table(q, ui) when is_map(q) and map_size(q) == 1 do
      [{key, value}] = Enum.to_list(q)

      if is_map(value) and key not in @reserved_query_keys and key in named_table_keys(ui) do
        value
      else
        q
      end
    end

    defp unwrap_named_table(q, _ui), do: q

    # The single table's name, as the address writes it. Empty on any
    # surface the alias must not apply to (multi-table, or no tables at
    # all); the view is only resolved when an address has the alias's
    # shape.
    defp named_table_keys(ui) do
      view = AshA2ui.ResolvedView.resolve(ui)

      if AshA2ui.ResolvedView.multi_table?(view) do
        []
      else
        Enum.map(view.tables, fn table ->
          if is_atom(table.name), do: Atom.to_string(table.name), else: table.name
        end)
      end
    end

    # Basic-catalog link Buttons only when an accepted "open_surface" can
    # navigate somewhere (a callback or a URL template); otherwise link
    # values stay plain Text rather than controls that do nothing.
    defp link_button_opts(config) do
      if navigates?(config), do: [link_buttons: true], else: []
    end

    # The host page's values (`:page_fn`), `nil` without one.
    # The tab's title, which a host's root layout shows through `page_title`:
    # the surface's heading, in the reader's language, unless the host has
    # given the page a title of its own. A `:ui` that is no module of the DSL
    # has no heading to give.
    defp put_page_title(%{assigns: %{page_title: _}} = socket, _config), do: socket

    defp put_page_title(socket, %{ui: ui}) do
      if is_atom(ui) and Code.ensure_loaded?(ui) and function_exported?(ui, :spark_dsl_config, 0),
        do:
          assign(
            socket,
            :page_title,
            AshA2ui.Experience.surface_title(ui, socket.assigns.ash_a2ui_l10n)
          ),
        else: socket
    end

    defp page_values(%{page_fn: nil}, _socket), do: nil

    defp page_values(%{page_fn: page_fn}, socket),
      do: AshA2ui.Encoder.page_values(page_fn.(socket))

    defp page_opts(nil), do: []
    defp page_opts(page), do: [page: page]

    # The host page's values a build carried (`nil` for a surface with none).
    # Deep links: each report the URL names, among the reports the built
    # surface declares, gets the URL's values for its declared params and is
    # run once, through the action handler, exactly as a Run click with those
    # values. The call is the server's own, so its closing
    # agentFunctionResponse is not pushed (no renderer is waiting on it).
    defp run_url_reports(socket, config, messages) do
      declared = built_reports(messages)

      socket.assigns.ash_a2ui_url_reports
      |> Enum.sort()
      |> Enum.reduce(socket, fn {name, values}, socket ->
        params = Map.take(values, Map.get(declared, name, []))

        if params == %{},
          do: socket,
          else: run_url_report(socket, config, name, params)
      end)
    end

    defp run_url_report(socket, config, name, params) do
      surface_id = AshA2ui.ResolvedView.surface_id(config.ui)

      filled =
        for {param, value} <- Enum.sort(params) do
          AshA2ui.Encoder.update_data_model(surface_id, "/report/#{name}/params/#{param}", value)
        end

      call =
        AshA2ui.ActionHandler.ash_action_call(config.ui, "report", %{
          "component" => name,
          "params" => params
        })

      {_outcome, follow_ups} = config.action_fn.(config.ui, call, call_opts(socket))

      push_messages(
        socket,
        filled ++ Enum.reject(follow_ups, &AshA2ui.ActionHandler.agent_function_response?/1)
      )
    end

    # The reports a built surface declares, with their params: the keys of
    # its `/report` state.
    defp built_reports(messages) do
      Enum.find_value(messages, %{}, fn
        %{"createSurface" => %{"dataModel" => %{"report" => reports}}} when is_map(reports) ->
          Map.new(reports, fn {name, state} ->
            {name, state |> Map.get("params", %{}) |> Map.keys()}
          end)

        _other ->
          nil
      end)
    end

    defp built_page(messages) do
      Enum.find_value(messages, fn
        %{"createSurface" => %{"dataModel" => %{"page" => page}}} -> page
        _other -> nil
      end)
    end

    # A change of the host page's values: kept, and pushed once the main
    # surface is built (a build still running carries the values it started
    # with; its landing pushes the change, see handle_async/4).
    defp update_page(socket, %{page_fn: nil}), do: socket

    defp update_page(socket, config) do
      page = page_values(config, socket)
      socket = assign(socket, :ash_a2ui_page, page)
      push_page(socket, config)
    end

    defp push_page(socket, config) do
      sent = socket.assigns[:ash_a2ui_page_sent]
      page = socket.assigns[:ash_a2ui_page]

      if sent != nil and page != nil and sent != page do
        surface_id = AshA2ui.ResolvedView.surface_id(config.ui)
        message = AshA2ui.Encoder.update_data_model(surface_id, "/page", page)

        socket
        |> assign(:ash_a2ui_page_sent, page)
        |> push_messages([message | flow_messages(socket, config, surface_id, page)])
      else
        socket
      end
    end

    # A flow step's `skip_when_page` reads the page values: /flow follows them.
    defp flow_messages(socket, config, surface_id, page) do
      case AshA2ui.Info.flow_progress(config.ui) do
        nil ->
          []

        flow ->
          l10n = AshA2ui.L10n.new(socket.assigns[:ash_a2ui_l10n] || [])
          value = AshA2ui.FlowProgress.value(flow, page, l10n)
          [AshA2ui.Encoder.update_data_model(surface_id, "/flow", value)]
      end
    end

    # `header: false` only when configured, so the default build is unchanged.
    defp header_opts(%{header: false}), do: [header: false]
    defp header_opts(_config), do: []

    defp navigates?(config) do
      is_function(config.open_surface, 2) or
        is_binary(config.open_surface_url || ScopedEnv.get_env(:ash_a2ui, :open_surface_url))
    end

    defp initial_state_opts(ui, url_state, opts) do
      context =
        if url_state.ctx == %{},
          do: [],
          else: [context_state: AshA2ui.Info.context_state_for(ui, url_state.ctx, opts)]

      query = if url_state.query, do: [query_state: url_state.query], else: []

      documents =
        if url_state.documents == %{}, do: [], else: [document_state: url_state.documents]

      context ++ query ++ documents
    end

    @doc """
    Default `handle_params/3` injected by `deep_link: true`: records the
    current URI (the base for context `push_patch`es) and — on browser
    back/forward to different `ctx` params — re-applies the URL's context
    selections (validated like the mount's) and pushes the refreshed data
    model. An additional surface (`:surfaces`) whose `:context` selection
    changed with the params is rebuilt.
    """
    def handle_params(config, params, uri, socket) do
      first? = is_nil(socket.assigns[:ash_a2ui_uri])
      socket = socket |> assign(:ash_a2ui_uri, uri) |> update_page(config)
      %{ctx: ctx, documents: documents} = url_state(config.ui, params)

      cond do
        first? or not connected?(socket) ->
          {:noreply,
           socket
           |> assign(ash_a2ui_url_ctx: ctx, ash_a2ui_document_address: documents)
           |> sync_document_state()}

        # A new instant or world rebuilds the surface: pinned and live surfaces
        # carry different controls, so a data-model refresh is not enough.
        url_as_of(config, params) != socket.assigns[:ash_a2ui_as_of] or
            url_world(config, params) != socket.assigns[:ash_a2ui_world_ref] ->
          # In place of the entry the patch to this address made, so that Back
          # leaves it.
          {:noreply, push_navigate(socket, to: request_path(uri), replace: true)}

        true ->
          {:noreply, socket} =
            socket
            |> restart_changed_surfaces(config, params)
            |> apply_url_documents(config, documents)
            |> apply_url_context(config, ctx)

          apply_url_query(config, params, socket)
      end
    end

    # --- query_in_url: the address and the surface agree ----------------------

    # Back/forward (or a link) to an address whose `q` names a different
    # table state: the surface runs that state, the same way a search the
    # person typed would. One `query` call per table that differs.
    defp apply_url_query(config, params, socket) do
      cond do
        not config.query_in_url ->
          {:noreply, socket}

        # The bootstrap is still reading: it was built with the mount-time
        # params, and this patch is re-applied when it lands.
        not is_map(socket.assigns[:ash_a2ui_query_state]) ->
          {:noreply, assign(socket, :ash_a2ui_url_query_pending, params)}

        true ->
          run_url_queries(socket, config, params)
      end
    end

    @doc """
    The `query` calls that bring a surface with `query_in_url: true` to the
    state its address names: one per table whose address state differs from
    what the surface tracks, each a `callAgentFunction` message that
    `handle_event("a2ui:message", ...)` accepts. `[]` when the address
    already agrees with the tracked state. `tracked_state` is the renderer's
    `/query` state — one table's state directly when the surface has a
    single table; `params` are the decoded address params.
    """
    def url_query_calls(ui, tracked_state, params)
        when is_map(tracked_state) and is_map(params) do
      if Map.has_key?(tracked_state, "page") do
        # A single-table surface: the address's `q` is the query's state, or
        # that state wrapped in the table's own name (ADR 0060).
        url_q = params["q"] |> unwrap_named_table(ui) |> query_params() || %{}

        if url_table_diff?(tracked_state, url_q),
          do: [
            AshA2ui.ActionHandler.ash_action_call(ui, "query", %{
              "query" => url_table_state(url_q)
            })
          ],
          else: []
      else
        # A multi-table surface: `q[<table>]` per table.
        url_q = query_params(params["q"]) || %{}

        for {table, url_table} <- url_q,
            is_map(url_table),
            table_state = tracked_state[table],
            is_map(table_state),
            url_table_diff?(table_state, url_table),
            do:
              AshA2ui.ActionHandler.ash_action_call(ui, "query", %{
                "component" => table,
                "query" => url_table_state(url_table)
              })
      end
    end

    def url_query_calls(_ui, _tracked_state, _params), do: []

    # The page and page size are strings in the address and integers in the
    # tracked state: the same coercion the mount's URL loader applies.
    defp url_table_state(url_table), do: url_table

    # The address constrains only what it names: a key absent from it means
    # "as the surface has it now" (including a query's declared defaults,
    # which the tracked state echoes). So the two agree when every key the
    # address names agrees — a bare address always does.
    defp url_table_diff?(state, url_table) do
      Enum.any?(url_table, fn {key, value} -> state[key] != value end)
    end

    defp run_url_queries(socket, config, params) do
      calls = url_query_calls(config.ui, socket.assigns.ash_a2ui_query_state, params)

      Enum.reduce(calls, {:noreply, socket}, fn call, {:noreply, socket} ->
        handle_message(config, call, socket)
      end)
    end

    # Back/forward to an address that holds a document pane open or closed
    # differently: the pane follows it (where the address says nothing, its
    # record's default). A patch this LiveView made itself (the switch)
    # already matches.
    defp apply_url_documents(socket, config, documents) do
      if documents == (socket.assigns[:ash_a2ui_document_address] || %{}) do
        socket
      else
        follow_documents(socket, config, &assign(&1, :ash_a2ui_document_address, documents))
      end
    end

    # Changes what decides the panes (`change`), then shows or hides each
    # pane whose drawn state that changed.
    defp follow_documents(socket, config, change) do
      before = socket.assigns[:ash_a2ui_document_state] || %{}
      socket = socket |> change.() |> sync_document_state()
      now = socket.assigns.ash_a2ui_document_state

      # A `:ui` that is not a Spark module (a host's own surface id) has no
      # panes, and no surface id to resolve: asking for one would crash.
      messages =
        case AshA2ui.DocumentPane.panes(config.ui) do
          [] ->
            []

          panes ->
            surface_id = AshA2ui.ResolvedView.surface_id(config.ui)

            for pane <- panes,
                name = Atom.to_string(pane.name),
                Map.get(now, name, false) != Map.get(before, name, false) do
              AshA2ui.Encoder.update_data_model(
                surface_id,
                AshA2ui.DocumentPane.ui_path(pane) <> "/shown",
                Map.get(now, name, false)
              )
            end
        end

      push_messages(socket, messages)
    end

    defp apply_url_context(socket, config, ctx) do
      cond do
        not config.deep_link ->
          {:noreply, socket}

        ctx == socket.assigns[:ash_a2ui_url_ctx] ->
          {:noreply, socket}

        true ->
          # Off this process: the read runs in a task on the serial lane,
          # tagged with the ctx it was asked for; its result is dropped when
          # a newer navigation has won by the time it lands.
          n = socket.assigns.ash_a2ui_job + 1
          key = {:ash_a2ui, :model, {:url_ctx, ctx}, n}
          context_state = AshA2ui.Info.context_state_for(config.ui, ctx, call_opts(socket))
          opts = socket |> assign(:ash_a2ui_context_state, context_state) |> refresh_opts()
          data_model_fn = config.data_model_fn
          ui = config.ui

          fun = fn -> {nil, {:url_ctx, data_model_fn.(ui, opts)}} end

          {scheduler, starts} =
            Scheduler.push(
              socket.assigns.ash_a2ui_scheduler,
              :model,
              key,
              ctx,
              bind_task(fun)
            )

          socket =
            socket
            |> assign(ash_a2ui_scheduler: scheduler, ash_a2ui_job: n, ash_a2ui_url_ctx: ctx)
            |> start_model_jobs(starts)

          {:noreply, socket}
      end
    end

    defp start_model_jobs(socket, starts) do
      Enum.reduce(starts, socket, fn {:start, key, _kind, fun}, socket ->
        start_async(socket, key, fn ->
          {inputs, payload} = fun.()
          {0, 0, 0, inputs, payload}
        end)
      end)
    end

    @doc """
    Starts the surfaces: the bootstrap read of the main surface (and of every
    extra one) in tasks, and the PubSub subscriptions. For hosts that must
    read before the surface can start (`defer_surface: true`); `mount/4` runs
    it itself when the surface is not deferred.
    """
    def start_surface(config, params, socket) do
      actor = socket.assigns.ash_a2ui_actor
      tenant = socket.assigns.ash_a2ui_tenant
      locale = socket.assigns.ash_a2ui_locale
      as_of = socket.assigns.ash_a2ui_as_of
      world = socket.assigns.ash_a2ui_world
      log_opts = logs_opts(socket.assigns.ash_a2ui_logs)
      page = socket.assigns.ash_a2ui_page
      url_state = url_state(config.ui, params)

      socket
      |> subscribe(config)
      |> async_task(:ash_a2ui_surface, fn ->
        opts =
          [actor: actor, tenant: tenant] ++
            AshA2ui.AsOf.read_opt(as_of) ++
            AshA2ui.World.read_opt(world: world) ++
            l10n_opts(config, locale) ++ log_opts ++ read_errors_opt(config.read_errors)

        config.surface_fn.(
          config.ui,
          opts ++
            initial_state_opts(config.ui, url_state, opts) ++
            link_button_opts(config) ++ header_opts(config) ++ page_opts(page)
        )
      end)
      |> start_surfaces(config, params)
    end

    @doc """
    Default handler for the `"a2ui:open_surface"` event (reference links):
    the `:open_surface` callback when configured, else `push_navigate` to
    the `:open_surface_url` template (or `config :ash_a2ui,
    :open_surface_url`) — the target is always built server-side. Without
    either, the request is ignored.
    """
    def handle_open_surface(config, args, socket) do
      surface = Map.get(args, "surface")

      cond do
        not is_binary(surface) or surface == "" ->
          {:noreply, socket}

        is_function(config.open_surface, 2) ->
          config.open_surface.(args, socket)

        template = config.open_surface_url || ScopedEnv.get_env(:ash_a2ui, :open_surface_url) ->
          record_id = Map.get(args, "recordId")
          record_id = if is_binary(record_id) or is_integer(record_id), do: to_string(record_id)
          path = AshA2ui.Links.href(template, surface, record_id)

          {:noreply, push_navigate(socket, to: with_query(path, args))}

        true ->
          {:noreply, socket}
      end
    end

    defp with_query(path, %{"query" => query}) when is_map(query) and map_size(query) > 0 do
      separator = if String.contains?(path, "?"), do: "&", else: "?"
      path <> separator <> Query.encode(query)
    end

    defp with_query(path, _args), do: path

    defp request_path(uri) do
      case URI.parse(uri) do
        %URI{path: path, query: nil} -> path || "/"
        %URI{path: path, query: query} -> (path || "/") <> "?" <> query
      end
    end

    @doc """
    The hook container: `<div id="ash-a2ui-surface" phx-hook="AshA2ui"
    phx-update="ignore">`. `render/1` of a LiveRenderer LiveView renders it
    with the defaults.

    A page that shows a second surface renders a second container with its
    own `id` and `surface`; the JS hook then takes only that surface's
    messages (see the LiveView topic of the usage rules).

        <AshA2ui.LiveRenderer.surface_container id="summary" surface="order_summary" />
    """
    attr(:id, :string, default: "ash-a2ui-surface", doc: "The container's DOM id.")

    attr(:surface, :string,
      default: nil,
      doc: "The surface id this container renders (`data-a2ui-surface`). Unset renders any."
    )

    attr(:primary, :boolean,
      default: false,
      doc: "Takes the messages that name no surface (`data-a2ui-primary`)."
    )

    def surface_container(assigns) do
      # A host that passes its own assigns through (`surface_container(assigns)`)
      # may hold an unrelated `@surface`, `@id` or `@primary` (a struct, a map):
      # only a string id or surface and a literal `true` count, anything else
      # renders as the default rather than crashing the render.
      attrs = [
        id: if(is_binary(assigns[:id]), do: assigns.id, else: "ash-a2ui-surface"),
        surface: if(is_binary(assigns[:surface]), do: assigns.surface),
        primary: assigns[:primary] == true
      ]

      # assign/2 keeps change tracking in a template; a hand call has none to keep.
      assigns =
        if Map.has_key?(assigns, :__changed__),
          do: assign(assigns, attrs),
          else: Map.merge(assigns, Map.new(attrs))

      ~H"""
      <div
        id={@id}
        phx-hook="AshA2ui"
        phx-update="ignore"
        data-a2ui-surface={@surface}
        data-a2ui-primary={@primary}
      ></div>
      """
    end

    # Top-level `_` keys are the transport's (a browser telemetry client
    # adds `_traceparent` to every event's params), never A2UI's: they are
    # dropped here so routing, a custom `:action_fn` and the
    # rendererFunctionResponse match all see the message alone.
    @doc false
    def handle_message(config, message, socket) do
      sends = upload_counts(message)
      message = AshA2ui.ActionHandler.drop_transport_keys(message)

      case {preview_call(message, socket), message_surface(config, message)} do
        {nil, nil} -> handle_main_message(config, message, socket, sends)
        {nil, surface} -> handle_surface_message(config, surface, message, socket)
        {call, surface} -> {:noreply, read_preview(config, call, surface, message, socket)}
      end
    end

    # What an act will do (`AshA2ui.Effects`) is read beside this process. A preview that
    # takes long would hold up the act itself otherwise, which can be confirmed without
    # it, and everything else on the page.
    defp preview_call(%{"callAgentFunction" => %{"functionCallId" => call}} = message, socket)
         when is_binary(call) and is_map_key(socket.assigns, :ash_a2ui_preview) do
      case action_name(message) do
        {"act_effects", _context} -> call
        _other -> nil
      end
    end

    defp preview_call(_message, _socket), do: nil

    # One at a time: there is one dialog, and what an earlier one asked is of no use to it.
    defp read_preview(%{action_fn: action_fn} = config, call, surface, message, socket) do
      ui = if surface, do: surface.ui, else: config.ui
      opts = call_opts(socket) ++ inputs_opts(config, socket)

      socket
      |> cancel_async({:ash_a2ui_preview, socket.assigns.ash_a2ui_preview})
      |> assign(:ash_a2ui_preview, call)
      |> async_task({:ash_a2ui_preview, call}, fn -> action_fn.(ui, message, opts) end)
    end

    # The delivery hook (not a handle_async clause: a host that overrides
    # handle_async/3 without a catch-all hands only the surfaces on).
    defp deliver_job(
           config,
           {:ash_a2ui, lane, surface_name, _n} = key,
           {:ok, {_price, queue_ns, run_ns, inputs, {ui, message, action_result}}},
           socket
         )
         when lane in [:read, :write] do
      scheduler = socket.assigns.ash_a2ui_scheduler
      read? = lane == :read

      cond do
        read? and Scheduler.stale?(scheduler, key) ->
          # The write landed first: read again, with the same inputs.
          {scheduler, starts} =
            Scheduler.push(
              Scheduler.done(scheduler, :read, key) |> elem(0),
              :read,
              rekey(key, socket),
              surface_name,
              bind_task(fn -> {inputs, {ui, message, config.action_fn.(ui, message, inputs)}} end)
            )

          {:halt,
           socket
           |> assign(ash_a2ui_scheduler: scheduler)
           |> start_jobs(starts)}

        read? and Scheduler.superseded?(scheduler, key) ->
          # A newer search of this picker answered: keep this call's answer
          # (it settles), drop its writes.
          {_outcome, messages} = action_result
          {scheduler, _} = Scheduler.done(scheduler, :read, key)
          responses = Enum.filter(messages, &is_map_key(&1, "agentFunctionResponse"))

          {:halt,
           socket
           |> assign(ash_a2ui_scheduler: scheduler)
           |> push_messages(responses)
           |> emit_call_telemetry(message, lane, surface_name, queue_ns, run_ns, responses)}

        true ->
          {scheduler, starts, _write?} =
            if read? do
              {t, starts} = Scheduler.done(scheduler, :read, key)
              {t, starts, false}
            else
              Scheduler.done(scheduler, :serial, key)
            end

          socket =
            socket
            |> assign(ash_a2ui_scheduler: scheduler)
            |> start_jobs(starts)
            |> apply_delivered(config, lane, surface_name, message, action_result)

          {:halt,
           emit_call_telemetry(
             socket,
             message,
             lane,
             surface_name,
             queue_ns,
             run_ns,
             elem(action_result, 1)
           )}
      end
    end

    defp deliver_job(_config, {:ash_a2ui, _lane, _surface, _n}, {:exit, reason}, socket) do
      Logger.warning("An A2UI task exited: #{Exception.format_exit(reason)}")
      {:halt, socket}
    end

    # A refresh or a URL-context rebuild, delivered: the payload says which.
    defp deliver_job(
           config,
           {:ash_a2ui, :model, kind, _n} = key,
           {:ok, {_price, _queue_ns, run_ns, _inputs, payload}},
           socket
         ) do
      {scheduler, starts, _write?} =
        Scheduler.done(socket.assigns.ash_a2ui_scheduler, :serial, key)

      socket =
        socket
        |> assign(ash_a2ui_scheduler: scheduler)
        |> start_jobs(starts)
        |> apply_model(config, kind, payload)

      :telemetry.execute(
        [:ash_a2ui, :live_view, :model],
        %{
          duration_ms: System.convert_time_unit(run_ns, :native, :millisecond),
          messages_bytes: 0
        },
        %{kind: model_kind(kind)}
      )

      {:halt, socket}
    end

    defp deliver_job(_config, _key, _result, socket), do: {:cont, socket}

    defp model_kind(:refresh), do: :refresh
    defp model_kind({:url_ctx, _ctx}), do: :url_context
    defp model_kind(_other), do: :model

    defp rekey({:ash_a2ui, lane, surface_name, _n}, socket),
      do: {:ash_a2ui, lane, surface_name, socket.assigns.ash_a2ui_job + 1}

    defp start_jobs(socket, starts) do
      Enum.reduce(starts, socket, fn {:start, key, _kind, fun}, socket ->
        price = socket.assigns.ash_a2ui_scheduler.write_seq

        start_async(socket, key, fn ->
          started = System.monotonic_time()
          {inputs, result} = fun.()
          {price, 0, System.monotonic_time() - started, inputs, result}
        end)
      end)
    end

    defp emit_call_telemetry(socket, message, lane, surface_name, queue_ns, run_ns, messages) do
      {name, _context} = action_name(message) || {"", %{}}
      bytes = if messages == [], do: 0, else: messages |> Jason.encode!() |> byte_size()

      :telemetry.execute(
        [:ash_a2ui, :live_view, :call],
        %{
          duration_ms: System.convert_time_unit(run_ns, :native, :millisecond),
          queue_ms: System.convert_time_unit(queue_ns, :native, :millisecond),
          messages_bytes: bytes
        },
        %{name: name, lane: lane, surface: surface_name}
      )

      socket
    end

    # `on_settled` (a write's answer): the host hears every settled write
    # with the messages it pushed, and returns the socket.
    defp on_settled(config, lane, message, outcome, messages, socket) do
      {name, _context} = action_name(message) || {"", %{}}

      case config.on_settled do
        callback when lane == :write and is_function(callback, 3) ->
          callback.(
            name,
            if(outcome == :ok, do: {:ok, messages}, else: {:error, messages}),
            socket
          )

        _other ->
          socket
      end
    end

    # What a delivered answer does, by the surface it belongs to.
    defp apply_delivered(socket, config, lane, surface_name, message, action_result) do
      if surface_name == :main do
        apply_main_message(config, message, action_result, socket, lane)
      else
        apply_surface_message(config, surface_name, message, action_result, socket, lane)
      end
    end

    # A refresh's reads, delivered: what the server owns is pushed, and the
    # state that was spent scheduling the read is cleared.
    defp apply_model(
           socket,
           config,
           :refresh,
           {:refresh, {model, messages, held, surface_models, surface_messages, surface_helds}}
         ) do
      socket =
        socket
        |> assign(
          ash_a2ui_refresh_scheduled?: false,
          ash_a2ui_refresh_cells: [],
          ash_a2ui_held: held
        )
        |> track_query_state(model)
        |> track_context_state(model)
        |> track_documents(config, model)

      socket =
        surface_helds
        |> Enum.reduce(socket, fn {name, held}, socket ->
          update_surface_state(socket, name, &Map.put(&1, :held, held))
        end)
        |> then(fn socket ->
          Enum.reduce(
            surface_models,
            push_messages(socket, messages ++ surface_messages),
            fn {name, model}, socket -> follow_logs(socket, config, name, [model]) end
          )
        end)

      follow_logs(socket, config, nil, model)
    end

    # A URL-context rebuild, delivered: dropped when a newer navigation won.
    defp apply_model(socket, config, {:url_ctx, ctx}, {:url_ctx, data_model}) do
      if socket.assigns.ash_a2ui_url_ctx != ctx do
        socket
      else
        socket
        |> track_query_state([data_model])
        |> track_context_state([data_model])
        |> track_documents(config, [data_model])
        |> track_held([data_model])
        |> push_messages([data_model])
        |> follow_logs(config, nil, [data_model])
      end
    end

    # A built extra surface whose selection changed: the re-read delivered —
    # one root write, the element never remounts.
    defp apply_model(socket, config, {:surface, name}, {:retained_surface, name, model}) do
      surface = Enum.find(config.surfaces, &(&1.name == name))
      state = socket.assigns.ash_a2ui_surfaces[name] || %{}
      opts = state_opts(call_opts(socket), state)

      {_, held} =
        AshA2ui.Refresh.messages(surface.ui, [model], state[:held] || AshA2ui.Refresh.new(), opts)

      socket
      |> update_surface_state(name, &%{&1 | held: held})
      |> push_messages([model])
      |> follow_logs(config, name, [model])
    end

    defp apply_model(socket, _config, _kind, _payload), do: socket

    # A hook, and not a clause of handle_async/4: a host that has its own handle_async/3
    # hands only the surfaces on.
    defp preview_read({:ash_a2ui_preview, _call}, {:ok, {_outcome, messages}}, socket),
      do: {:halt, push_messages(socket, messages)}

    defp preview_read({:ash_a2ui_preview, call}, {:exit, _reason}, socket) do
      error = {:error, "ACTION_FAILED", "The preview was not read."}
      {:halt, push_messages(socket, [AshA2ui.Encoder.agent_function_response(call, error)])}
    end

    defp preview_read(_key, _result, socket), do: {:cont, socket}

    # A message from an extra surface (`:surfaces`), by the `surfaceId` it
    # names; anything else (a rendererFunctionResponse names none) is the
    # main surface's.
    defp message_surface(%{surfaces: []}, _message), do: nil

    defp message_surface(config, message) do
      case message_surface_id(message) do
        surface_id when is_binary(surface_id) ->
          Enum.find(config.surfaces, &(&1.surface_id == surface_id))

        _none ->
          nil
      end
    end

    defp message_surface_id(%{"callAgentFunction" => %{"surfaceId" => surface_id}}),
      do: surface_id

    defp message_surface_id(%{"action" => %{"surfaceId" => surface_id}}), do: surface_id
    defp message_surface_id(%{"error" => %{"surfaceId" => surface_id}}), do: surface_id
    defp message_surface_id(_message), do: nil

    # The extra surface's UI answers, with the same call options; its
    # follow-ups are tracked in its own state and never touch the main
    # surface's query/context state or the URL.
    defp handle_surface_message(config, surface, message, socket) do
      schedule_action(config, surface, message, socket, [])
    end

    # An extra surface's answer, delivered. Its follow-ups are tracked in its
    # own state and never touch the main surface's query/context state or the
    # URL.
    defp apply_surface_message(config, surface_name, message, {outcome, messages}, socket, lane) do
      socket =
        socket
        |> update_surface_state(surface_name, &track_states(&1, messages, message))
        |> push_messages(messages)
        |> follow_logs(config, surface_name, messages)
        |> maybe_patch_as_of(config, outcome, message)
        |> maybe_patch_world(config, outcome, message, messages)
        |> maybe_document_submitted(config, outcome, message, messages)
        |> maybe_form_submitted(config)

      socket =
        case maybe_open_surface(config, outcome, message, socket) do
          {:noreply, socket} -> socket
          other -> other
        end

      on_settled(config, lane, message, outcome, messages, socket)
    end

    defp handle_main_message(config, message, socket, sends) do
      fields = Enum.map(socket.assigns[:ash_a2ui_upload_names] || [], &Atom.to_string/1)

      case Map.take(sends, fields) do
        sends when map_size(sends) == 0 ->
          schedule_action(config, nil, message, socket, [])

        sends ->
          # The submit waits for its files: they may still be on their way.
          socket
          |> Phoenix.Component.assign(:ash_a2ui_upload_submit, %{message: message, sends: sends})
          |> then(&try_upload_submit(config, &1))
      end
    end

    # The main surface's answer, applied on this process once its task
    # delivered it (or a synchronous caller — the upload submit — brought it
    # back).
    defp apply_main_message(config, message, {outcome, messages}, socket, lane) do
      case {outcome, message} do
        {:ok, %{"rendererFunctionResponse" => response}} ->
          settle_function_response(config, response, socket)

        _action_call_or_refusal ->
          previous_context = socket.assigns.ash_a2ui_context_state
          previous_query = socket.assigns.ash_a2ui_query_state

          socket =
            socket
            |> track_query_state(messages)
            |> track_context_state(messages)
            |> track_documents(config, messages)
            |> track_held(messages, message)
            |> push_messages(messages)
            |> follow_logs(config, nil, messages)
            |> maybe_patch_context(config, previous_context)
            |> maybe_patch_query(config, previous_query)
            |> maybe_patch_document(config, outcome, message)
            |> maybe_patch_as_of(config, outcome, message)
            |> maybe_patch_world(config, outcome, message, messages)
            |> maybe_document_submitted(config, outcome, message, messages)
            |> maybe_form_submitted(config)

          socket = on_settled(config, lane, message, outcome, messages, socket)

          case maybe_open_surface(config, outcome, message, socket) do
            {:noreply, socket} -> socket
            other -> other
          end
      end
    end

    # --- the work leaves this process (the scheduler) ------------------------

    # A `callAgentFunction` message runs in a task, through the scheduler:
    # writes apply in send order, reads run beside them and are re-run when
    # a write lands first, and a superseded search's writes are dropped
    # (`AshA2ui.LiveRenderer.Scheduler`).
    defp schedule_action(config, surface, message, socket, extra_opts) do
      {name, _context} = action_name(message) || {"", %{}}
      lane = Scheduler.lane(name)
      n = socket.assigns.ash_a2ui_job + 1
      surface_name = if surface, do: surface.name, else: :main
      key = {:ash_a2ui, lane, surface_name, n}
      inputs = task_inputs(config, socket, extra_opts)
      ui = if surface, do: surface.ui, else: config.ui

      fun = fn -> {inputs, {ui, message, config.action_fn.(ui, message, inputs)}} end
      pushed = System.monotonic_time()

      {scheduler, starts} =
        Scheduler.push(
          socket.assigns.ash_a2ui_scheduler,
          lane,
          key,
          surface_name,
          bind_task(fun)
        )

      socket = assign(socket, ash_a2ui_scheduler: scheduler, ash_a2ui_job: n)

      socket =
        Enum.reduce(starts, socket, fn {:start, started_key, _kind, started_fun}, socket ->
          price = scheduler.write_seq

          start_async(socket, started_key, fn ->
            started = System.monotonic_time()
            {own_inputs, {ui, message, action_result}} = started_fun.()
            ended = System.monotonic_time()
            {price, started - pushed, ended - started, own_inputs, {ui, message, action_result}}
          end)
        end)

      {:noreply, socket}
    end

    # Only the plain values a task may touch: what a call needs. The socket
    # never crosses.
    defp task_inputs(config, socket, extra_opts) do
      call_opts(socket) ++
        extra_opts ++
        inputs_opts(config, socket) ++
        form_submit_opts(config)
    end

    # A form's submit that succeeded hands its record to the host's
    # `:on_form_submit`. The handler runs in this process and reports the
    # record through `ActionHandler.handle/3`'s `:on_form_submit`, as a
    # message this process reads back as soon as the call returns.
    defp form_submit_opts(%{on_form_submit: callback}) when is_function(callback, 3) do
      pid = self()
      [on_form_submit: fn record, action -> send(pid, {@form_submitted, record, action}) end]
    end

    defp form_submit_opts(_config), do: []

    defp maybe_form_submitted(socket, %{on_form_submit: callback})
         when is_function(callback, 3) do
      case socket.assigns[:ash_a2ui_form_submitted] do
        [{record, action} | rest] ->
          socket = assign(socket, :ash_a2ui_form_submitted, rest)
          callback.(record, action, socket)

        _none ->
          socket
      end
    end

    defp maybe_form_submitted(socket, _config), do: socket

    # An editable document's submit that succeeded hands its result to the
    # host's `:on_document_submit`: the result its outcome carries.
    defp maybe_document_submitted(socket, %{on_document_submit: callback}, :ok, message, messages)
         when is_function(callback, 3) do
      case action_name(message) do
        {"document_submit", %{"document" => name}} when is_binary(name) ->
          case action_result(messages) do
            nil -> socket
            result -> callback.(result, name, socket)
          end

        _other ->
          socket
      end
    end

    defp maybe_document_submitted(socket, _config, _outcome, _message, _messages), do: socket

    # What a successful action answered with (the feedback's "result").
    defp action_result(messages) do
      Enum.find_value(messages, fn
        %{
          "updateDataModel" => %{
            "path" => "/ui/feedback",
            "value" => %{"kind" => "success"} = feedback
          }
        } ->
          Map.get(feedback, "result", %{})

        _message ->
          nil
      end)
    end

    # A basic-catalog reference link arrives as an "open_surface" ashAction
    # call. Once the handler accepted it
    # (the field links to that surface for this actor), it navigates exactly
    # like the "a2ui:open_surface" event the admin catalog's link cells push.
    defp maybe_open_surface(config, :ok, message, socket) do
      case action_name(message) do
        {"open_surface", context} when is_map(context) ->
          handle_open_surface(config, Map.take(context, ["surface", "recordId"]), socket)

        _other ->
          {:noreply, socket}
      end
    end

    defp maybe_open_surface(_config, _outcome, _message, socket), do: {:noreply, socket}

    defp action_name(%{
           "callAgentFunction" => %{"callFunction" => %{"args" => %{"name" => name} = args}}
         }),
         do: {name, Map.get(args, "context", %{})}

    defp action_name(_message), do: nil

    # A rendererFunctionResponse settles the pending call with its id, once.
    defp settle_function_response(config, %{"functionCallId" => call_id} = response, socket) do
      case Map.pop(socket.assigns.ash_a2ui_pending_calls, call_id, :none) do
        {:none, _pending} ->
          Logger.warning(
            "Dropped an A2UI rendererFunctionResponse for #{inspect(call_id)}: no pending call " <>
              "has that id (a duplicate, a late answer, or an id this LiveView never sent)."
          )

          socket

        {function_name, pending} ->
          log_function_error(function_name, call_id, response)
          socket = assign(socket, :ash_a2ui_pending_calls, pending)

          case config.on_function_response do
            callback when is_function(callback, 3) -> callback.(response, function_name, socket)
            _none -> socket
          end
      end
    end

    defp log_function_error(function_name, call_id, %{"error" => %{"code" => code}}) do
      Logger.warning(
        "A2UI renderer function #{function_name} (#{inspect(call_id)}) failed: #{code}"
      )
    end

    defp log_function_error(_function_name, _call_id, _response), do: :ok

    # deep_link: a changed /context is written back to the URL (the ctx
    # params), so the selection is shareable and back-button friendly.
    defp maybe_patch_context(socket, %{deep_link: true}, previous) do
      current = socket.assigns.ash_a2ui_context_state
      uri = socket.assigns[:ash_a2ui_uri]

      if is_binary(uri) and is_map(current) and current != previous do
        ctx = context_ids(current)

        if ctx == socket.assigns[:ash_a2ui_url_ctx] do
          socket
        else
          socket
          |> assign(:ash_a2ui_url_ctx, ctx)
          |> push_patch(to: patched_path(uri, ctx), replace: false)
        end
      else
        socket
      end
    end

    defp maybe_patch_context(socket, _config, _previous), do: socket

    # query_in_url: a changed /query state is written to the URL's q params,
    # replacing the history entry, so going back to the page restores it.
    defp maybe_patch_query(socket, %{query_in_url: true}, previous) do
      uri = socket.assigns[:ash_a2ui_uri]
      current = url_query(socket.assigns.ash_a2ui_query_state)

      if is_binary(uri) and current != url_query(previous) do
        push_patch(socket, to: query_path(uri, current), replace: true)
      else
        socket
      end
    end

    defp maybe_patch_query(socket, _config, _previous), do: socket

    # The part of a /query state the URL carries: what a person chose, not
    # what the query derived. A single table's state has a "page"; a
    # multi-table surface's is keyed by table.
    defp url_query(state) when is_map(state) do
      if Map.has_key?(state, "page") do
        state |> Map.take(@url_query_keys) |> compact()
      else
        for {table, table_state} <- state, is_map(table_state), into: %{} do
          {table, table_state |> Map.take(@url_query_keys) |> compact()}
        end
        |> compact()
      end
    end

    defp url_query(_none), do: %{}

    defp compact(map) do
      map
      |> Enum.map(fn
        {key, value} when is_map(value) -> {key, compact(value)}
        pair -> pair
      end)
      |> Enum.reject(fn {_key, value} -> value in [nil, "", %{}] end)
      |> Map.new()
    end

    defp query_path(uri, query) do
      %URI{path: path, query: params} = URI.parse(uri)

      params =
        (params || "")
        |> Query.decode()
        |> Map.delete("q")
        |> then(&if(query == %{}, do: &1, else: Map.put(&1, "q", query)))

      case Query.encode(params) do
        "" -> path || "/"
        encoded -> (path || "/") <> "?" <> encoded
      end
    end

    # An accepted "document_pane" (the pane's switch): the address keeps it,
    # `?<url_param>=shown` while open and no parameter while closed; a
    # `shown_when` pane's `=hidden` while closed (`DocumentPane.put_param/3`).
    defp maybe_patch_document(socket, config, :ok, message) do
      with {"document_pane", %{"pane" => name, "shown" => shown}} when is_boolean(shown) <-
             action_name(message),
           %AshA2ui.DocumentPane{} = pane <-
             Enum.find(
               AshA2ui.DocumentPane.panes(config.ui),
               &(Atom.to_string(&1.name) == name)
             ) do
        address = socket.assigns.ash_a2ui_document_address

        address =
          cond do
            shown -> Map.put(address, name, true)
            pane.shown_when -> Map.put(address, name, false)
            true -> Map.delete(address, name)
          end

        socket = socket |> assign(:ash_a2ui_document_address, address) |> sync_document_state()

        case socket.assigns[:ash_a2ui_uri] do
          uri when is_binary(uri) ->
            push_patch(socket, to: document_path(uri, pane, shown), replace: false)

          _not_at_the_router ->
            socket
        end
      else
        _other -> socket
      end
    end

    defp maybe_patch_document(socket, _config, _outcome, _message), do: socket

    # A tape moved (AshA2ui.Tape): the moment goes to the address, and
    # handle_params/4 takes it from there, as from any other link with one.
    defp maybe_patch_as_of(socket, config, :ok, message) do
      with {"tape", context} <- action_name(message),
           {:ok, as_of} <- AshA2ui.Tape.requested(context) do
        patch_as_of(socket, config, as_of)
      else
        _other -> socket
      end
    end

    defp maybe_patch_as_of(socket, _config, _outcome, _message), do: socket

    defp patch_as_of(%{assigns: %{ash_a2ui_uri: uri}} = socket, %{time_travel: true}, as_of)
         when is_binary(uri),
         do: push_patch(socket, to: AshA2ui.AsOf.put_param(request_path(uri), as_of))

    defp patch_as_of(socket, _config, _as_of) do
      Logger.error(
        "a :tape was moved on #{inspect(socket.view)}, which does not read ?as_of=: it needs " <>
          "`time_travel: true` and a route of its own"
      )

      socket
    end

    # The surface's button to the live records, or a world it has just made: the
    # address, and handle_params/4 takes it from there. A page that does not read
    # ?world= stays where it is, unless it was opened with one: then it has only
    # that button.
    defp maybe_patch_world(socket, %{worlds: true}, :ok, message, messages) do
      case action_name(message) do
        {"world", %{"live" => true}} -> patch_world(socket, nil)
        {"fork_world", _context} -> patch_fork(socket, action_result(messages))
        _other -> socket
      end
    end

    defp maybe_patch_world(
           %{assigns: %{ash_a2ui_world_uri: uri}} = socket,
           _config,
           :ok,
           message,
           _messages
         ) do
      case action_name(message) do
        {"world", %{"live" => true}} ->
          push_navigate(socket, to: uri |> request_path() |> AshA2ui.World.put_param(nil))

        _other ->
          socket
      end
    end

    defp maybe_patch_world(socket, _config, _outcome, _message, _messages), do: socket

    defp patch_fork(socket, %{"world" => ref}), do: patch_world(socket, ref)
    defp patch_fork(socket, _no_result), do: socket

    defp patch_world(socket, ref) do
      to = AshA2ui.World.put_param(request_path(socket.assigns.ash_a2ui_uri), ref)
      push_patch(socket, to: to)
    end

    defp document_path(uri, pane, shown) do
      %URI{path: path, query: query} = URI.parse(uri)

      params =
        (query || "")
        |> Query.decode()
        |> AshA2ui.DocumentPane.put_param(pane, shown)

      case Query.encode(params) do
        "" -> path || "/"
        encoded -> (path || "/") <> "?" <> encoded
      end
    end

    defp context_ids(context_state) do
      for {name, %{"value" => value}} <- context_state,
          is_binary(value) and value != "",
          into: %{},
          do: {name, value}
    end

    defp patched_path(uri, ctx) do
      %URI{path: path, query: query} = URI.parse(uri)

      params =
        (query || "")
        |> Query.decode()
        |> Map.delete("ctx")
        |> then(&if(ctx == %{}, do: &1, else: Map.put(&1, "ctx", ctx)))

      case Query.encode(params) do
        "" -> path || "/"
        encoded -> (path || "/") <> "?" <> encoded
      end
    end

    @doc """
    Delivers the async surface bootstrap started by `mount/3`. On `{:ok,
    messages}` the messages are tracked (query/context state) and pushed to
    the hook; on `{:exit, reason}` the LiveView exits with the same reason —
    a failed bootstrap must crash loudly, not strand the client on the
    skeleton.
    """
    def handle_async(config, :ash_a2ui_surface, {:ok, messages}, socket) do
      socket =
        socket
        |> track_query_state(messages)
        |> track_context_state(messages)
        |> track_documents(config, messages)
        |> track_held(messages)
        |> push_messages(messages)
        |> assign(:ash_a2ui_page_sent, built_page(messages))
        |> run_url_reports(config, messages)
        |> follow_logs(config, nil, messages)

      # A patch that arrived while the bootstrap was reading is applied now,
      # against the state this bootstrap just pushed.
      case socket.assigns[:ash_a2ui_url_query_pending] do
        params when is_map(params) ->
          {:noreply, pending_socket} =
            socket
            |> assign(:ash_a2ui_url_query_pending, nil)
            |> run_url_queries(config, params)

          {:noreply, push_page(pending_socket, config)}

        _none ->
          {:noreply, push_page(socket, config)}
      end
    end

    def handle_async(_config, :ash_a2ui_surface, {:exit, reason}, _socket) do
      exit(reason)
    end

    def handle_async(config, {:ash_a2ui_surface, name}, {:ok, messages}, socket) do
      socket =
        update_surface_state(socket, name, fn state ->
          state |> track_states(messages, nil) |> Map.put(:built?, true)
        end)

      {:noreply, socket |> push_messages(messages) |> follow_logs(config, name, messages)}
    end

    def handle_async(_config, {:ash_a2ui_surface, _name}, {:exit, reason}, _socket) do
      exit(reason)
    end

    @doc false
    def handle_notification(config, message, socket)

    # Nobody on this page asked for it, so it leaves alone what they have open
    # (`AshA2ui.Refresh`).
    def handle_notification(config, @refresh_message, socket) do
      # Off this process: the reads run in a task on the serial lane; what
      # they find is applied when the task delivers.
      cells = socket.assigns.ash_a2ui_refresh_cells
      n = socket.assigns.ash_a2ui_job + 1
      key = {:ash_a2ui, :model, :refresh, n}
      inputs = refresh_inputs(socket)

      fun = fn -> {inputs, {:refresh, build_refresh(config, cells, inputs)}} end

      {scheduler, starts} =
        Scheduler.push(
          socket.assigns.ash_a2ui_scheduler,
          :model,
          key,
          :refresh,
          bind_task(fun)
        )

      socket =
        socket
        |> assign(
          ash_a2ui_scheduler: scheduler,
          ash_a2ui_job: n,
          ash_a2ui_refresh_scheduled?: false,
          ash_a2ui_refresh_cells: []
        )
        |> start_model_jobs(starts)

      {:noreply, socket}
    end

    def handle_notification(config, @log_message, socket),
      do: {:noreply, read_logs(socket, config)}

    # The report of a successful submit arrives while this process is idle
    # (the action runs in a task), so it is stashed for the answer's apply.
    def handle_notification(_config, {@form_submitted, record, action}, socket) do
      {:noreply, update(socket, :ash_a2ui_form_submitted, &(List.wrap(&1) ++ [{record, action}]))}
    end

    # A log has newer lines (AshA2ui.LogTail.broadcast/2). One that nothing
    # here follows any more is left alone.
    def handle_notification(config, {AshA2ui.LogTail, topic}, socket),
      do: {:noreply, log_lines_added(socket, config, topic)}

    # So does an endpoint's broadcast on a log's topic, unless the topic is
    # one the whole surface listens to as well.
    def handle_notification(
          %{pubsub: %{topics: topics}} = config,
          %{topic: topic},
          %{assigns: %{ash_a2ui_logs: %{topics: logs}}} = socket
        )
        when is_map_key(logs, topic) do
      if topic in topics or is_map_key(socket.assigns.ash_a2ui_cell_topics, topic),
        do: {:noreply, refresh_for(config, topic, socket)},
        else: {:noreply, log_lines_added(socket, config, topic)}
    end

    def handle_notification(%{pubsub: nil}, _message, socket) do
      {:noreply, socket}
    end

    # Any other message while :pubsub is configured is treated as a broadcast
    # on a subscribed topic (an %Ash.Notifier.Notification{}, a
    # %Phoenix.Socket.Broadcast{}, or an arbitrary payload) and coalesced into
    # the next scheduled refresh.
    # A message on the topic of a board's cell asks for that cell only.
    def handle_notification(config, %{topic: topic}, socket),
      do: {:noreply, refresh_for(config, topic, socket)}

    def handle_notification(config, _message, socket),
      do: {:noreply, refresh_for(config, nil, socket)}

    defp refresh_for(config, topic, socket) do
      cells = Map.get(socket.assigns.ash_a2ui_cell_topics, topic, :all)

      config
      |> schedule_refresh(socket)
      |> update(:ash_a2ui_refresh_cells, &add_cells(&1, cells))
    end

    defp add_cells(scheduled, cells) when scheduled == :all or cells == :all, do: :all
    defp add_cells(scheduled, cells), do: Enum.uniq(scheduled ++ cells)

    # What a refresh job touches: plain values only.
    defp refresh_inputs(socket) do
      [
        refresh_opts: refresh_opts(socket),
        held: socket.assigns.ash_a2ui_held,
        cells: socket.assigns.ash_a2ui_refresh_cells,
        surfaces:
          Map.new(socket.assigns.ash_a2ui_surfaces, fn {name, state} ->
            {name,
             %{
               built?: state[:built?],
               held: state[:held],
               opts: state_opts(call_opts(socket), state)
             }}
          end)
      ]
    end

    # The refresh's reads, off this process: what the server owns of the
    # main surface and of every extra one that is built.
    defp build_refresh(config, cells, inputs) do
      opts = inputs[:refresh_opts]
      model = refreshed(config, cells, opts)

      {messages, held} = AshA2ui.Refresh.messages(config.ui, model, inputs[:held], opts)

      {surface_models, surface_messages, surface_helds} =
        Enum.reduce(config.surfaces, {[], [], %{}}, fn surface, {models, msgs, helds} ->
          name = surface.name

          case inputs[:surfaces][name] do
            %{built?: true, held: held_state, opts: surface_opts} ->
              model2 = config.data_model_fn.(surface.ui, surface_opts)

              {msgs2, held2} =
                AshA2ui.Refresh.messages(surface.ui, [model2], held_state, surface_opts)

              {models ++ [{name, model2}], msgs ++ msgs2, Map.put(helds, name, held2)}

            _not_built ->
              {models, msgs, helds}
          end
        end)

      {model, messages, held, surface_models, surface_messages, surface_helds}
    end

    # The named cells, read as the last pushed /query and /context say.
    defp refreshed(config, [_ | _] = cells, opts) do
      AshA2ui.ActionHandler.refresh_tables!(config.ui, cells, opts)
    rescue
      # The world can no longer be read: the whole page says so.
      AshA2ui.World.Refused -> [config.data_model_fn.(config.ui, opts)]
    end

    defp refreshed(config, _all, opts),
      do: [config.data_model_fn.(config.ui, opts)]

    defp subscribe(socket, %{pubsub: nil}), do: socket

    # A topic listed for the whole surface is not also one of a cell's.
    defp subscribe(socket, %{pubsub: pubsub, ui: ui}) do
      cell_topics =
        ui |> AshA2ui.Board.cell_topics(pubsub.cell_topics) |> Map.drop(pubsub.topics)

      Enum.each(pubsub.topics, &Phoenix.PubSub.subscribe(pubsub.module, &1))
      Enum.each(Map.keys(cell_topics), &Phoenix.PubSub.subscribe(pubsub.module, &1))
      assign(socket, :ash_a2ui_cell_topics, cell_topics)
    end

    # --- log tails (AshA2ui.LogTail) ----------------------------------------

    # What follows the logs of the page: `topics` (`%{topic => [{surface,
    # name}]}`), what is `held` of each between two reads, and the ones that
    # are `due` a read. `nil` when nothing here does: no surface has a log
    # tail, there is no PubSub, or the page shows an instant.
    defp logs(%{pubsub: %{}} = config, nil) do
      uis = [config.ui | Enum.map(config.surfaces, & &1.ui)]

      if Enum.any?(uis, &(components(&1, :log_tail) != [])),
        do: %{topics: %{}, held: %{}, due: [], scheduled?: false}
    end

    defp logs(_config, _as_of), do: nil

    defp logs_opts(nil), do: []
    defp logs_opts(_logs), do: [follow_logs: true]

    # After messages that wrote a surface's logs: what was held is of before
    # them, and the logs may be of something else now. A topic that is
    # new here is read once more, for the lines written between the read that
    # was just sent and the subscription.
    defp follow_logs(%{assigns: %{ash_a2ui_logs: %{} = logs}} = socket, config, surface, messages) do
      written = messages |> Enum.map(&written_logs/1) |> Enum.reduce(%{}, &Map.merge(&2, &1))

      if written != %{} do
        {ui, opts} = log_surface(socket, config, surface)
        others = others_topics(logs.topics, surface)

        tails = AshA2ui.LogTail.topics(ui, opts)

        topics =
          Enum.reduce(tails, others, fn {name, topic}, topics ->
            Map.update(topics, topic, [{surface, name}], &[{surface, name} | &1])
          end)

        shared = config.pubsub.topics ++ Map.keys(socket.assigns.ash_a2ui_cell_topics)
        new = Map.keys(topics) -- Map.keys(logs.topics)
        gone = Map.keys(logs.topics) -- Map.keys(topics)

        Enum.each(new -- shared, &Phoenix.PubSub.subscribe(config.pubsub.module, &1))
        Enum.each(gone -- shared, &Phoenix.PubSub.unsubscribe(config.pubsub.module, &1))

        held =
          for {name, _topic} <- tails,
              state = written[Atom.to_string(name)],
              into: Map.reject(logs.held, fn {{held_by, _name}, _held} -> held_by == surface end),
              do: {{surface, name}, AshA2ui.LogTail.drawn(state)}

        socket = assign(socket, :ash_a2ui_logs, %{logs | topics: topics, held: held})
        Enum.reduce(new, socket, &log_lines_added(&2, config, &1))
      else
        socket
      end
    end

    defp follow_logs(socket, _config, _surface, _messages), do: socket

    defp others_topics(topics, surface) do
      for {topic, tails} <- topics,
          others = Enum.reject(tails, &(elem(&1, 0) == surface)),
          others != [],
          into: %{},
          do: {topic, others}
    end

    # The states of logs in a message, by the name of the log.
    defp written_logs(%{
           "updateDataModel" => %{"path" => "/log_tail/" <> name, "value" => state}
         }),
         do: %{name => state}

    defp written_logs(message), do: root_value(message, "log_tail", nil) || %{}

    # The UI module of a surface (`nil` is the main one) and what its logs are
    # read with.
    defp log_surface(socket, config, nil),
      do: {config.ui, context_opts(socket, socket.assigns.ash_a2ui_context_state)}

    defp log_surface(socket, config, name) do
      %{ui: ui} = Enum.find(config.surfaces, &(&1.name == name))
      {ui, context_opts(socket, socket.assigns.ash_a2ui_surfaces[name].context_state)}
    end

    defp context_opts(socket, context_state),
      do: call_opts(socket) ++ [context_state: context_state]

    defp log_lines_added(%{assigns: %{ash_a2ui_logs: %{} = logs}} = socket, config, topic) do
      case logs.topics do
        %{^topic => tails} ->
          if not logs.scheduled?,
            do: Process.send_after(self(), @log_message, config.refresh_debounce_ms)

          assign(socket, :ash_a2ui_logs, %{
            logs
            | due: Enum.uniq(logs.due ++ tails),
              scheduled?: true
          })

        _not_followed ->
          socket
      end
    end

    defp log_lines_added(socket, _config, _topic), do: socket

    # The logs that are due, each read on from what is held of it: the
    # messages write /log_tail/<name> and nothing else.
    defp read_logs(%{assigns: %{ash_a2ui_logs: %{} = logs}} = socket, config) do
      followed = logs.topics |> Map.values() |> List.flatten()

      {held, messages} =
        logs.due
        |> Enum.filter(&(&1 in followed))
        |> Enum.reduce({logs.held, []}, fn {surface, name} = tail, {held, messages} ->
          {ui, opts} = log_surface(socket, config, surface)
          {now, new} = AshA2ui.LogTail.follow(ui, name, held[tail], opts)
          {Map.put(held, tail, now), messages ++ new}
        end)

      socket
      |> assign(:ash_a2ui_logs, %{logs | held: held, due: [], scheduled?: false})
      |> push_messages(messages)
    end

    defp read_logs(socket, _config), do: socket

    defp schedule_refresh(config, socket) do
      if socket.assigns.ash_a2ui_refresh_scheduled? do
        socket
      else
        Process.send_after(self(), @refresh_message, config.refresh_debounce_ms)
        assign(socket, :ash_a2ui_refresh_scheduled?, true)
      end
    end

    defp push_messages(socket, []), do: socket

    defp push_messages(socket, messages) do
      socket
      |> track_renderer_calls(messages)
      |> push_event(@messages_event, %{messages: messages})
    end

    # Every callRendererFunction pushed is pending until the renderer's
    # rendererFunctionResponse with its id arrives.
    defp track_renderer_calls(socket, messages) do
      calls =
        for %{"callRendererFunction" => %{"functionCallId" => id, "callFunction" => call}} <-
              messages,
            into: %{},
            do: {id, call["@call"]}

      if calls == %{},
        do: socket,
        else:
          assign(
            socket,
            :ash_a2ui_pending_calls,
            Map.merge(socket.assigns.ash_a2ui_pending_calls, calls)
          )
    end

    # Remembers the last /query state pushed to the client (from the full
    # data model: the inline createSurface.dataModel on mount, a root
    # updateDataModel on refresh, or a /query update in an action follow-up)
    # so PubSub refreshes can re-run the user's current query instead of the
    # declared defaults.
    defp track_query_state(socket, messages) do
      assign(
        socket,
        :ash_a2ui_query_state,
        fold_query_state(socket.assigns.ash_a2ui_query_state, messages)
      )
    end

    defp fold_query_state(state, messages) do
      Enum.reduce(messages, state, fn
        %{"updateDataModel" => %{"path" => "/query", "value" => value}}, _acc
        when is_map(value) ->
          value

        # Multi-table surfaces scope follow-ups per table
        # (/query/<component_name>); fold them into the tracked keyed map.
        %{"updateDataModel" => %{"path" => "/query/" <> table, "value" => value}}, acc
        when is_map(value) ->
          Map.put((is_map(acc) && acc) || %{}, table, value)

        message, acc ->
          root_value(message, "query", acc)
      end)
    end

    # Same for the last /context state (surface contexts): a context change
    # rewrites /context wholesale; the full data model carries it under
    # "context".
    defp track_context_state(socket, messages) do
      assign(
        socket,
        ash_a2ui_context_state:
          fold_context_state(socket.assigns.ash_a2ui_context_state, messages),
        ash_a2ui_tree_state: fold_tree_state(socket.assigns.ash_a2ui_tree_state, messages),
        ash_a2ui_diff_state: fold_diff_state(socket.assigns.ash_a2ui_diff_state, messages)
      )
    end

    # What is open in each tree (`AshA2ui.Tree`), `%{"<name>" => paths}`: a
    # refresh reads those entries again and leaves them open.
    defp fold_tree_state(open, messages) do
      Enum.reduce(messages, open, fn
        %{"updateDataModel" => %{"path" => "/tree/" <> name, "value" => value}}, acc ->
          Map.put(acc, name, value["open"])

        message, acc ->
          message |> root_value("tree", nil) |> open_in_trees(acc)
      end)
    end

    # Which comparison the reader opened, and how it was then (`AshA2ui.Diff`).
    defp fold_diff_state(opened, messages) do
      Enum.reduce(messages, opened, fn
        %{"updateDataModel" => %{"path" => "/diff/" <> name, "value" => value}}, acc ->
          Map.put(acc, name, Map.take(value, ["id", "opened"]))

        message, acc ->
          for {name, value} <- root_value(message, "diff", nil) || %{},
              into: acc,
              do: {name, Map.take(value, ["id", "opened"])}
      end)
    end

    defp open_in_trees(nil, open), do: open

    defp open_in_trees(trees, _open),
      do: Map.new(trees, fn {name, value} -> {name, value["open"]} end)

    defp fold_context_state(state, messages) do
      Enum.reduce(messages, state, fn
        %{"updateDataModel" => %{"path" => "/context", "value" => value}}, _acc
        when is_map(value) ->
          value

        message, acc ->
          root_value(message, "context", acc)
      end)
    end

    # Whether each document pane's record carries a document, and whether it
    # opens the pane by default (`shown_when`, catalog 3.94), from every
    # message that sends the record (`/detail/<context>`, whole or in part):
    # `%{"<pane>" => boolean}` each, a pane absent until its record has
    # arrived. A message that rewrites `/ui` (the surface, a full refresh)
    # drew the panes with the same record, so only a record sent alone (a
    # context change) shows or hides a pane it changes.
    defp track_documents(socket, config, messages) do
      panes = AshA2ui.DocumentPane.panes(config.ui)

      {present, defaults} =
        Enum.reduce(
          messages,
          {socket.assigns.ash_a2ui_document_present, socket.assigns.ash_a2ui_document_default},
          fn message, acc -> Enum.reduce(panes, acc, &put_document_present(&2, &1, message)) end
        )

      change =
        &assign(&1, ash_a2ui_document_present: present, ash_a2ui_document_default: defaults)

      if Enum.any?(messages, &rewrites_ui?/1),
        do: socket |> change.() |> sync_document_state(),
        else: follow_documents(socket, config, change)
    end

    defp put_document_present({present, defaults}, pane, message) do
      case pane_document(message, pane) do
        {:ok, document} ->
          name = Atom.to_string(pane.name)

          {Map.put(present, name, is_map(document)),
           Map.put(defaults, name, is_map(document) and document["shownByDefault"] == true)}

        :none ->
          {present, defaults}
      end
    end

    defp rewrites_ui?(%{"createSurface" => _surface}), do: true

    defp rewrites_ui?(%{"updateDataModel" => %{"value" => %{"ui" => _ui}} = update}),
      do: Map.get(update, "path", "/") in ["/", ""]

    defp rewrites_ui?(_message), do: false

    # The panes drawn open: the address's word where it has one, else the
    # record's default (`shown_when`), which is closed until the record
    # arrives.
    defp sync_document_state(socket) do
      address = socket.assigns[:ash_a2ui_document_address] || %{}
      defaults = socket.assigns[:ash_a2ui_document_default] || %{}

      documents =
        for name <- Enum.uniq(Map.keys(address) ++ Map.keys(defaults)),
            Map.get(address, name, Map.get(defaults, name, false)) == true,
            into: %{},
            do: {name, true}

      socket |> assign(:ash_a2ui_document_state, documents) |> sync_document_shown()
    end

    # The panes drawn open, less those whose record arrived with no
    # document (see the moduledoc's "Document panes").
    defp sync_document_shown(socket) do
      present = socket.assigns[:ash_a2ui_document_present] || %{}

      shown =
        for {name, true} <- socket.assigns[:ash_a2ui_document_state] || %{},
            Map.get(present, name, true),
            into: %{},
            do: {name, true}

      assign(socket, :ash_a2ui_document_shown, shown)
    end

    # `{:ok, document | nil}` when `message` sends the pane's document (or
    # the record it travels in, or no record), `:none` when it says nothing
    # about it.
    defp pane_document(%{"createSurface" => %{"dataModel" => %{} = model}}, pane),
      do: {:ok, get_in(model, ["detail", Atom.to_string(pane.context), data_key(pane)])}

    defp pane_document(%{"updateDataModel" => %{"value" => value} = update}, pane) do
      context = Atom.to_string(pane.context)
      key = data_key(pane)
      record = "/detail/" <> context
      document = record <> "/" <> key

      case Map.get(update, "path", "/") do
        root when root in ["/", ""] -> model_document(value, ["detail", context, key])
        "/detail" -> model_document(value, [context, key])
        ^record -> record_document(value, key)
        ^document -> {:ok, value}
        _other -> :none
      end
    end

    defp pane_document(_message, _pane), do: :none

    defp data_key(pane), do: AshA2ui.DocumentPane.data_key(pane)

    defp model_document(%{} = value, path), do: {:ok, get_in(value, path)}
    defp model_document(_value, _path), do: :none

    # A record re-sent whole carries the key (`nil` without a document); a
    # partial write that leaves it out says nothing about it.
    defp record_document(nil, _key), do: {:ok, nil}

    defp record_document(%{} = record, key) when is_map_key(record, key),
      do: {:ok, Map.get(record, key)}

    defp record_document(_record, _key), do: :none

    # What a person has open on the main surface, from what it was sent.
    defp track_held(socket, messages, call \\ nil),
      do: update(socket, :ash_a2ui_held, &AshA2ui.Refresh.track(&1, messages, call))

    # The same two of an extra surface.
    defp track_states(state, messages, call) do
      state = track_reads(state, messages)
      %{state | held: AshA2ui.Refresh.track(state.held, messages, call)}
    end

    defp track_reads(state, messages) do
      %{
        state
        | query_state: fold_query_state(state.query_state, messages),
          context_state: fold_context_state(state.context_state, messages),
          tree_state: fold_tree_state(state.tree_state, messages),
          diff_state: fold_diff_state(state.diff_state, messages)
      }
    end

    # `key` of a whole data model: createSurface's inline dataModel, or a
    # root updateDataModel (no path, or "/"). Otherwise the tracked `acc`.
    defp root_value(%{"createSurface" => %{"dataModel" => %{} = model}}, key, acc),
      do: map_value(model, key, acc)

    defp root_value(%{"updateDataModel" => %{"value" => %{} = model} = update}, key, acc) do
      if Map.get(update, "path", "/") == "/", do: map_value(model, key, acc), else: acc
    end

    defp root_value(_message, _key, acc), do: acc

    defp map_value(model, key, acc) do
      case Map.get(model, key) do
        value when is_map(value) -> value
        _absent -> acc
      end
    end

    # --- file uploads (AshA2ui.Upload) -------------------------------------

    @doc false
    def default_render(assigns) do
      assigns =
        assigns
        |> Map.put_new(:uploads, nil)
        |> Map.put_new(:ash_a2ui_upload_names, [])

      ~H"""
      <.surface_container />
      <.upload_inputs uploads={@uploads} names={@ash_a2ui_upload_names} />
      """
    end

    attr(:uploads, :map, default: nil, doc: "The LiveView's `@uploads`.")

    attr(:names, :list,
      default: [],
      doc: "The upload fields' names, `@ash_a2ui_upload_names`."
    )

    @doc """
    The hidden form holding the upload fields' `live_file_input`s, which the
    renderer hands the chosen files to on submit. Draws nothing when the
    surface has no upload field. See "File uploads".
    """
    def upload_inputs(assigns) do
      assigns =
        assign(
          assigns,
          :configs,
          for(name <- assigns.names, conf = (assigns.uploads || %{})[name], conf, do: conf)
        )

      ~H"""
      <form
        :if={@configs != []}
        id="ash-a2ui-uploads"
        phx-change="a2ui:uploads"
        phx-auto-recover="ignore"
        hidden
      >
        <.live_file_input :for={conf <- @configs} upload={conf} />
      </form>
      """
    end

    # The main surface's upload fields, each allowed under its own name.
    defp allow_uploads(socket, config) do
      uploads = upload_fields(config.ui)

      socket =
        Enum.reduce(uploads, socket, fn {name, upload}, socket ->
          Phoenix.LiveView.allow_upload(
            socket,
            name,
            AshA2ui.Upload.allow_opts(upload) ++
              [progress: &upload_progress(config, &1, &2, &3)]
          )
        end)

      Phoenix.Component.assign(socket,
        ash_a2ui_upload_fields: uploads,
        ash_a2ui_upload_names: Map.keys(uploads),
        ash_a2ui_upload_submit: nil
      )
    end

    defp upload_fields(ui) when is_atom(ui) and not is_nil(ui) do
      if Code.ensure_loaded?(ui) and function_exported?(ui, :spark_dsl_config, 0),
        do: AshA2ui.ResolvedView.resolve(ui).uploads,
        else: %{}
    end

    defp upload_fields(_ui), do: %{}

    # How many files the renderer sends with this submit, by field name
    # (the transport's `_uploads` key). Only non-negative integers count.
    defp upload_counts(%{"_uploads" => sends}) when is_map(sends) do
      for {field, count} <- sends, is_binary(field), is_integer(count), count > 0, into: %{} do
        {field, count}
      end
    end

    defp upload_counts(_message), do: %{}

    @doc false
    def handle_upload_change(config, socket), do: try_upload_submit(config, socket)

    @doc false
    def upload_progress(config, _name, _entry, socket),
      do: try_upload_submit(config, socket)

    # A held submit runs once every file it sends has arrived or been
    # refused. Until then it waits for the next change or progress event.
    defp try_upload_submit(config, socket) do
      case socket.assigns[:ash_a2ui_upload_submit] do
        %{message: message, sends: sends} -> run_when_arrived(config, socket, message, sends)
        _none -> {:noreply, socket}
      end
    end

    defp run_when_arrived(config, socket, message, sends) do
      states =
        Map.new(sends, fn {field, count} -> {field, upload_state(socket, field, count)} end)

      if Enum.any?(states, fn {_field, state} -> state == :waiting end) do
        {:noreply, socket}
      else
        socket = Phoenix.Component.assign(socket, :ash_a2ui_upload_submit, nil)
        run_upload_submit(config, socket, message, states)
      end
    end

    # `:ready`, `{:problems, [{name, reason}]}` or `:waiting`, for one field.
    defp upload_state(socket, field, count) do
      case upload_conf(socket, field) do
        nil -> {:problems, []}
        conf -> conf_state(conf, count)
      end
    end

    defp conf_state(conf, count) do
      entries = conf.entries
      settled? = Enum.all?(entries, &settled?(conf, &1))

      problems =
        for entry <- entries,
            reason <- entry_problems(conf, entry),
            do: {entry.client_name, reason}

      cond do
        problems != [] and settled? -> {:problems, problems}
        length(entries) < count -> :waiting
        Enum.all?(entries, & &1.done?) -> :ready
        true -> :waiting
      end
    end

    defp settled?(conf, entry), do: entry.done? or entry_problems(conf, entry) != []

    defp entry_problems(conf, entry) do
      case Phoenix.Component.upload_errors(conf, entry) do
        [] -> if entry.valid?, do: [], else: [:not_accepted]
        reasons -> Enum.map(reasons, &problem_reason/1)
      end
    end

    defp problem_reason(reason) when reason in [:not_accepted, :too_large, :too_many_files],
      do: reason

    defp problem_reason(_reason), do: :failed

    defp upload_conf(socket, field) do
      Enum.find_value(socket.assigns[:ash_a2ui_upload_fields] || %{}, fn {name, _upload} ->
        Atom.to_string(name) == field && (socket.assigns[:uploads] || %{})[name]
      end)
    end

    # The paths are LiveView's and Plug.Upload's own temporary files, never
    # the client's.
    # sobelow_skip ["Traversal.FileModule"]
    defp run_upload_submit(config, socket, message, states) do
      problems =
        for {field, {:problems, [_ | _] = problems}} <- states, into: %{} do
          {field, {:error, problems}}
        end

      if problems == %{} do
        files = consume_files(socket, Map.keys(states))

        try do
          {:noreply,
           apply_main_message(
             config,
             message,
             config.action_fn.(
               config.ui,
               message,
               call_opts(socket) ++
                 [uploads: Map.new(files, fn {field, list} -> {field, {:ok, list}} end)] ++
                 inputs_opts(config, socket) ++ form_submit_opts(config)
             ),
             socket,
             :write
           )}
        after
          for {_field, list} <- files, %Plug.Upload{path: path} <- list, do: File.rm(path)
        end
      else
        socket = settle_upload_submit(socket)

        {:noreply,
         apply_main_message(
           config,
           message,
           config.action_fn.(
             config.ui,
             message,
             call_opts(socket) ++
               [uploads: problems] ++ inputs_opts(config, socket) ++ form_submit_opts(config)
           ),
           socket,
           :write
         )}
      end
    end

    # Each field's files, in the order they were chosen, copied out of
    # LiveView's temporary files into the LiveView's own (`Plug.Upload`
    # owns them and removes them with the process, if not before).
    defp consume_files(socket, fields) do
      for field <- fields, conf = upload_conf(socket, field), conf, into: %{} do
        {field, Enum.map(conf.entries, &consume_file(socket, &1))}
      end
    end

    # The paths are LiveView's and Plug.Upload's own temporary files, never
    # the client's.
    # sobelow_skip ["Traversal.FileModule"]
    defp consume_file(socket, entry) do
      Phoenix.LiveView.consume_uploaded_entry(socket, entry, fn %{path: path} ->
        copy = Plug.Upload.random_file!("ash_a2ui_upload")
        File.cp!(path, copy)

        {:ok,
         %Plug.Upload{path: copy, filename: entry.client_name, content_type: entry.client_type}}
      end)
    end

    # Cancels every entry of every upload field after a refused submit: the
    # next one sends its files again. (Consumed entries leave on their own.)
    defp settle_upload_submit(socket) do
      Enum.reduce(socket.assigns[:ash_a2ui_upload_fields] || %{}, socket, fn {name, _upload},
                                                                             socket ->
        case (socket.assigns[:uploads] || %{})[name] do
          %{entries: entries} ->
            Enum.reduce(entries, socket, &Phoenix.LiveView.cancel_upload(&2, name, &1.ref))

          _none ->
            socket
        end
      end)
    end

    # The host's inputs for the call's actions (`:inputs_fn`), server side.
    defp inputs_opts(%{inputs_fn: inputs_fn}, socket) when is_function(inputs_fn, 1),
      do: [inputs: inputs_fn.(socket)]

    defp inputs_opts(_config, _socket), do: []

    defp call_opts(socket) do
      [actor: socket.assigns.ash_a2ui_actor, tenant: socket.assigns.ash_a2ui_tenant] ++
        AshA2ui.AsOf.read_opt(socket.assigns[:ash_a2ui_as_of]) ++
        AshA2ui.World.read_opt(world: socket.assigns[:ash_a2ui_world]) ++
        Map.get(socket.assigns, :ash_a2ui_l10n, []) ++
        logs_opts(socket.assigns[:ash_a2ui_logs]) ++
        read_errors_opt(socket.assigns[:ash_a2ui_read_errors])
    end

    # Only when it is not the default: a callback of the host's may take the options it knows.
    defp read_errors_opt(:show), do: [read_errors: :show]
    defp read_errors_opt(_raise), do: []

    defp l10n_opts(config, nil), do: config.l10n
    defp l10n_opts(config, locale), do: [{:locale, locale} | config.l10n]

    defp refresh_opts(socket) do
      opts =
        state_opts(call_opts(socket) ++ page_opts(socket.assigns[:ash_a2ui_page]), %{
          query_state: socket.assigns.ash_a2ui_query_state,
          context_state: socket.assigns.ash_a2ui_context_state,
          tree_state: socket.assigns.ash_a2ui_tree_state,
          diff_state: socket.assigns.ash_a2ui_diff_state
        })

      # A full refresh rewrites /ui: an open document pane stays open, and
      # one the address closed stays closed (where it says nothing, the
      # refreshed record decides, as it did on the bootstrap).
      case socket.assigns[:ash_a2ui_document_address] do
        documents when is_map(documents) and map_size(documents) > 0 ->
          Keyword.put(opts, :document_state, documents)

        _none ->
          opts
      end
    end

    defp state_opts(opts, state) do
      opts = if state.tree_state == %{}, do: opts, else: [{:tree_state, state.tree_state} | opts]
      opts = if state.diff_state == %{}, do: opts, else: [{:diff_state, state.diff_state} | opts]

      opts =
        case state.query_state do
          nil -> opts
          query_state -> Keyword.put(opts, :query_state, query_state)
        end

      case state.context_state do
        nil -> opts
        context_state -> Keyword.put(opts, :context_state, context_state)
      end
    end

    defp normalize_surfaces(surfaces) do
      for {name, opts} <- surfaces do
        opts = Keyword.validate!(opts, [:ui, :context])
        ui = Keyword.fetch!(opts, :ui)
        context = Keyword.get(opts, :context)

        unless is_nil(context) or is_function(context, 2) do
          raise ArgumentError,
                "the #{inspect(name)} surface's :context must be a 2-arity function " <>
                  "(params, socket) -> selection map, got: #{inspect(context)}"
        end

        %{name: name, ui: ui, surface_id: AshA2ui.ResolvedView.surface_id(ui), context: context}
      end
    end

    defp normalize_pubsub(nil), do: nil

    defp normalize_pubsub(opts) do
      %{
        module: Keyword.fetch!(opts, :module),
        topics: Keyword.get(opts, :topics, []),
        cell_topics: Keyword.get(opts, :cell_topics, [])
      }
    end
  end
end
