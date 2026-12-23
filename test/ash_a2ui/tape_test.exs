defmodule AshA2ui.TapeTest do
  @moduledoc """
  The `:tape` component (admin catalog 3.52): what its source's answers
  become on the wire, in both catalogs, the `"tape"` action, what does not
  compile, and the arithmetic it shares with the renderer.
  """

  # Not async: capture_io(:stderr) captures a global device, and the temporal
  # fixture is a shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Tape}
  alias AshA2ui.Test.{Messages, SchemaHelper, Surface, TapeUI}
  alias AshA2ui.Test.TimeTravel.Plan

  doctest AshA2ui.Tape

  @from ~U[2026-01-01 00:00:00Z]
  @to ~U[2026-01-11 00:00:00Z]

  setup do
    Ets.stop(Plan)
    on_exit(fn -> Ets.stop(Plan) end)
  end

  defp build(answers, opts \\ []) do
    [message] =
      AshA2ui.Info.build_surface(TapeUI, [authorize?: false, actor: Map.new(answers)] ++ opts)

    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  # `/tape/history` (the source's own window) for these answers.
  defp history(answers, opts \\ []),
    do: Surface.data_model(build(answers, opts))["tape"]["history"]

  defp window(from, to), do: fn _context, _opts -> {from, to} end
  defp marks(marks), do: fn _context, _opts -> marks end
  defp words(state), do: Enum.map(state["notices"], & &1["text"])

  describe "the state" do
    test "the window, the moment shown and the moments, newest first" do
      mark = %{
        at: ~U[2026-01-06 00:05:00.000123Z],
        label: " Merged ",
        tone: :success,
        description: "By two people"
      }

      state =
        history(
          window: window(@from, @to),
          marks: marks([%{at: ~U[2026-01-02 00:00:00Z], label: "Opened"}, mark])
        )

      assert %{"status" => "ok", "asOf" => "", "readout" => "Live: now", "notices" => []} = state
      assert state["from"] == "2026-01-01T00:00:00Z"
      assert state["to"] == "2026-01-11T00:00:00Z"

      assert [
               %{
                 "at" => "2026-01-06T00:05:00.000123Z",
                 "label" => "Merged",
                 "tone" => "success",
                 "description" => "By two people",
                 "when" => "2026-01-06 00:05 UTC"
               },
               %{"label" => "Opened", "tone" => "neutral", "description" => ""}
             ] = state["marks"]
    end

    test "a source is asked as the reader, with the moment shown and the selection" do
      test = self()

      answer = fn context, opts ->
        send(test, {:asked, context, opts})
        []
      end

      as_of = ~U[2026-01-05 00:00:00Z]
      history([marks: answer], tenant: "acme", as_of: as_of, locale: "fr")

      assert_received {:asked, %{name: :history} = context, opts}
      assert context == %{name: :history, surface_id: "tape_plans", contexts: %{plan: nil}}
      assert Keyword.keys(opts) == [:actor, :tenant, :as_of, :locale]
      assert %{marks: ^answer} = opts[:actor]
      assert opts[:tenant] == "acme"
      assert opts[:as_of] == as_of
      assert opts[:locale] == "fr"
    end

    test "the right-hand end is now only for a tape that says so, and ends now" do
      state = fn name, answers -> Surface.data_model(build(answers))["tape"][name]["liveEnd"] end

      assert state.("recent", [])
      refute state.("history", [])
      # Ends now, but does not say that its end is live.
      refute state.("history", window: window(@from, DateTime.utc_now()))
      # Says so, but a window that ended is not now.
      assert Tape.live_end?(DateTime.utc_now())
      refute Tape.live_end?(@to)
    end

    test "a declared window ends now and is as long as it says" do
      state = Surface.data_model(build([]))["tape"]["recent"]
      {:ok, from, 0} = DateTime.from_iso8601(state["from"])
      {:ok, to, 0} = DateTime.from_iso8601(state["to"])

      assert DateTime.diff(to, from, :hour) == 24
      assert_in_delta DateTime.to_unix(to), DateTime.to_unix(DateTime.utc_now()), 5
    end
  end

  describe "said in words, never an empty track" do
    test "a window with no time in it" do
      for {from, to} <- [{@from, @from}, {@to, @from}] do
        state = history(window: window(from, to), marks: marks([]))
        assert state["status"] == "empty"
        refute state["liveEnd"]

        assert words(state) == [
                 "There is no time between the start and the end of this window.",
                 "No moments are marked."
               ]
      end
    end

    test "a window the source could not say" do
      answers = [
        fn _, _ -> {:error, "secret reason"} end,
        fn _, _ -> raise "secret reason" end,
        fn _, _ -> nil end,
        fn _, _ -> {"2026-01-01", "2026-01-11"} end,
        fn _, _ -> {@from, nil} end
      ]

      for answer <- answers do
        {state, log} =
          with_log(fn ->
            history(window: answer, marks: marks([%{at: @from, label: "Opened"}]))
          end)

        assert %{"status" => "failed", "from" => "", "to" => "", "liveEnd" => false} = state
        assert words(state) == ["The stretch of time this covers could not be read."]
        # What can be read is still there.
        assert [%{"label" => "Opened"}] = state["marks"]
        assert log =~ "tape :history: AshA2ui.Test.Tape.window/2"
        refute inspect(state) =~ "secret"
      end
    end

    test "moments the source could not say" do
      answers = [
        fn _, _ -> {:error, "secret reason"} end,
        fn _, _ -> raise "secret reason" end,
        fn _, _ -> nil end,
        fn _, _ -> {:ok, []} end
      ]

      for answer <- answers do
        {state, log} = with_log(fn -> history(window: window(@from, @to), marks: answer) end)

        assert %{"status" => "ok", "marks" => []} = state
        assert words(state) == ["The moments could not be read."]
        assert log =~ "AshA2ui.Test.Tape.marks/2"
        refute inspect(state) =~ "secret"
      end
    end

    test "moments that are none are counted, the rest are drawn" do
      good = %{at: ~U[2026-01-02 00:00:00Z], label: "Opened"}

      bad = [
        nil,
        "x",
        %{},
        %{at: nil, label: "x"},
        %{at: "2026-01-02", label: "x"},
        %{at: @from},
        %{at: @from, label: nil},
        %{at: @from, label: "  "},
        %{at: @from, label: 3}
      ]

      state = history(window: window(@from, @to), marks: marks([good | bad]))
      assert Enum.map(state["marks"], & &1["label"]) == ["Opened"]
      assert words(state) == ["9 moments could not be read and are left out."]

      state = history(window: window(@from, @to), marks: marks([nil]))
      assert words(state) == ["1 moment could not be read and is left out."]
    end

    test "no moments, and moments outside the window" do
      assert words(history(window: window(@from, @to), marks: marks([]))) ==
               ["No moments are marked in this window."]

      outside = [
        %{at: ~U[2025-12-31 00:00:00Z], label: "Before"},
        %{at: ~U[2026-02-01 00:00:00Z], label: "After"}
      ]

      state = history(window: window(@from, @to), marks: marks(outside))
      assert words(state) == ["No moments are marked in this window."]

      assert Enum.map(state["marks"], & &1["when"]) == [
               "2026-02-01 00:00 UTC, after this window",
               "2025-12-31 00:00 UTC, before this window"
             ]
    end

    test "a page that shows a moment outside the window" do
      state = fn as_of ->
        history(
          [window: window(@from, @to), marks: marks([%{at: @from, label: "Opened"}])],
          as_of: as_of
        )
      end

      assert %{"asOf" => "2026-01-05T00:00:00Z", "readout" => "As of 2026-01-05 00:00 UTC"} =
               inside = state.(~U[2026-01-05 00:00:00Z])

      assert inside["input"] == "2026-01-05T00:00"
      assert words(inside) == []

      assert words(state.(~U[2025-01-05 00:00:00Z])) ==
               ["The moment shown is before this window."]

      assert words(state.(~U[2027-01-05 00:00:00Z])) ==
               ["The moment shown is after this window."]
    end

    test "a value the reader may not see" do
      hidden = %Ash.ForbiddenField{field: :name, type: :attribute, original_value: "secret"}

      state =
        history(
          window: window(@from, @to),
          marks:
            marks([
              %{at: @from, label: hidden, description: hidden},
              %{at: hidden, label: "Opened"}
            ])
        )

      assert [%{"label" => "Hidden", "description" => "Hidden"}] = state["marks"]
      assert words(state) == ["1 moment could not be read and is left out."]
      refute inspect(state) =~ "secret"
    end

    test "an unknown tone is neutral" do
      state = history(marks: marks([%{at: @from, label: "x", tone: :mauve}]))
      assert [%{"tone" => "neutral"}] = state["marks"]
    end
  end

  describe "the components" do
    test "the admin catalog draws a timeScrubber, in the layout's column" do
      components = Surface.components_by_id(build([], catalog: :admin_v1))

      assert %{
               "component" => "timeScrubber",
               "label" => "Plan history",
               "tape" => %{"@path" => "/tape/history"},
               "moveAction" => %{"name" => "tape", "context" => %{"component" => "history"}}
             } = components["tape_history"]

      assert components["tape_history"]["strings"]["asOf"] == "As of %{instant}"
      assert components["tape_recent"]["label"] == "Recent"

      assert [%{"childIds" => _plans}, %{"childIds" => ["tape_history", "tape_recent"]}] =
               components["layout_work"]["columns"]
    end

    test "the basic catalog has a date and time field, the moments, and the way back" do
      components = Surface.components_by_id(build([]))

      assert components["tape_history"]["component"] == "Column"
      assert "tape_history" in components["root"]["children"]
      assert components["tape_history_input"]["component"] == "DateTimeInput"

      action = fn id -> Surface.event(components[id]["action"]) end

      assert %{"name" => "tape", "context" => %{"at" => %{"@path" => "/tape/history/input"}}} =
               action.("tape_history_show")

      assert %{"context" => %{"component" => "history", "now" => true}} =
               action.("tape_history_now")

      assert %{"context" => %{"at" => %{"@path" => "at"}}} = action.("tape_history_mark")
    end

    test "a surface without a tape has no /tape" do
      surface = AshA2ui.Info.build_surface(AshA2ui.Test.TimeTravel.PlanUI, authorize?: false)
      refute Map.has_key?(Surface.data_model(surface), "tape")
    end

    test "an encoder called without the values says that nothing was read" do
      view = AshA2ui.ResolvedView.resolve(TapeUI)
      state = Surface.data_model(AshA2ui.Encoder.encode_surface(view, [], []))["tape"]["history"]
      assert state["status"] == "failed"
      assert [_window, "The moments could not be read."] = words(state)
    end
  end

  describe ~s(the "tape" action) do
    defp handle(name, context, opts) do
      ActionHandler.handle(TapeUI, Messages.call(name, "tape_plans", context), opts)
    end

    test "is quiet, writes nothing, and is allowed on a pinned surface" do
      assert "tape" in ActionHandler.quiet_actions()

      for context <- [%{"at" => "2026-01-05T00:00:00Z"}, %{"now" => true}],
          opts <- [[], [as_of: @from]] do
        context = Map.put(context, "component", "history")
        assert {:ok, [response]} = handle("tape", context, opts)
        assert %{"value" => %{}} = Messages.response([response])
      end
    end

    test "a tape the surface does not have, or no readable moment, is refused" do
      refused = [
        %{"component" => "nope", "now" => true},
        %{"now" => true},
        %{"component" => "plans", "now" => true},
        %{"component" => "history"},
        %{"component" => "history", "now" => "yes"},
        %{"component" => "history", "at" => ""},
        %{"component" => "history", "at" => nil},
        %{"component" => "history", "at" => "yesterday"},
        %{"component" => "history", "at" => %{}}
      ]

      for context <- refused do
        assert {:error, messages} = handle("tape", context, [])
        assert %{"error" => %{"message" => message}} = Messages.response(messages)
        assert message != ""
      end
    end

    test "requested/1 reads the moment, and never takes an unreadable one for now" do
      assert Tape.requested(%{"now" => true}) == {:ok, nil}

      assert Tape.requested(%{"at" => "2026-01-05T01:00:00+01:00"}) ==
               {:ok, ~U[2026-01-05 00:00:00Z]}

      assert Tape.requested(%{"at" => "soon"}) == :error
      assert Tape.requested(%{}) == :error
    end

    test "a new selection reads the source again" do
      plan = Ash.create!(Plan, %{name: "Acme", tier: "gold"})
      test = self()

      actor = %{
        marks: fn context, opts ->
          send(test, {:selected, context.name, context.contexts.plan, opts[:locale]})
          []
        end
      }

      assert {:ok, messages} =
               handle("context_select", %{"context" => "plan", "value" => plan.id},
                 actor: actor,
                 authorize?: false,
                 locale: "fr"
               )

      id = plan.id
      assert_received {:selected, :history, ^id, "fr"}

      paths = for %{"updateDataModel" => %{"path" => "/tape/" <> name}} <- messages, do: name
      assert paths == ["history", "recent"]
    end
  end

  describe "does not compile" do
    defp compile(name, body, live \\ nil) do
      capture_io(:stderr, fn ->
        Code.compile_quoted(
          quote do
            defmodule unquote(Module.concat(__MODULE__, name)) do
              use AshA2ui.Standalone

              a2ui do
                for_resource Plan

                component :table do
                  fields [:name]
                end

                unquote(body)
              end
            end

            unquote(live)
          end
        )
      end)
    end

    defmodule NoWindow do
      def marks(_context, _opts), do: []
    end

    test "a tape without what it needs, or with what it does not take" do
      cases = [
        {quote(do: component(:tape)), ~r/must declare a `source`/},
        {quote do
           component :tape do
             source String
             window({:hours, 1})
           end
         end, ~r/String does not export marks\/2/},
        {quote do
           component :tape do
             source unquote(NoWindow)
           end
         end, ~r/must declare a `window`/},
        {quote do
           component :tape, :Big do
             source unquote(NoWindow)
             window({:hours, 1})
           end
         end, ~r/lowercase identifier/},
        {quote do
           component :tape do
             source unquote(NoWindow)
             window({:hours, 1})
             fields [:name]
           end
         end, ~r/`fields` is not an option of a :tape/},
        {quote do
           component :detail do
             context :plan
             fields [:name]
             live_end?(true)
           end

           context :plan do
             resource Plan
             option_label :name
           end
         end, ~r/`live_end\?` is an option of :tape components only/}
      ]

      for {{body, message}, index} <- Enum.with_index(cases) do
        assert compile("Tape#{index}", body) =~ message
      end
    end

    test "a window that is none" do
      for window <- [{:hours, 0}, {:years, 1}, 24] do
        assert_raise Spark.Error.DslError, ~r/window/, fn ->
          compile(
            "Window#{System.unique_integer([:positive])}",
            quote do
              component :tape do
                source unquote(NoWindow)
                window(unquote(Macro.escape(window)))
              end
            end
          )
        end
      end
    end

    if Code.ensure_loaded?(Phoenix.LiveView) do
      test "a LiveRenderer that draws a tape and does not read the address" do
        tape =
          quote do
            component :tape do
              source unquote(NoWindow)
              window({:hours, 1})
            end
          end

        live = fn name, ui, opts ->
          quote do
            defmodule unquote(Module.concat(__MODULE__, name)) do
              use AshA2ui.LiveRenderer, unquote([ui: Module.concat(__MODULE__, ui)] ++ opts)
            end
          end
        end

        warning = ~r/whose :tape :tape moves.*Add `time_travel: true`/s

        assert compile("TapeOne", tape, live.("LiveOne", "TapeOne", [])) =~ warning

        assert compile("TapeTwo", tape, live.("LiveTwo", "TapeTwo", time_travel: false)) =~
                 warning

        refute compile("TapeThree", tape, live.("LiveThree", "TapeThree", time_travel: true)) =~
                 "time_travel"

        # The tape of a second surface counts too, and a page without one does not.
        beside = [surfaces: [side: [ui: TapeUI]]]
        none = quote(do: title("Plans"))
        assert compile("TapeFour", none, live.("LiveFour", "TapeFour", beside)) =~ ":history"
        refute compile("TapeFive", none, live.("LiveFive", "TapeFive", [])) =~ "time_travel"
      end
    end
  end

  # The renderer computes the same positions and instants (instantAt and
  # positionOf in priv/js/ash_admin_tape.js): both sides read this file.
  describe "the arithmetic the renderer shares" do
    @shared "test/fixtures/tape_positions.json" |> File.read!() |> Jason.decode!()

    test "positions and instants" do
      at = fn text -> text |> DateTime.from_iso8601() |> elem(1) end
      {from, to} = {at.(@shared["from"]), at.(@shared["to"])}
      marks = Enum.map(@shared["marks"], at)

      assert Tape.steps() == @shared["steps"]

      for %{"position" => position, "live" => live, "at" => expected} <- @shared["instants"] do
        found = Tape.instant(position, from, to, marks, live)
        assert (AshA2ui.AsOf.to_param(found) || "") == expected, "position #{position}"
      end

      for %{"position" => position, "at" => text} <- @shared["positions"] do
        assert Tape.position(at.(text), from, to) == position, text
      end
    end
  end
end
