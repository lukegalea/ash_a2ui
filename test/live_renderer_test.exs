# The whole file is Phoenix-only: under NO_PHOENIX the LiveRenderer, the test
# endpoint and the fixture LiveViews (test/support/live_renderer_live_views.ex)
# don't exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.LiveRendererTest do
    # async: false — the stub listener lives in global app env and the tests
    # share the app-wide test endpoint/PubSub.
    use ExUnit.Case, async: false

    import ExUnit.CaptureLog
    import Phoenix.Component, only: [sigil_H: 2]
    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias Ash.DataLayer.Ets
    alias AshA2ui.Test.CountedTask
    alias AshA2ui.Test.Links.NotesUI
    alias AshA2ui.Test.LiveRendererFixtures, as: Fixtures
    alias AshA2ui.Test.{Messages, MinimalUI, SchemaHelper, Surface}
    alias Plug.Conn.Query

    @endpoint AshA2ui.Test.Endpoint

    setup do
      Application.put_env(:ash_a2ui, :live_renderer_test_listener, self())

      on_exit(fn ->
        Application.delete_env(:ash_a2ui, :live_renderer_test_listener)
      end)

      [conn: Plug.Test.init_test_session(build_conn(), %{})]
    end

    describe "mount" do
      test "connected mount pushes schema-valid a2ui:messages", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        # The bootstrap now lands via the mount's async task — allow it
        # a generous window on slow CI.
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)
        assert [%{"createSurface" => %{"components" => [_ | _], "dataModel" => _}}] = messages
      end

      test "static render outputs the hook container without building the surface", %{conn: conn} do
        conn = get(conn, "/live-renderer/stubbed")
        html = html_response(conn, 200)

        assert html =~ ~s(id="ash-a2ui-surface")
        assert html =~ ~s(phx-hook="AshA2ui")
        assert html =~ ~s(phx-update="ignore")

        # surface_fn must not run on the static (disconnected) render
        refute_receive {:surface_fn, _, _}, 100
      end

      test "actor_fn and tenant_fn results are passed to surface_fn", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/stubbed")

        assert_receive {:surface_fn, MinimalUI, opts}
        assert opts[:actor] == :stub_actor
        assert opts[:tenant] == :stub_tenant
      end

      test "a LiveView that cannot navigate builds without link Buttons", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/stubbed")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        refute Keyword.has_key?(opts, :link_buttons)
      end

      test "an :open_surface callback turns basic-catalog link Buttons on", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/open-surface-callback")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        assert opts[:link_buttons] == true
      end

      test "assigns ui/actor/tenant on the socket for introspection", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        assigns = :sys.get_state(view.pid).socket.assigns
        assert assigns.ash_a2ui_ui == MinimalUI
        assert assigns.ash_a2ui_actor == :stub_actor
        assert assigns.ash_a2ui_tenant == :stub_tenant
      end
    end

    describe "a page with no Spark ui module" do
      test "mounts and pushes its surface without a :ui", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/static")

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)
        assert_receive {:surface_fn, nil, _opts}

        assert :sys.get_state(view.pid).socket.assigns.ash_a2ui_ui == nil
      end

      test "a :ui that is not a Spark module is passed through untouched", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/static-string")

        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)
        assert_receive {:surface_fn, "guide", _opts}

        # A browser-side error (a message it could not apply) is only logged.
        log =
          capture_log(fn ->
            render_hook(view, "a2ui:message", %{
              "version" => "1.0",
              "error" => %{
                "code" => "VALIDATION_FAILED",
                "surfaceId" => "guide",
                "path" => "/version",
                "message" => "version: expected \"1.0\""
              }
            })
          end)

        assert log =~ "VALIDATION_FAILED"

        # The message is applied by a task whose result lands after
        # `render_hook/3` returns: wait for it, rather than racing it.
        ref = Process.monitor(view.pid)
        refute_receive {:DOWN, ^ref, :process, _pid, _reason}, 500
      end

      test "without :ui or :surface_fn the renderer refuses to build" do
        assert_raise KeyError, fn -> AshA2ui.LiveRenderer.build_config(actor_fn: & &1) end
      end
    end

    describe "localization options" do
      test "locale_fn and the translator reach the build and every action", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/localized")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        assert opts[:locale] == "pseudo"
        assert opts[:gettext_fn] == {AshA2ui.Test.PseudoLocale, :translate}

        envelope = Fixtures.action_envelope()
        render_hook(view, "a2ui:message", envelope)

        assert_receive {:action_fn, MinimalUI, ^envelope, opts}
        assert opts[:locale] == "pseudo"
        assert opts[:gettext_fn] == {AshA2ui.Test.PseudoLocale, :translate}
      end

      test "without them no localization option is passed", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/stubbed")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        refute Enum.any?(AshA2ui.L10n.option_keys(), &Keyword.has_key?(opts, &1))
      end
    end

    describe "the tab's title" do
      test "is the surface's heading", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        title = :sys.get_state(view.pid).socket.assigns.page_title
        assert title == AshA2ui.Experience.surface_title(MinimalUI, [])
        assert title =~ "Minimal"
      end

      test "is in the reader's language", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/localized")

        title = :sys.get_state(view.pid).socket.assigns.page_title

        assert title ==
                 AshA2ui.Experience.surface_title(MinimalUI,
                   locale: "pseudo",
                   gettext_fn: {AshA2ui.Test.PseudoLocale, :translate}
                 )

        refute title == AshA2ui.Experience.surface_title(MinimalUI, [])
      end

      test "is the host's own when it gave one", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/titled")

        assert :sys.get_state(view.pid).socket.assigns.page_title == "The host's own title"
      end

      test "is left alone for a :ui that is no module of the DSL", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/static")

        refute Map.has_key?(:sys.get_state(view.pid).socket.assigns, :page_title)
      end
    end

    describe "the host page's values (page_fn)" do
      test "reach the build, and a change once built is pushed to /page", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/page-values")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        assert opts[:page] == %{"at" => "mount"}

        assert_push_event(view, "a2ui:messages", %{messages: [%{"createSurface" => _} | _]})

        # The values changed while the build ran (handle_params saw the
        # address): its landing pushes them.
        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"updateDataModel" => %{"path" => "/page", "value" => first}}]
        })

        assert first == %{"at" => "http://www.example.com/live-renderer/page-values"}

        render_patch(view, "/live-renderer/page-values?q=late")

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"updateDataModel" => %{"path" => "/page", "value" => value}}]
        })

        assert value == %{"at" => "http://www.example.com/live-renderer/page-values?q=late"}
      end
    end

    describe "a flow's steps follow the host page's values" do
      test "a change of /page re-sends /flow with it", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/flow-values")

        assert_receive {:surface_fn, AshA2ui.Test.DossierFlowUI, _opts}, 1_000
        assert_push_event(view, "a2ui:messages", %{messages: [%{"createSurface" => _} | _]})

        render_patch(view, "/live-renderer/flow-values?from=q-17")

        assert_push_event(view, "a2ui:messages", %{
          messages: [
            %{"updateDataModel" => %{"path" => "/page", "value" => %{"from_source" => "q-17"}}},
            %{"updateDataModel" => %{"path" => "/flow", "value" => %{"steps" => steps}}}
          ]
        })

        assert Enum.map(steps, &{&1["name"], &1["state"]}) == [
                 {"template", "done"},
                 {"source", "skipped"},
                 {"details", "current"},
                 {"send", "todo"}
               ]
      end
    end

    describe "a preview (AshA2ui.Effects) that takes long" do
      defp asks(view) do
        ask = Fixtures.action_envelope("act_effects", %{"of" => "invoke"})
        render_hook(view, "a2ui:message", ask)
        assert_receive {:preview, reader}, 1_000
        {ask["callAgentFunction"]["functionCallId"], reader}
      end

      defp answer(call, value),
        do: AshA2ui.Encoder.agent_function_response(call, {:ok, value})

      setup %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        assert_push_event(view, "a2ui:messages", %{messages: [%{"createSurface" => _}]}, 1_000)
        %{view: view}
      end

      test "does not hold up the act, and is pushed when it comes", %{view: view} do
        {call, reader} = asks(view)

        act = Fixtures.action_envelope()
        render_hook(view, "a2ui:message", act)
        assert_receive {:action_fn, MinimalUI, ^act, _opts}
        assert_push_event(view, "a2ui:messages", %{messages: [_records, _feedback]})

        send(reader, {:answer, [answer(call, "late")]})

        assert_push_event(view, "a2ui:messages", %{
          messages: [
            %{"agentFunctionResponse" => %{"functionCallId" => ^call, "value" => "late"}}
          ]
        })
      end

      test "ends when another is asked for, and when it fails", %{view: view} do
        {first, reader} = asks(view)
        ref = Process.monitor(reader)
        {second, other} = asks(view)

        assert_receive {:DOWN, ^ref, :process, ^reader, _reason}, 1_000
        send(other, :fail)

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"agentFunctionResponse" => %{"functionCallId" => ^second, "error" => _}}]
        })

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"agentFunctionResponse" => %{"functionCallId" => ^first, "error" => _}}]
        })

        assert render(view) =~ "ash-a2ui-surface"
      end
    end

    describe "a2ui:message round-trip" do
      test "routes the envelope through action_fn and pushes the ok messages", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        envelope = Fixtures.action_envelope()
        SchemaHelper.assert_valid_renderer_message(envelope)

        render_hook(view, "a2ui:message", envelope)

        assert_receive {:action_fn, MinimalUI, ^envelope, opts}
        assert opts[:actor] == :stub_actor
        assert opts[:tenant] == :stub_tenant

        assert_push_event(view, "a2ui:messages", %{
          messages:
            [
              _,
              %{
                "updateDataModel" => %{
                  "path" => "/ui/feedback",
                  "value" => %{"message" => "saved"}
                }
              }
            ] = messages
        })

        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)
      end

      test "a transport's _-prefixed keys are dropped before action_fn sees the message",
           %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        envelope = Fixtures.action_envelope()

        render_hook(
          view,
          "a2ui:message",
          Map.put(
            envelope,
            "_traceparent",
            "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
          )
        )

        assert_receive {:action_fn, MinimalUI, ^envelope, _opts}
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]})
      end

      test "an error tuple from action_fn also pushes its messages", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        envelope = Fixtures.action_envelope("invoke", %{"fail" => true})

        render_hook(view, "a2ui:message", envelope)

        assert_receive {:action_fn, MinimalUI, ^envelope, _opts}

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"updateDataModel" => %{"path" => "/errors/name"}} | _] = messages
        })

        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)
      end
    end

    describe "renderer function calls" do
      setup %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/function-call")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        export = Fixtures.action_envelope("export", %{"export" => "fc_export"})
        render_hook(view, "a2ui:message", export)

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"callRendererFunction" => %{"functionCallId" => "fc_export"}} = call]
        })

        SchemaHelper.assert_valid_agent_message(call, catalogs: Messages.catalogs())
        [view: view]
      end

      defp pending_calls(view), do: :sys.get_state(view.pid).socket.assigns.ash_a2ui_pending_calls

      test "a pushed callRendererFunction is pending until its response settles it", %{
        view: view
      } do
        assert pending_calls(view) == %{"fc_export" => "downloadFile"}

        response = Fixtures.function_response("fc_export")
        SchemaHelper.assert_valid_renderer_message(response)
        render_hook(view, "a2ui:message", response)

        assert_receive {:on_function_response, "downloadFile",
                        %{"functionCallId" => "fc_export", "value" => nil}}

        assert pending_calls(view) == %{}
      end

      test "an error response is logged and handed to the callback", %{view: view} do
        log =
          capture_log(fn ->
            render_hook(
              view,
              "a2ui:message",
              Fixtures.function_response("fc_export", {:error, "QUOTA"})
            )

            _ = :sys.get_state(view.pid)
          end)

        assert log =~ "downloadFile"
        assert log =~ "QUOTA"
        assert_receive {:on_function_response, "downloadFile", %{"error" => %{"code" => "QUOTA"}}}
      end

      test "a duplicate response is dropped", %{view: view} do
        render_hook(view, "a2ui:message", Fixtures.function_response("fc_export"))
        assert_receive {:on_function_response, "downloadFile", _response}

        log =
          capture_log(fn ->
            render_hook(view, "a2ui:message", Fixtures.function_response("fc_export"))
            _ = :sys.get_state(view.pid)
          end)

        assert log =~ "no pending call has that id"
        refute_receive {:on_function_response, _name, _response}, 100
      end

      test "a response to an id this LiveView never sent is dropped", %{view: view} do
        capture_log(fn ->
          render_hook(view, "a2ui:message", Fixtures.function_response("fc_unknown"))
          _ = :sys.get_state(view.pid)
        end)

        refute_receive {:on_function_response, _name, _response}, 100
        assert pending_calls(view) == %{"fc_export" => "downloadFile"}
      end

      test "a malformed response settles nothing and pushes nothing", %{view: view} do
        malformed = %{
          "version" => "1.0",
          "rendererFunctionResponse" => %{"functionCallId" => "fc_export"}
        }

        capture_log(fn ->
          render_hook(view, "a2ui:message", malformed)
          _ = :sys.get_state(view.pid)
        end)

        refute_receive {:on_function_response, _name, _response}, 100
        refute_push_event(view, "a2ui:messages", %{messages: _messages}, 100)
        assert pending_calls(view) == %{"fc_export" => "downloadFile"}
      end
    end

    describe "PubSub live refresh" do
      test "a notification broadcast triggers a debounced data-model push", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/pubsub")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        notification = %Ash.Notifier.Notification{resource: AshA2ui.Test.Minimal}

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:providers",
          notification
        )

        assert_receive {:data_model_fn, MinimalUI, _opts}, 1_000

        assert_push_event(view, "a2ui:messages", %{messages: [message]}, 1_000)
        SchemaHelper.assert_valid_agent_message(message)
        assert %{"updateDataModel" => %{"path" => "/records"}} = message
      end

      test "arbitrary broadcast payloads on subscribed topics also trigger a refresh", %{
        conn: conn
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/pubsub")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:providers",
          %{topic: "ash_a2ui_test:providers", event: "create", payload: %{}}
        )

        assert_receive {:data_model_fn, MinimalUI, _opts}, 1_000
        assert_push_event(view, "a2ui:messages", %{messages: [_message]}, 1_000)
      end

      test "rapid notifications coalesce into a single refresh", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/pubsub")

        for _ <- 1..5 do
          Phoenix.PubSub.broadcast(
            AshA2ui.Test.PubSub,
            "ash_a2ui_test:providers",
            %Ash.Notifier.Notification{resource: AshA2ui.Test.Minimal}
          )
        end

        assert_receive {:data_model_fn, MinimalUI, _opts}, 1_000
        refute_receive {:data_model_fn, _, _}, 300
      end

      test "handle_info messages are ignored when pubsub is not configured", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        send(view.pid, %Ash.Notifier.Notification{resource: AshA2ui.Test.Minimal})
        send(view.pid, :unrelated)

        refute_receive {:data_model_fn, _, _}, 400
      end
    end

    describe "query_in_url: the address and the surface agree" do
      test "a patch to a different page runs the table, and the address stays", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query-url")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        # A query runs first, so the tracked state has a page to differ from.
        render_hook(
          view,
          "a2ui:message",
          Messages.call("query", "paginated", %{"query" => %{"page" => 1}},
            source: "query_apply_button"
          )
        )

        assert_push_event(view, "a2ui:messages", %{messages: _messages}, 1_000)

        render_patch(view, "/live-renderer/query-url?q[page]=2")

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        assert %{"agentFunctionResponse" => %{}} = List.last(messages)

        assert %{"updateDataModel" => %{"path" => "/query", "value" => query}} =
                 Enum.find(
                   messages,
                   &(is_map_key(&1["updateDataModel"] || %{}, "path") &&
                       match?(%{"updateDataModel" => %{"path" => "/query"}}, &1))
                 )

        assert query["page"] == 2
      end

      test "a patch whose address already matches runs nothing", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query-url")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        # The tracked state holds what the person chose: page 1.
        render_hook(
          view,
          "a2ui:message",
          Messages.call("query", "paginated", %{"query" => %{"page" => 1}},
            source: "query_apply_button"
          )
        )

        assert_push_event(view, "a2ui:messages", %{messages: _messages}, 1_000)

        render_patch(view, "/live-renderer/query-url?q[page]=1")
        refute_push_event(view, "a2ui:messages", %{messages: _}, 200)
      end

      test "a patch during the bootstrap is applied when it lands", %{conn: conn} do
        conn = Plug.Test.init_test_session(build_conn(), %{})
        {:ok, view, _html} = live(conn, "/live-renderer/query-url")

        # Patched before the bootstrap lands, the patch is remembered and run
        # when it does (or at once, when the bootstrap already beat it here):
        # either way the table ends at the address's page.
        render_patch(view, "/live-renderer/query-url?q[page]=3")

        pushes =
          [1, 2, 3, 4, 5, 6]
          |> Enum.map(fn _ -> try_push(view) end)
          |> Enum.reject(&is_nil/1)

        assert Enum.any?(pushes, fn messages ->
                 Enum.any?(messages, fn
                   %{"updateDataModel" => %{"path" => "/query", "value" => %{"page" => 3}}} ->
                     true

                   _other ->
                     false
                 end)
               end),
               "no push ran the table at the patched page"
      end

      defp try_push(view) do
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 500)
        messages
      rescue
        _exited -> nil
      end
    end

    describe "integration with real defaults" do
      test "mount with default surface_fn pushes schema-valid messages", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/defaults")

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert messages != []
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)
      end

      test "a query action round-trips through the LiveView transport", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        envelope =
          Messages.call(
            "query",
            "paginated",
            %{"query" => %{"search" => "nothing matches this"}, "page" => 1},
            source: "query_apply_button"
          )

        SchemaHelper.assert_valid_renderer_message(envelope)
        render_hook(view, "a2ui:message", envelope)

        assert_push_event(view, "a2ui:messages", %{messages: messages})
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        assert [
                 %{"updateDataModel" => %{"path" => "/records", "value" => []}},
                 %{"updateDataModel" => %{"path" => "/_empty_visible", "value" => [_on]}},
                 %{"updateDataModel" => %{"path" => "/query", "value" => query_state}},
                 %{"agentFunctionResponse" => %{"value" => %{}}}
               ] = messages

        assert %{
                 "search" => "nothing matches this",
                 "page" => 1,
                 "hasMore" => false,
                 "_pagination_visible" => []
               } = query_state
      end

      test "a quiet ashAction function call round-trips and is answered last", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        call =
          Messages.call("query", "paginated", %{"query" => %{"search" => "x"}}, id: "fc_query")

        SchemaHelper.assert_valid_renderer_message(call,
          catalogs: Messages.catalogs()
        )

        render_hook(view, "a2ui:message", call)

        assert_push_event(view, "a2ui:messages", %{messages: messages})
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        # A query is quiet: it leaves /ui/feedback alone and answers with
        # an empty value.
        assert %{"agentFunctionResponse" => %{"functionCallId" => "fc_query", "value" => %{}}} =
                 List.last(messages)

        refute Enum.any?(
                 messages,
                 &match?(%{"updateDataModel" => %{"path" => "/ui/feedback"}}, &1)
               )

        assert %{"search" => "x"} = :sys.get_state(view.pid).socket.assigns.ash_a2ui_query_state
      end

      test "a traced call (a _traceparent in the event params) round-trips with the real handler",
           %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        call =
          Messages.call("query", "paginated", %{"query" => %{"search" => "y"}}, id: "fc_traced")

        render_hook(view, "a2ui:message", Map.put(call, "_traceparent", "00-abc-def-01"))

        assert_push_event(view, "a2ui:messages", %{messages: messages})

        assert %{"agentFunctionResponse" => %{"functionCallId" => "fc_traced", "value" => %{}}} =
                 List.last(messages)

        assert %{"search" => "y"} = :sys.get_state(view.pid).socket.assigns.ash_a2ui_query_state
      end

      test "a malformed message pushes nothing", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        capture_log(fn ->
          render_hook(view, "a2ui:message", %{"version" => "v1.0", "callAgentFunction" => %{}})
          _ = :sys.get_state(view.pid)
        end)

        refute_push_event(view, "a2ui:messages", %{messages: _messages}, 100)
      end

      test "query_in_url: a query writes what was chosen to the q params, other params kept",
           %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query-url?tab=all")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call(
            "query",
            "paginated",
            %{
              "query" => %{"search" => "a", "sort" => %{"field" => "name", "dir" => "desc"}},
              "page" => 2
            },
            source: "query_apply_button"
          )
        )

        %URI{path: "/live-renderer/query-url", query: query} =
          view |> assert_patch() |> URI.parse()

        params = Query.decode(query)
        assert params["tab"] == "all"

        # Blank filters and the derived keys (pageSize, totalCount, hasMore,
        # the _-prefixed visibility keys) stay out of the address.
        assert params["q"] == %{
                 "search" => "a",
                 "sort" => %{"field" => "name", "dir" => "desc"},
                 "page" => "2"
               }
      end

      test "query_in_url: the address it writes mounts the page as it was left", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query-url")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call(
            "query",
            "paginated",
            %{"query" => %{"sort" => %{"field" => "name", "dir" => "desc"}}, "page" => 1},
            source: "query_apply_button"
          )
        )

        path = assert_patch(view)
        left = :sys.get_state(view.pid).socket.assigns.ash_a2ui_query_state

        {:ok, again, _html} = live(Plug.Test.init_test_session(build_conn(), %{}), path)
        assert_push_event(again, "a2ui:messages", %{messages: _initial}, 1_000)
        restored = :sys.get_state(again.pid).socket.assigns.ash_a2ui_query_state

        assert Map.take(restored, ~w(sort page search filters)) ==
                 Map.take(left, ~w(sort page search filters))

        assert restored["sort"] == %{"field" => "name", "dir" => "desc"}
      end

      test "query_in_url: the named-table address q[table][...] mounts the single table's state",
           %{conn: conn} do
        query_at = fn conn, address ->
          {:ok, view, _html} = live(conn, address)
          assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)
          :sys.get_state(view.pid).socket.assigns.ash_a2ui_query_state
        end

        flat = query_at.(conn, "/live-renderer/query-url?q[sort][field]=name&q[sort][dir]=desc")

        named =
          query_at.(
            Plug.Test.init_test_session(build_conn(), %{}),
            "/live-renderer/query-url?q[table][sort][field]=name&q[table][sort][dir]=desc"
          )

        # The control: the flat address really moves the state off its default.
        assert flat["sort"] == %{"field" => "name", "dir" => "desc"}
        assert named["sort"] == flat["sort"]
      end

      test "a task_wrapper wraps the tasks the renderer starts, as a function or as {module, function}",
           %{conn: conn} do
        test_pid = self()
        on_exit(fn -> Application.delete_env(:ash_a2ui, :task_wrapper) end)

        # The wrapper runs in the process that starts the task, and returns what the task runs.
        Application.put_env(:ash_a2ui, :task_wrapper, fn fun ->
          send(test_pid, {:wrapped, :function, self()})
          fn -> fun.() end
        end)

        {:ok, view, _html} = live(conn, "/live-renderer/query-url")
        assert_receive {:wrapped, :function, starter}, 1_000
        assert starter == view.pid
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        Application.put_env(:ash_a2ui, :probe_pid, test_pid)
        Application.put_env(:ash_a2ui, :task_wrapper, {AshA2ui.TaskWrapperProbe, :wrap})
        on_exit(fn -> Application.delete_env(:ash_a2ui, :probe_pid) end)

        {:ok, view, _html} =
          live(Plug.Test.init_test_session(build_conn(), %{}), "/live-renderer/query-url")

        assert_receive {:wrapped, :mfa}, 1_000
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)
      end

      test "a task_wrapper binds a write queued behind another when it is sent, not when its lane frees",
           %{conn: conn} do
        test_pid = self()
        on_exit(fn -> Application.delete_env(:ash_a2ui, :task_wrapper) end)

        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        assert_push_event(view, "a2ui:messages", %{messages: [%{"createSurface" => _}]}, 1_000)

        # Only what the wrapper is given after the mount counts.
        Application.put_env(:ash_a2ui, :task_wrapper, fn fun ->
          send(test_pid, {:bound, self()})
          fn -> fun.() end
        end)

        hold = Fixtures.action_envelope("hold", %{"hold" => true})
        render_hook(view, "a2ui:message", hold)
        assert_receive {:held, first_task}, 1_000
        assert_receive {:bound, bound_by}, 1_000
        assert bound_by == view.pid

        # The second write waits for the first one's lane. It is bound now, in the process that
        # got the event, and not by whatever message frees the lane.
        render_hook(view, "a2ui:message", Fixtures.action_envelope("hold", %{"hold" => true}))
        assert_receive {:bound, bound_by}, 1_000
        assert bound_by == view.pid
        refute_receive {:held, _second_task}, 100

        send(first_task, :release)
        assert_receive {:held, second_task}, 1_000
        send(second_task, :release)
        assert_push_event(view, "a2ui:messages", %{messages: _done}, 1_000)
      end

      test "a job queued behind another runs with its own inputs, not those of the job that freed its lane",
           %{conn: conn} do
        flush = fn flush ->
          receive do
            {:data_model_fn, _ui, _opts} -> flush.(flush)
            {:action_fn, _ui, _envelope, _opts} -> flush.(flush)
          after
            0 -> :ok
          end
        end

        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")
        assert_push_event(view, "a2ui:messages", %{messages: [%{"createSurface" => _}]}, 1_000)
        flush.(flush)

        render_hook(view, "a2ui:message", Fixtures.action_envelope("hold", %{"hold" => true}))
        assert_receive {:held, first_task}, 1_000
        flush.(flush)

        # A refresh and then a write queue behind the held write on the serial lane.
        send(view.pid, {:ash_a2ui, :refresh})
        render_hook(view, "a2ui:message", Fixtures.action_envelope("submit_form"))
        refute_receive {:action_fn, _ui, _envelope, _opts}, 100
        flush.(flush)

        send(first_task, :release)

        # The refresh reads with what a refresh reads with ...
        assert_receive {:data_model_fn, _ui, refresh_read}, 1_000
        assert Keyword.has_key?(refresh_read, :actor)
        # ... and the write runs with the call's options: the refresh's inputs
        # (`refresh_opts`, `held`, `cells`, `surfaces`) are not its own.
        assert_receive {:action_fn, _ui, _envelope, write_opts}, 1_000
        assert Keyword.has_key?(write_opts, :actor)
        refute Keyword.has_key?(write_opts, :refresh_opts)
        refute Keyword.has_key?(write_opts, :surfaces)
      end

      test "query_in_url: a query that leaves the state as it was, or fails, writes nothing",
           %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query-url")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        call = fn query ->
          Messages.call("query", "paginated", %{"query" => query, "page" => 1},
            source: "query_apply_button"
          )
        end

        render_hook(view, "a2ui:message", call.(%{"search" => "a"}))
        assert_patch(view)

        render_hook(view, "a2ui:message", call.(%{"search" => "a"}))
        assert_raise ArgumentError, ~r/to patch, but got none/, fn -> assert_patch(view, 200) end

        render_hook(view, "a2ui:message", call.(%{"search" => 7}))
        assert_raise ArgumentError, ~r/to patch, but got none/, fn -> assert_patch(view, 200) end
      end

      test "without query_in_url a query leaves the address alone", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/query")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call("query", "paginated", %{"query" => %{"search" => "a"}, "page" => 1},
            source: "query_apply_button"
          )
        )

        assert_push_event(view, "a2ui:messages", %{messages: _messages})
        assert_raise ArgumentError, ~r/to patch, but got none/, fn -> assert_patch(view, 200) end
      end

      test "a PubSub refresh re-runs the client's last query state, not the defaults", %{
        conn: conn
      } do
        # Shared ETS (the refresh reads in a task): the table starts empty.
        Ets.stop(AshA2ui.Test.PageItem)
        on_exit(fn -> Ets.stop(AshA2ui.Test.PageItem) end)

        {:ok, view, _html} = live(conn, "/live-renderer/query-pubsub")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        for name <- ["needle", "hay"] do
          values = %{"values" => %{"name" => name}}
          render_hook(view, "a2ui:message", Messages.call("submit_form", "paginated", values))
          assert_push_event(view, "a2ui:messages", %{messages: _saved})
        end

        envelope =
          Messages.call("query", "paginated", %{"query" => %{"search" => "needle"}, "page" => 1},
            source: "query_apply_button"
          )

        render_hook(view, "a2ui:message", envelope)

        assert_push_event(view, "a2ui:messages", %{
          messages: [_records, _empty_state, _query, _response]
        })

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:paginated",
          %Ash.Notifier.Notification{resource: AshA2ui.Test.PageItem}
        )

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:paginated",
          %Ash.Notifier.Notification{resource: AshA2ui.Test.PageItem}
        )

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

        # The rows are what the last query found, so the refresh writes none
        # of them again. Without query-state tracking it would rebuild with
        # the declared defaults, find every record, and write the whole array.
        records_writes =
          for %{"updateDataModel" => %{"path" => path}} <- messages,
              String.starts_with?(path, "/records"),
              do: path

        assert records_writes == []

        # What the person typed is not the refresh's to write.
        written = Surface.written(messages)
        refute is_map_key(written["query"] || %{}, "search")
      end

      test "a PubSub refresh re-runs the client's last context state, not unselected", %{
        conn: conn
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/context-pubsub")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        envelope =
          Messages.call(
            "context_select",
            Fixtures.surface_id(),
            %{"context" => "owner", "value" => "o-1", "contexts" => %{}},
            source: "context_owner_option_button"
          )

        SchemaHelper.assert_valid_renderer_message(envelope)
        render_hook(view, "a2ui:message", envelope)

        # The stub's follow-up rewrites /context; the LiveRenderer must
        # track it and hand it to the next refresh as :context_state.
        assert_push_event(view, "a2ui:messages", %{messages: [_context_update]})

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:appointments",
          %Ash.Notifier.Notification{resource: AshA2ui.Test.Minimal}
        )

        assert_receive {:data_model_fn, MinimalUI, opts}, 1_000

        assert opts[:context_state] == %{
                 "owner" => %{"search" => "", "value" => "o-1", "label" => "Ada"}
               }
      end

      test "a PubSub refresh leaves the form a person has open, on every surface", %{conn: conn} do
        alias AshA2ui.Test.Desk.Item
        on_exit(fn -> Ets.stop(Item) end)
        item = Ash.create!(Item, %{title: "Alpha"}, authorize?: false)

        {:ok, view, _html} = live(conn, "/live-renderer/desk")
        for _surface <- 1..2, do: assert_push_event(view, "a2ui:messages", %{}, 1_000)

        for surface <- ["desk", "desk_steps"] do
          edit = Messages.call("start_edit", surface, %{"recordId" => item.id})
          render_hook(view, "a2ui:message", edit)
          assert_push_event(view, "a2ui:messages", %{messages: opened})
          assert Surface.written(opened)["form"]["title"] == "Alpha"
        end

        Ash.update!(item, %{title: "Omega"}, authorize?: false)
        Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "desk", :changed)
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        for surface <- ["desk", "desk_steps"] do
          assert [
                   %{"path" => "/records/0", "value" => %{"title" => "Omega"}}
                 ] =
                   for(
                     %{"updateDataModel" => %{"path" => path} = update} <- messages,
                     update["surfaceId"] == surface and String.starts_with?(path, "/records"),
                     do: update
                   )

          written =
            messages
            |> Enum.filter(&(&1["updateDataModel"]["surfaceId"] == surface))
            |> Surface.written()

          refute is_map_key(written, "form")

          assert written["ui"] == %{
                   "panel" => %{"latest" => %{"form" => %{"title" => "Omega"}, "select" => %{}}}
                 }
        end

        # The record goes: the form on it closes, and the page says why.
        Ash.destroy!(item, authorize?: false)
        Phoenix.PubSub.broadcast(AshA2ui.Test.PubSub, "desk", :changed)
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert Surface.written(messages)["ui"]["panel"]["visible"] == []
      end

      test "a board's cell topics re-read the cells a change left and entered", %{conn: conn} do
        Ets.stop(CountedTask)
        on_exit(fn -> Ets.stop(CountedTask) end)

        [task, other] =
          for name <- ["first", "second"] do
            Ash.create!(CountedTask, %{name: name, owner_id: "ada"},
              tenant: "north",
              authorize?: false
            )
          end

        {:ok, view, _html} = live(conn, "/live-renderer/board-cells")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        # The resource's own notifier: the old cell's topic and the new one's,
        # coalesced into one push.
        Ash.update!(task, %{}, action: :start, tenant: "north", actor: %{id: "ada"})
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        written =
          for %{"updateDataModel" => %{"path" => path, "value" => value}} <- messages,
              into: %{},
              do: {path, value}

        assert for("/records/" <> cell <- Map.keys(written), do: cell) ==
                 ["board_doing__planner", "board_todo__planner"]

        assert [%{"name" => "first"}] = written["/records/board_doing__planner"]
        assert written["/_lane_total_board_todo"] == "1"
        assert written["/_swimlane_total_board__planner"] == "2"

        # A message on a topic of the whole surface still refreshes it all,
        # also when a cell's message came first.
        Ash.update!(other, %{}, action: :start, tenant: "north", actor: %{id: "ada"})
        @endpoint.broadcast("counted:all", "changed", %{})

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert Surface.written(messages)["_lane_total_board_doing"] == "2"
      end

      test "a cell's refresh keeps the reader's query on that cell", %{conn: conn} do
        Ets.stop(CountedTask)
        on_exit(fn -> Ets.stop(CountedTask) end)

        for name <- ["first", "second"] do
          Ash.create!(CountedTask, %{name: name, owner_id: "ada"},
            tenant: "north",
            authorize?: false
          )
        end

        {:ok, view, _html} = live(conn, "/live-renderer/board-cells")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call("query", "counted_tasks", %{
            "component" => "board_todo__planner",
            "query" => %{"search" => "second"}
          })
        )

        assert_push_event(view, "a2ui:messages", %{messages: _queried}, 1_000)
        @endpoint.broadcast("counted:todo:planner", "changed", %{})
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

        assert [[%{"name" => "second"}]] =
                 for(
                   %{"updateDataModel" => %{"path" => "/records/board_todo__planner"} = update} <-
                     messages,
                   do: update["value"]
                 )
      end

      test "a PubSub refresh on a multi-table surface writes only the table whose rows changed",
           %{
             conn: conn
           } do
        # Shared ETS (the refresh reads in a task): the table starts empty.
        Ets.stop(AshA2ui.Test.PageReviewItem)
        on_exit(fn -> Ets.stop(AshA2ui.Test.PageReviewItem) end)

        item = Ash.create!(AshA2ui.Test.PageReviewItem, %{name: "Solo"}, authorize?: false)

        {:ok, view, _html} = live(conn, "/live-renderer/multi-table")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        Ash.update!(item, %{name: "Solo II"}, authorize?: false)

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:review",
          %Ash.Notifier.Notification{resource: AshA2ui.Test.PageReviewItem}
        )

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        tables =
          for %{"updateDataModel" => %{"path" => "/records/" <> rest}} <- messages,
              do: rest |> String.split("/") |> hd()

        assert tables == ["new_items"]
      end
    end

    describe "deep links and reference links" do
      setup do
        alias AshA2ui.Test.Links.{Note, Participant, Person}

        for resource <- [Participant, Note, Person] do
          resource
          |> Ash.read!(authorize?: false)
          |> Enum.each(&Ash.destroy!(&1, authorize?: false))
        end

        ada = Ash.create!(Person, %{name: "Ada"}, authorize?: false)
        hidden = Ash.create!(Person, %{name: "Hidden", visible: false}, authorize?: false)

        %{ada: ada, hidden: hidden}
      end

      test "URL ctx/q params seed the bootstrap — ctx validated through authorized reads", %{
        conn: conn,
        ada: ada
      } do
        {:ok, _view, _html} =
          live(conn, "/live-renderer/deep-link?ctx[person]=#{ada.id}&q[page]=2")

        assert_receive {:surface_fn, AshA2ui.Test.Links.NotesUI, opts}, 1_000
        assert %{"person" => %{"value" => value, "label" => "Ada"}} = opts[:context_state]
        assert value == ada.id
        assert opts[:query_state] == %{"page" => 2}
        # an :open_surface_url template: link Buttons can navigate
        assert opts[:link_buttons] == true
      end

      test "unreadable deep-linked ids are dropped", %{conn: conn, hidden: hidden} do
        {:ok, _view, _html} = live(conn, "/live-renderer/deep-link?ctx[person]=#{hidden.id}")

        assert_receive {:surface_fn, AshA2ui.Test.Links.NotesUI, opts}, 1_000
        assert opts[:context_state]["person"]["value"] == ""
      end

      test "without URL state the bootstrap opts are unchanged", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/stubbed")

        assert_receive {:surface_fn, MinimalUI, opts}, 1_000
        refute Keyword.has_key?(opts, :context_state)
        refute Keyword.has_key?(opts, :query_state)
      end

      test "deep_link: a context change push_patches the ctx params", %{conn: conn, ada: ada} do
        {:ok, view, _html} = live(conn, "/live-renderer/deep-link?tab=notes")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call("context_select", "notes", %{"context" => "person", "value" => ada.id},
            source: "row_select"
          )
        )

        path = assert_patch(view)
        %URI{path: "/live-renderer/deep-link", query: query} = URI.parse(path)
        params = Query.decode(query)
        assert params["ctx"] == %{"person" => ada.id}
        # other params survive
        assert params["tab"] == "notes"
      end

      test "document panes: ?document=shown opens the pane on the bootstrap", %{conn: conn} do
        {:ok, _view, _html} = live(conn, "/live-renderer/document-pane?document=shown&tab=x")

        assert_receive {:surface_fn, AshA2ui.Test.VisitDocumentUI, opts}, 1_000
        assert opts[:document_state] == %{"referral" => true}
      end

      test "document panes: any other value, or none, is the default", %{conn: conn} do
        for path <- ["/live-renderer/document-pane", "/live-renderer/document-pane?document=1"] do
          {:ok, _view, _html} = live(conn, path)
          assert_receive {:surface_fn, AshA2ui.Test.VisitDocumentUI, opts}, 1_000
          refute Keyword.has_key?(opts, :document_state), path
        end
      end

      test "document panes: the switch keeps the address, other params kept", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/document-pane?tab=notes")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call("document_pane", "visit_document", %{
            "pane" => "referral",
            "shown" => true
          })
        )

        assert_push_event(view, "a2ui:messages", %{messages: shown})

        assert Enum.any?(
                 shown,
                 &match?(
                   %{
                     "updateDataModel" => %{
                       "path" => "/ui/documents/referral/shown",
                       "value" => true
                     }
                   },
                   &1
                 )
               )

        assert assert_patch(view) == "/live-renderer/document-pane?document=shown&tab=notes"

        render_hook(
          view,
          "a2ui:message",
          Messages.call("document_pane", "visit_document", %{
            "pane" => "referral",
            "shown" => false
          })
        )

        assert assert_patch(view) == "/live-renderer/document-pane?tab=notes"
      end

      test "document panes: back/forward shows or hides the pane again", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/document-pane")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_patch(view, "/live-renderer/document-pane?document=shown")

        assert_push_event(view, "a2ui:messages", %{
          messages: [
            %{"updateDataModel" => %{"path" => "/ui/documents/referral/shown", "value" => true}}
          ]
        })

        render_patch(view, "/live-renderer/document-pane")

        assert_push_event(view, "a2ui:messages", %{
          messages: [
            %{"updateDataModel" => %{"path" => "/ui/documents/referral/shown", "value" => false}}
          ]
        })
      end

      test "document panes: a refresh keeps an open pane open", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/document-pane?document=shown")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        send(view.pid, :anything_changed)
        assert_receive {:data_model_fn, AshA2ui.Test.VisitDocumentUI, opts}, 1_000
        assert opts[:document_state] == %{"referral" => true}
      end

      test "document panes: the page is told a pane is shown only with a document to draw", %{
        conn: conn
      } do
        # With a document: the address and the drawn pane agree.
        {:ok, view, _html} = live(conn, "/live-renderer/document-pane?document=shown")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)
        assert document_assigns(view) == {%{"referral" => true}, %{"referral" => true}}

        # Closed by the switch: both follow the person.
        hide = %{"pane" => "referral", "shown" => false}
        render_hook(view, "a2ui:message", Messages.call("document_pane", "visit_document", hide))
        # The action runs on the scheduler's serial lane (ADR 0058).
        assert eventually(fn -> document_assigns(view) == {%{}, %{}} end)

        # Without one (an old or shared link to a record with no document):
        # the address holds the pane open, but nothing is drawn.
        Application.put_env(:ash_a2ui, :live_renderer_test_document, nil)
        on_exit(fn -> Application.delete_env(:ash_a2ui, :live_renderer_test_document) end)

        {:ok, view, _html} = live(conn, "/live-renderer/document-pane?document=shown")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)
        assert document_assigns(view) == {%{"referral" => true}, %{}}

        # Back/forward keeps it undrawn.
        render_patch(view, "/live-renderer/document-pane")
        render_patch(view, "/live-renderer/document-pane?document=shown")
        assert document_assigns(view) == {%{"referral" => true}, %{}}
      end

      test "document panes: a refresh that brings a document draws the open pane", %{conn: conn} do
        Application.put_env(:ash_a2ui, :live_renderer_test_document, nil)
        on_exit(fn -> Application.delete_env(:ash_a2ui, :live_renderer_test_document) end)

        {:ok, view, _html} = live(conn, "/live-renderer/document-pane?document=shown")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)
        assert document_assigns(view) == {%{"referral" => true}, %{}}

        Application.put_env(:ash_a2ui, :live_renderer_test_document, %{
          "src" => "/referrals/1/file",
          "fileName" => "referral.pdf",
          "regions" => []
        })

        send(view.pid, :anything_changed)
        assert_receive {:data_model_fn, AshA2ui.Test.VisitDocumentUI, _opts}, 1_000

        # The refresh runs in a task (ADR 0058): its delivery lands after the read.
        assert eventually(fn ->
                 document_assigns(view) == {%{"referral" => true}, %{"referral" => true}}
               end)
      end

      defp eventually(fun, tries \\ 100) do
        cond do
          fun.() -> true
          tries == 0 -> false
          true -> Process.sleep(20) && eventually(fun, tries - 1)
        end
      end

      # What the address holds open, and what is drawn.
      defp document_assigns(view) do
        assigns = :sys.get_state(view.pid).socket.assigns
        {assigns.ash_a2ui_document_state, assigns.ash_a2ui_document_shown}
      end

      test "deep_link: back/forward to other ctx params re-applies them", %{
        conn: conn,
        ada: ada
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/deep-link")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_patch(view, "/live-renderer/deep-link?ctx[person]=#{ada.id}")

        assert_receive {:data_model_fn, AshA2ui.Test.Links.NotesUI, opts}, 1_000
        assert opts[:context_state]["person"]["value"] == ada.id
        assert_push_event(view, "a2ui:messages", %{messages: [_data_model]})
      end

      test "a deep-linked mount renders the related tables' rows as the library does",
           %{conn: conn, ada: ada} do
        alias AshA2ui.Test.Links.{Note, Participant}

        kickoff = Ash.create!(Note, %{title: "Kickoff", person_id: ada.id}, authorize?: false)
        Ash.create!(Participant, %{note_id: kickoff.id, person_id: ada.id}, authorize?: false)

        {:ok, view, _html} = live(conn, "/live-renderer/people-deep-link?ctx[person]=#{ada.id}")
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Enum.each(messages, &SchemaHelper.assert_valid_agent_message/1)

        pushed = Surface.data_model(messages)["records"]

        state = AshA2ui.Info.context_state_for(AshA2ui.Test.Links.PeopleUI, %{"person" => ada.id})

        built =
          AshA2ui.Test.Links.PeopleUI
          |> AshA2ui.Info.build_surface(context_state: state)
          |> Surface.data_model()

        assert pushed == built["records"]
        assert [%{"status" => "Open"}] = pushed["their_notes"]

        assert [%{"_links" => %{"note_title" => %{"surface" => "note"}}}] =
                 pushed["participations"]
      end

      test "a basic-catalog link Button's open_surface action navigates once accepted",
           %{conn: conn, ada: ada} do
        alias AshA2ui.Test.Links.{Note, Participant}

        kickoff = Ash.create!(Note, %{title: "Kickoff", person_id: ada.id}, authorize?: false)
        Ash.create!(Participant, %{note_id: kickoff.id, person_id: ada.id}, authorize?: false)

        {:ok, view, _html} = live(conn, "/live-renderer/people-deep-link")
        assert_push_event(view, "a2ui:messages", %{messages: initial}, 1_000)

        # the real build got link_buttons: true from the URL template
        assert Enum.any?(initial, fn message ->
                 message
                 |> get_in(["createSurface", "components"])
                 |> List.wrap()
                 |> Enum.any?(&(&1["id"] == "table_cell_participations_note_title_value_link"))
               end)

        render_hook(
          view,
          "a2ui:message",
          Messages.call(
            "open_surface",
            "people",
            %{
              "field" => "note_title",
              "surface" => "note",
              "recordId" => kickoff.id
            },
            source: "table_cell_participations_note_title_value_link"
          )
        )

        assert_redirect(view, "/app/r/note/#{kickoff.id}")
      end

      test "an ashAction open_surface call navigates once accepted", %{conn: conn, ada: ada} do
        alias AshA2ui.Test.Links.{Note, Participant}

        kickoff = Ash.create!(Note, %{title: "Kickoff", person_id: ada.id}, authorize?: false)
        Ash.create!(Participant, %{note_id: kickoff.id, person_id: ada.id}, authorize?: false)

        {:ok, view, _html} = live(conn, "/live-renderer/people-deep-link")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        call =
          Messages.call("open_surface", "people", %{
            "field" => "note_title",
            "surface" => "note",
            "recordId" => kickoff.id
          })

        render_hook(view, "a2ui:message", call)

        assert_redirect(view, "/app/r/note/#{kickoff.id}")
      end

      test "a rejected open_surface action pushes its error and stays put", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/people-deep-link")
        assert_push_event(view, "a2ui:messages", %{messages: _initial}, 1_000)

        render_hook(
          view,
          "a2ui:message",
          Messages.call(
            "open_surface",
            "people",
            %{"field" => "note_title", "surface" => "admin", "recordId" => "x"},
            source: "forged"
          )
        )

        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

        assert Enum.any?(
                 messages,
                 &match?(
                   %{
                     "updateDataModel" => %{
                       "path" => "/ui/feedback",
                       "value" => %{"kind" => "error"}
                     }
                   },
                   &1
                 )
               )

        refute_redirected(view)
      end

      test "a2ui:open_surface navigates to the open_surface_url template", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/deep-link")

        render_hook(view, "a2ui:open_surface", %{"surface" => "person", "recordId" => "a b"})

        assert_redirect(view, "/app/r/person/a%20b")
      end

      test "a2ui:open_surface carries a query map onto the target", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/deep-link")

        render_hook(view, "a2ui:open_surface", %{
          "surface" => "person",
          "recordId" => "p1",
          "query" => %{"ctx" => %{"note" => "n1"}}
        })

        {path, _flash} = assert_redirect(view)

        assert path ==
                 "/app/r/person/p1?" <> Query.encode(%{"ctx" => %{"note" => "n1"}})
      end

      test "an open_surface callback replaces the default navigation", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/open-surface-callback")

        render_hook(view, "a2ui:open_surface", %{"surface" => "person", "recordId" => "p1"})

        assert_receive {:open_surface, %{"surface" => "person", "recordId" => "p1"}}, 1_000
      end

      test "without a URL template or callback the request is acknowledged and ignored", %{
        conn: conn
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        assert render_hook(view, "a2ui:open_surface", %{"surface" => "person"}) =~
                 "ash-a2ui-surface"
      end
    end

    describe "an editable document's submit result (:on_document_submit)" do
      defp agreement_draft do
        [%{"createSurface" => surface}] =
          AshA2ui.Info.build_surface(AshA2ui.Test.AgreementDocumentUI,
            catalog: :admin_v1,
            authorize?: false
          )

        surface["dataModel"]["ui"]["document"]["agreement"]
      end

      defp submit(view, draft) do
        render_hook(
          view,
          "a2ui:message",
          Messages.call("document_submit", "agreement_document", %{
            "document" => "agreement",
            "draft" => draft
          })
        )
      end

      test "a successful submit hands the host its result, and the host opens it", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/document-submit")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

        # The submit runs in a task (ADR 0058): the redirect lands after the hook returns.
        submit(view, agreement_draft())
        {"/agreements/" <> id, _flash} = assert_redirect(view)

        assert_receive {:document_submitted, %{"id" => ^id}, "agreement"}
      end

      test "a refused submit never calls it", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/document-submit")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

        draft =
          put_in(agreement_draft(), ["values", "client"], %{
            "text" => "Refused",
            "state" => "typed"
          })

        assert submit(view, draft) =~ "ash-a2ui-surface"
        refute_receive {:document_submitted, _result, _document}, 100
      end
    end

    describe "inputs the host supplies (:inputs_fn)" do
      test "the form's action gets them on the server, over what the client sends", %{
        conn: conn
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/host-inputs")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

        title = "Receipt #{System.unique_integer([:positive])}"

        render_hook(
          view,
          "a2ui:message",
          Messages.call("submit_form", "receipt", %{
            "values" => %{"title" => title, "channel" => "forged"}
          })
        )

        assert_receive {:receipt_channel, "live-page"}
        assert_push_event(view, "a2ui:messages", %{messages: messages})
        assert Messages.feedback(messages)["kind"] == "success"
      end
    end

    describe "a form's submit result (:on_form_submit)" do
      defp signup(view, name) do
        render_hook(
          view,
          "a2ui:message",
          Messages.call("submit_form", "signup", %{"values" => %{"name" => name}})
        )
      end

      test "a successful submit hands the host the record its action returned", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/form-submit")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

        signup(view, "Ada")

        assert_receive {:form_submitted, %AshA2ui.Test.Signup{name: "Ada"} = record, :register}
        assert record.__metadata__[:outcome] == :existing

        assert_push_event(view, "a2ui:messages", %{messages: messages})
        assert Messages.feedback(messages)["message"] == "Already registered."
      end

      test "a refused submit never calls it", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/form-submit")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)

        signup(view, "")
        refute_receive {:form_submitted, _record, _action}, 100
      end
    end

    describe "file uploads" do
      defp packet_submit(view, sends) do
        message =
          Messages.call("submit_form", "packet", %{
            "values" => %{
              "title" => "Packet #{System.unique_integer([:positive])}",
              "attachments" => [%{"id" => "f1", "name" => "forged.pdf"}]
            }
          })

        render_hook(view, "a2ui:message", Map.put(message, "_uploads", sends))
      end

      defp mounted_packet(conn) do
        {:ok, view, html} = live(conn, "/live-renderer/packet")
        assert_push_event(view, "a2ui:messages", %{messages: [_ | _]}, 1_000)
        {view, html}
      end

      defp pushed_outcome(view) do
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        Messages.response(messages)
      end

      defp pushed_messages(view) do
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        messages
      end

      test "allows each upload field and draws its hidden input", %{conn: conn} do
        {view, html} = mounted_packet(conn)

        assert html =~ ~s(id="ash-a2ui-uploads")
        assert html =~ ~s(phx-change="a2ui:uploads")

        assert has_element?(
                 view,
                 ~s(#ash-a2ui-uploads input[type="file"][name="attachments"][multiple])
               )

        assert has_element?(view, ~s(#ash-a2ui-uploads input[type="file"][name="cover"]))

        assert has_element?(
                 view,
                 ~s(#ash-a2ui-uploads input[name="attachments"][accept=".pdf,text/plain"])
               )
      end

      test "a page without upload fields draws no upload form", %{conn: conn} do
        conn = get(conn, "/live-renderer/stubbed")
        refute html_response(conn, 200) =~ "ash-a2ui-uploads"
      end

      test "a submit sent after its files runs with them", %{conn: conn} do
        {view, _html} = mounted_packet(conn)

        input =
          file_input(view, "#ash-a2ui-uploads", :attachments, [
            %{name: "a.pdf", content: "%PDF-a", type: "application/pdf"},
            %{name: "b.txt", content: "bee", type: "text/plain"}
          ])

        assert render_upload(input, "a.pdf") =~ "ash-a2ui-uploads"
        assert render_upload(input, "b.txt") =~ "ash-a2ui-uploads"

        packet_submit(view, %{"attachments" => 2})
        assert %{"value" => %{"kind" => "success"}} = pushed_outcome(view)

        assert_receive {:packet_received, received}

        assert received == [
                 %{"name" => "a.pdf", "type" => "application/pdf", "bytes" => "%PDF-a"},
                 %{"name" => "b.txt", "type" => "text/plain", "bytes" => "bee"}
               ]
      end

      test "a submit sent before its files waits for them", %{conn: conn} do
        {view, _html} = mounted_packet(conn)

        input =
          file_input(view, "#ash-a2ui-uploads", :attachments, [
            %{name: "a.pdf", content: "%PDF-a", type: "application/pdf"}
          ])

        packet_submit(view, %{"attachments" => 1})
        refute_push_event(view, "a2ui:messages", %{messages: _messages}, 100)

        render_upload(input, "a.pdf")
        assert %{"value" => %{"kind" => "success"}} = pushed_outcome(view)
      end

      test "a file LiveView refuses refuses the submit at its field, and nothing runs", %{
        conn: conn
      } do
        {view, _html} = mounted_packet(conn)

        input =
          file_input(view, "#ash-a2ui-uploads", :attachments, [
            %{name: "big.pdf", content: String.duplicate("x", 2000), type: "application/pdf"}
          ])

        render_upload(input, "big.pdf")
        packet_submit(view, %{"attachments" => 1})

        messages = pushed_messages(view)
        assert %{"error" => %{"code" => "VALIDATION_FAILED"}} = Messages.response(messages)

        assert Enum.any?(messages, fn
                 %{"updateDataModel" => %{"path" => "/errors/attachments", "value" => text}} ->
                   text == "big.pdf: This file is larger than 1 KB."

                 _other ->
                   false
               end)
      end

      test "a submit with no files runs at once", %{conn: conn} do
        {view, _html} = mounted_packet(conn)
        packet_submit(view, %{})
        assert %{"value" => %{"kind" => "success"}} = pushed_outcome(view)
      end

      test "the hidden inputs render from a host's own render" do
        assigns = %{}

        html =
          rendered_to_string(~H"""
          <AshA2ui.LiveRenderer.upload_inputs uploads={nil} names={[]} />
          """)

        assert html == ""
      end
    end

    describe "additional surfaces (:surfaces)" do
      setup do
        alias AshA2ui.Test.Links.{Note, Participant, Person}

        for resource <- [Participant, Note, Person] do
          resource
          |> Ash.read!(authorize?: false)
          |> Enum.each(&Ash.destroy!(&1, authorize?: false))
        end

        %{
          ada: Ash.create!(Person, %{name: "Ada"}, authorize?: false),
          grace: Ash.create!(Person, %{name: "Grace"}, authorize?: false)
        }
      end

      test "each surface is built and pushed with its own surfaceId", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/surfaces")

        assert_push_event(
          view,
          "a2ui:messages",
          %{messages: [%{"createSurface" => %{"surfaceId" => "minimal_standalone"}} | _] = main},
          1_000
        )

        assert_push_event(
          view,
          "a2ui:messages",
          %{messages: [%{"createSurface" => %{"surfaceId" => "notes"}} | _] = notes},
          1_000
        )

        SchemaHelper.assert_valid_agent_messages(main ++ notes)
        assert Enum.all?(notes, &(surface_id_of(&1) == "notes"))

        assert_receive {:surface_fn, MinimalUI, main_opts}, 1_000
        assert_receive {:surface_fn, NotesUI, notes_opts}, 1_000

        # The same actor and tenant; the extra surface never draws a header.
        for opts <- [main_opts, notes_opts] do
          assert opts[:actor] == :stub_actor
          assert opts[:tenant] == :stub_tenant
        end

        assert notes_opts[:header] == false
        refute Keyword.has_key?(main_opts, :header)
        # no selection from the context function: built with none
        refute Keyword.has_key?(notes_opts, :context_state)
      end

      test "the context function's selection is validated and used", %{conn: conn, ada: ada} do
        {:ok, _view, _html} = live(conn, "/live-renderer/surfaces?person=#{ada.id}")

        assert_receive {:surface_fn, NotesUI, opts}, 1_000
        assert %{"person" => %{"value" => value, "label" => "Ada"}} = opts[:context_state]
        assert value == ada.id

        # the main surface's URL state is its own: no ctx params, no context
        assert_receive {:surface_fn, MinimalUI, main_opts}, 1_000
        refute Keyword.has_key?(main_opts, :context_state)
      end

      test "an extra surface's action is answered by its UI and leaves the main state alone", %{
        conn: conn,
        ada: ada
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/surfaces")
        await_bootstraps(view)
        before = :sys.get_state(view.pid).socket.assigns

        envelope = context_select("notes", ada.id)
        render_hook(view, "a2ui:message", envelope)

        assert_receive {:action_fn, NotesUI, ^envelope, opts}
        assert opts[:actor] == :stub_actor
        assert opts[:tenant] == :stub_tenant
        refute_receive {:action_fn, MinimalUI, _, _}, 50

        assert_push_event(view, "a2ui:messages", %{
          messages: [%{"updateDataModel" => %{"surfaceId" => "notes", "path" => "/context"}}]
        })

        assigns = :sys.get_state(view.pid).socket.assigns
        assert assigns.ash_a2ui_query_state == before.ash_a2ui_query_state
        assert assigns.ash_a2ui_context_state == before.ash_a2ui_context_state
        assert assigns.ash_a2ui_url_ctx == before.ash_a2ui_url_ctx
        assert assigns.ash_a2ui_surfaces.notes.context_state["person"]["value"] == ada.id
      end

      test "a main-surface action goes to the main UI as before", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/surfaces")
        await_bootstraps(view)
        before = :sys.get_state(view.pid).socket.assigns.ash_a2ui_surfaces

        envelope = Fixtures.action_envelope()
        render_hook(view, "a2ui:message", envelope)

        assert_receive {:action_fn, MinimalUI, ^envelope, _opts}
        refute_receive {:action_fn, NotesUI, _, _}, 50

        assert_push_event(view, "a2ui:messages", %{
          messages: [_, %{"updateDataModel" => %{"path" => "/ui/feedback"}}]
        })

        assert :sys.get_state(view.pid).socket.assigns.ash_a2ui_surfaces == before
      end

      test "a PubSub refresh rebuilds every surface with its own state", %{conn: conn, ada: ada} do
        {:ok, view, _html} = live(conn, "/live-renderer/surfaces")
        await_bootstraps(view)

        render_hook(view, "a2ui:message", context_select("notes", ada.id))
        assert_push_event(view, "a2ui:messages", %{messages: [_context]})

        Phoenix.PubSub.broadcast(
          AshA2ui.Test.PubSub,
          "ash_a2ui_test:surfaces",
          %Ash.Notifier.Notification{resource: AshA2ui.Test.Minimal}
        )

        assert_receive {:data_model_fn, MinimalUI, main_opts}, 1_000
        assert_receive {:data_model_fn, NotesUI, notes_opts}, 1_000
        refute Keyword.has_key?(main_opts, :context_state)
        assert notes_opts[:context_state]["person"]["value"] == ada.id

        assert_push_event(view, "a2ui:messages", %{messages: [main, notes]}, 1_000)
        assert surface_id_of(main) == "minimal_standalone"
        assert surface_id_of(notes) == "notes"
      end

      test "a params change that changes the selection retains a built extra surface", %{
        conn: conn,
        ada: ada,
        grace: grace
      } do
        {:ok, view, _html} = live(conn, "/live-renderer/surfaces?person=#{ada.id}")
        await_bootstraps(view)
        assert_receive {:surface_fn, MinimalUI, _opts}, 1_000
        assert_receive {:surface_fn, NotesUI, _opts}, 1_000

        render_patch(view, "/live-renderer/surfaces?person=#{ada.id}&tab=other")
        refute_receive {:surface_fn, _, _}, 100

        # A built surface keeps its element: the new selection is re-read and
        # pushed as one root write — no createSurface, no restart.
        render_patch(view, "/live-renderer/surfaces?person=#{grace.id}")
        refute_receive {:surface_fn, _, _}, 100

        assert_push_event(
          view,
          "a2ui:messages",
          %{messages: messages},
          1_000
        )

        # The notes surface's data model write, delivered as it is — no
        # createSurface, so the browser never remounts the element.
        assert Enum.any?(messages, fn
                 %{"updateDataModel" => %{"surfaceId" => "notes"}} -> true
                 _other -> false
               end)

        refute Enum.any?(messages, &is_map_key(&1, "createSurface"))
      end

      test "without :surfaces the pushes are exactly the main surface's", %{conn: conn} do
        {:ok, view, _html} = live(conn, "/live-renderer/stubbed")

        assert_push_event(view, "a2ui:messages", payload, 1_000)
        assert payload == %{messages: Fixtures.surface_messages()}
        refute_push_event(view, "a2ui:messages", _, 200)

        assert_receive {:surface_fn, MinimalUI, _opts}
        refute_receive {:surface_fn, _, _}, 50
        assert :sys.get_state(view.pid).socket.assigns.ash_a2ui_surfaces == %{}

        envelope = Fixtures.action_envelope()
        render_hook(view, "a2ui:message", envelope)
        assert_push_event(view, "a2ui:messages", payload)
        assert payload == %{messages: Fixtures.action_ok_messages()}
      end

      test "a :context that is not a 2-arity function is refused" do
        assert_raise ArgumentError, ~r/:context must be a 2-arity function/, fn ->
          AshA2ui.LiveRenderer.build_config(
            ui: MinimalUI,
            surfaces: [notes: [ui: NotesUI, context: fn _socket -> %{} end]]
          )
        end
      end

      defp await_bootstraps(view) do
        assert_push_event(
          view,
          "a2ui:messages",
          %{messages: [%{"createSurface" => %{"surfaceId" => "minimal_standalone"}} | _]},
          1_000
        )

        assert_push_event(
          view,
          "a2ui:messages",
          %{messages: [%{"createSurface" => %{"surfaceId" => "notes"}} | _]},
          1_000
        )
      end

      defp context_select(surface_id, value) do
        Messages.call("context_select", surface_id, %{"context" => "person", "value" => value},
          source: "person_picker"
        )
      end

      defp surface_id_of(message) do
        message |> Map.delete("version") |> Map.values() |> hd() |> Map.fetch!("surfaceId")
      end
    end

    describe "surface_container/1" do
      test "the defaults render the single-surface container unchanged" do
        assert container(%{}) ==
                 ~s(<div id="ash-a2ui-surface" phx-hook="AshA2ui" phx-update="ignore"></div>)
      end

      test "a host's own unrelated id, surface or primary assigns render the defaults" do
        # A host LiveView passing its whole assigns through, with a `@surface`
        # record of its own, must not crash the render or scope the container.
        assert container(%{id: 42, surface: %{id: "host-record"}, primary: "yes"}) ==
                 ~s(<div id="ash-a2ui-surface" phx-hook="AshA2ui" phx-update="ignore"></div>)
      end

      test "a LiveRenderer LiveView renders the default container", %{conn: conn} do
        conn = get(conn, "/live-renderer/stubbed")

        assert html_response(conn, 200) =~
                 ~s(<div id="ash-a2ui-surface" phx-hook="AshA2ui" phx-update="ignore"></div>)
      end

      test "a scoped container names its surface" do
        assert container(%{id: "summary", surface: "order_summary"}) ==
                 ~s(<div id="summary" phx-hook="AshA2ui" phx-update="ignore" data-a2ui-surface="order_summary"></div>)
      end

      test "a primary container carries the flag" do
        assert container(%{id: "orders", surface: "orders", primary: true}) ==
                 ~s(<div id="orders" phx-hook="AshA2ui" phx-update="ignore" data-a2ui-surface="orders" data-a2ui-primary></div>)
      end

      test "the component takes the attrs from HEEx" do
        assigns = %{}

        html =
          rendered_to_string(~H"""
          <AshA2ui.LiveRenderer.surface_container id="summary" surface="order_summary" />
          """)

        assert html =~ ~s(id="summary")
        assert html =~ ~s(data-a2ui-surface="order_summary")
        refute html =~ "data-a2ui-primary"
      end

      defp container(assigns),
        do: rendered_to_string(AshA2ui.LiveRenderer.surface_container(assigns))
    end
  end
end
