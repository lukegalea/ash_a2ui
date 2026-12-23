# Minimal Phoenix test endpoint + router for LiveRenderer tests
# (Phoenix.LiveViewTest-ready). Guarded so the NO_PHOENIX CI job (which strips
# the Phoenix stack) still compiles test/support cleanly.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.Test.ErrorHTML do
    @moduledoc false

    def render(template, _assigns) do
      Phoenix.Controller.status_message_from_template(template)
    end
  end

  defmodule AshA2ui.Test.Router do
    @moduledoc false

    use Phoenix.Router

    import Phoenix.LiveView.Router

    pipeline :browser do
      plug(:accepts, ["html"])
      plug(:fetch_session)
    end

    pipeline :world_address do
      plug(AshA2ui.World.Plug, html: {AshA2ui.Test.WorldRefusedHTML, :page})
    end

    # What `AshA2ui.World.Plug` stands before: pages that show worlds and pages that do not.
    scope "/world-address" do
      pipe_through([:browser, :world_address])

      get("/controller", AshA2ui.Test.PlainNotesController, :index)
      post("/controller", AshA2ui.Test.PlainNotesController, :index)

      live_session :world_address, on_mount: AshA2ui.World.Plug do
        live("/plain", AshA2ui.Test.PlainNotesLive)
        live("/plain/:world", AshA2ui.Test.PlainNotesLive)
        live("/unread", AshA2ui.Test.WorldsUnreadLive)
        live("/worlds", AshA2ui.Test.WorldsLive)
      end
    end

    scope "/" do
      pipe_through(:browser)

      live_session :world_address_without_plug, on_mount: AshA2ui.World.Plug do
        live("/without-world-plug", AshA2ui.Test.PlainNotesLive)
      end

      # LiveRenderer test LiveViews (defined in test/live_renderer_test.exs;
      # the `live` macro only records the module as route metadata, so it is
      # safe to reference modules that are loaded later, at test time).
      live("/live-renderer/stubbed", AshA2ui.Test.StubbedLive)
      live("/live-renderer/static", AshA2ui.Test.StaticPageLive)
      live("/live-renderer/static-string", AshA2ui.Test.StaticStringPageLive)
      live("/live-renderer/function-call", AshA2ui.Test.FunctionCallLive)
      live("/live-renderer/pubsub", AshA2ui.Test.PubsubStubLive)
      live("/live-renderer/defaults", AshA2ui.Test.DefaultsLive)
      live("/live-renderer/query", AshA2ui.Test.QueryDefaultsLive)
      live("/live-renderer/query-pubsub", AshA2ui.Test.QueryPubsubLive)
      live("/live-renderer/query-url", AshA2ui.Test.QueryUrlLive)
      live("/live-renderer/board-cells", AshA2ui.Test.BoardCellsLive)
      live("/live-renderer/desk", AshA2ui.Test.DeskLive)
      live("/live-renderer/multi-table", AshA2ui.Test.MultiTableLive)
      live("/live-renderer/context-pubsub", AshA2ui.Test.ContextPubsubLive)
      live("/live-renderer/deep-link", AshA2ui.Test.DeepLinkLive)
      live("/live-renderer/report-deep-link", AshA2ui.Test.ReportDeepLinkLive)
      live("/live-renderer/people-deep-link", AshA2ui.Test.PeopleDeepLinkLive)
      live("/live-renderer/document-pane", AshA2ui.Test.DocumentPaneLive)
      live("/live-renderer/filled-draft", AshA2ui.Test.FilledDraftLive)
      live("/live-renderer/open-surface-callback", AshA2ui.Test.OpenSurfaceCallbackLive)
      live("/live-renderer/document-submit", AshA2ui.Test.DocumentSubmitLive)
      live("/live-renderer/packet", AshA2ui.Test.PacketLive)
      live("/live-renderer/host-inputs", AshA2ui.Test.HostInputsLive)
      live("/live-renderer/form-submit", AshA2ui.Test.FormSubmitLive)
      live("/live-renderer/localized", AshA2ui.Test.LocalizedLive)
      live("/live-renderer/titled", AshA2ui.Test.TitledLive)
      live("/live-renderer/page-values", AshA2ui.Test.PageValuesLive)
      live("/live-renderer/flow-values", AshA2ui.Test.FlowValuesLive)
      live("/live-renderer/surfaces", AshA2ui.Test.SurfacesLive)
      live("/live-renderer/time-travel", AshA2ui.Test.TimeTravelLive)
      live("/live-renderer/tape", AshA2ui.Test.TapeLive)
      live("/live-renderer/tape-beside", AshA2ui.Test.TapeBesideLive)
      live("/live-renderer/value-receipt", AshA2ui.Test.ValueReceiptLive)
      live("/live-renderer/run-log", AshA2ui.Test.RunLogLive)
      live("/live-renderer/job-graph", AshA2ui.Test.JobGraphLive)
      live("/live-renderer/part-diff", AshA2ui.Test.PartDiffLive)
      live("/live-renderer/parts-tree", AshA2ui.Test.PartsTreeLive)
      live("/live-renderer/parts-tree-beside", AshA2ui.Test.PartsTreeBesideLive)
      live("/live-renderer/run-log-beside", AshA2ui.Test.RunLogBesideLive)
      live("/live-renderer/worlds", AshA2ui.Test.WorldsLive)
      live("/live-renderer/world-fork", AshA2ui.Test.WorldForkLive)
      live("/live-renderer/world-fork-unread", AshA2ui.Test.WorldForkUnreadLive)
      live("/live-renderer/worlds-page", AshA2ui.Test.WorldsPageLive)
      live("/live-renderer/worlds-unread", AshA2ui.Test.WorldsUnreadLive)

      # The actor picker, reachable both ways hosts wire it: standalone
      # (its own live_session — links from surfaces reload the document)
      # and in-session (a shared live_session carrying
      # `on_mount AshA2ui.Actor`, so in-app navigation renders it without
      # a document reload).
      live("/acting-as", AshA2ui.ActorPickerLive)

      live_session :a2ui_shared, on_mount: AshA2ui.Actor do
        live("/acting-as/shared", AshA2ui.ActorPickerLive)
      end

      # The presence surface fixture (AshA2ui.Presence + PresenceBar).
      live("/presence", AshA2ui.Test.PresenceLive)

      # The surface composer (AshA2ui.Web.ComposerLive), configured with one
      # standalone UI module fixture and one on-resource surface.
      live("/composer", AshA2ui.Test.ComposerLive)

      # The same composer with a host-NAMED allowlist map (the escape hatch
      # for colliding resource short names).
      live("/composer/named", AshA2ui.Test.ComposerNamedAllowlistLive)

      # A master/detail surface whose related tables read other resources.
      live("/composer/related", AshA2ui.Test.ComposerRelatedLive)
    end
  end

  defmodule AshA2ui.Test.Endpoint do
    @moduledoc false

    use Phoenix.Endpoint, otp_app: :ash_a2ui

    @session_options [
      store: :cookie,
      key: "_ash_a2ui_test",
      signing_salt: "aaaaaaaaaaaaaaaa",
      same_site: "Lax"
    ]

    socket("/live", Phoenix.LiveView.Socket,
      websocket: [connect_info: [session: @session_options]]
    )

    plug(Plug.Session, @session_options)
    plug(AshA2ui.Test.Router)
  end
end
