# Phoenix-only: under NO_PHOENIX the scrubber, the LiveRenderer and the test
# endpoint don't exist, so nothing here should even compile.
if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule AshA2ui.TimeTravelLiveTest do
    # async: false — the temporal fixture is a shared (non-private) ETS table.
    use ExUnit.Case, async: false

    import Phoenix.ConnTest
    import Phoenix.LiveViewTest

    alias Ash.DataLayer.Ets
    alias AshA2ui.{AsOf, TimeScrubber}
    alias AshA2ui.Test.Surface
    alias AshA2ui.Test.TimeTravel.Plan

    @endpoint AshA2ui.Test.Endpoint

    @from ~U[2026-01-01 00:00:00Z]
    @to ~U[2026-01-11 00:00:00Z]

    setup do
      Ets.stop(Plan)
      :ok
    end

    defp same?(a, b), do: DateTime.compare(a, b) == :eq

    describe "TimeScrubber" do
      test "a position resolves against the host's span" do
        assert same?(TimeScrubber.instant(%{"position" => "0"}, @from, @to), @from)

        assert same?(
                 TimeScrubber.instant(%{"position" => "500"}, @from, @to),
                 ~U[2026-01-06 00:00:00Z]
               )

        # The right-hand end of a span that ended in the past is that end.
        assert same?(TimeScrubber.instant(%{"position" => "1000"}, @from, @to), @to)
        assert TimeScrubber.instant(%{"position" => "x"}, @from, @to) == nil
      end

      test "the right-hand end of a span ending now is now" do
        assert TimeScrubber.instant(%{"position" => "1000"}, @from, DateTime.utc_now()) == nil
      end

      test "a position within one step of a mark snaps to the mark" do
        mark = %{at: ~U[2026-01-06 00:05:00.000123Z], label: "Merged"}

        assert TimeScrubber.instant(%{"position" => "500"}, @from, @to, [mark]) == mark.at
        refute TimeScrubber.instant(%{"position" => "400"}, @from, @to, [mark]) == mark.at
      end

      test "renders the marks as links to their exact instants" do
        mark = %{at: ~U[2026-01-06 00:05:00.000123Z], label: "Merged", tone: :secondary}

        html =
          render_component(&TimeScrubber.scrubber/1,
            id: "t",
            from: @from,
            to: @to,
            as_of: mark.at,
            marks: [mark],
            path: &AsOf.put_param("/plans", &1)
          )

        assert html =~ "As of 2026-01-06 00:05 UTC"
        assert html =~ "as_of=2026-01-06T00%3A05%3A00.000123Z"
        assert html =~ ~s(id="t-now")
        assert html =~ ~s(aria-current="true")
      end

      test "translates its own text with the given locale, not the marks or instants" do
        mark = %{at: ~U[2026-01-06 00:05:00Z], label: "Merged", tone: :secondary}

        html =
          render_component(&TimeScrubber.scrubber/1,
            id: "t",
            from: @from,
            to: @to,
            as_of: mark.at,
            marks: [mark],
            path: &AsOf.put_param("/plans", &1),
            gettext_backend: {AshA2ui.Test.Gettext, "ash_a2ui"},
            locale: "fr"
          )

        assert html =~ "Au 2026-01-06 00:05 UTC"
        assert html =~ "Revenir au présent"
        # Not in the French test catalog: falls back to the msgid.
        assert html =~ "Time travel"
        assert html =~ "Merged"
      end
    end

    describe "LiveRenderer time_travel: true" do
      test "?as_of= pins the bootstrap, and a new instant rebuilds the surface" do
        t0 = ~U[2026-01-01 00:00:00.000000Z]

        Plan
        |> Ash.Changeset.for_create(:create, %{name: "Acme", tier: "bronze"}, as_of: t0)
        |> Ash.create!()
        |> Ash.Changeset.for_update(:change_tier, %{tier: "gold"},
          as_of: ~U[2026-03-01 00:00:00.000000Z]
        )
        |> Ash.update!()

        conn = Plug.Test.init_test_session(build_conn(), %{})
        instant = AsOf.to_param(DateTime.add(t0, 1, :day))

        {:ok, view, _html} = live(conn, "/live-renderer/time-travel?as_of=#{instant}")
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)

        assert [%{"tier" => "bronze"}] = Surface.data_model(messages)["records"]

        refute Jason.encode!(messages) =~ "change_tier"

        # Back to now: the LiveView navigates, rebuilding a live surface.
        assert {:error, {:live_redirect, %{to: "/live-renderer/time-travel"}}} =
                 render_patch(view, "/live-renderer/time-travel")
      end
    end

    describe "a :tape on the surface" do
      alias AshA2ui.Test.Messages

      defp move(path, context) do
        conn = Plug.Test.init_test_session(build_conn(), %{})
        {:ok, view, _html} = live(conn, path)
        assert_push_event(view, "a2ui:messages", %{messages: _messages}, 1_000)

        context = Map.put(context, "component", "history")
        {view, render_hook(view, "a2ui:message", Messages.call("tape", "tape_plans", context))}
      end

      # The tape's reply rides the work scheduler (ADR 0058): the navigation
      # lands after the render_hook has returned, so the tests wait for it.
      defp await_replace(view, path) do
        assert_redirect(view, path)
      end

      test "a move goes to the address, which rebuilds the page at that moment" do
        {view, _moved} =
          move("/live-renderer/tape?x=1", %{"at" => "2026-03-01T00:00:00.000123Z"})

        path = "/live-renderer/tape?as_of=2026-03-01T00%3A00%3A00.000123Z&x=1"
        # In place of the patch's entry: Back leaves the moment in one step.
        await_replace(view, path)

        conn = Plug.Test.init_test_session(build_conn(), %{})
        {:ok, view, _html} = live(conn, path)
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert %{"tape" => %{"history" => tape}} = Surface.data_model(messages)
        assert tape["asOf"] == "2026-03-01T00:00:00.000123Z"
      end

      test "now takes the moment out of the address" do
        {view, _moved} = move("/live-renderer/tape?as_of=2026-03-01&x=1", %{"now" => true})
        assert_redirect(view, "/live-renderer/tape?x=1")
      end

      test "a moment that cannot be read moves nothing" do
        {view, moved} = move("/live-renderer/tape?as_of=2026-03-01", %{"at" => "soon"})
        assert is_binary(moved)
        assert_push_event(view, "a2ui:messages", %{messages: messages}, 1_000)
        assert %{"error" => %{"message" => "Choose a date" <> _}} = Messages.response(messages)
      end

      test "a tape of a second surface moves the page too" do
        conn = Plug.Test.init_test_session(build_conn(), %{})
        {:ok, view, _html} = live(conn, "/live-renderer/tape-beside")
        assert_push_event(view, "a2ui:messages", %{messages: _messages}, 1_000)
        assert_push_event(view, "a2ui:messages", %{messages: _messages}, 1_000)

        context = %{"component" => "history", "at" => "2026-03-01"}
        call = Messages.call("tape", "tape_plans", context)

        render_hook(view, "a2ui:message", call)
        assert_redirect(view, "/live-renderer/tape-beside?as_of=2026-03-01T00%3A00%3A00Z")
      end
    end
  end
end
