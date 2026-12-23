defmodule AshA2ui.DiffTest do
  @moduledoc """
  The `:diff` component (admin catalog 3.57): what its source's answers become on the
  wire in both catalogs, what is said of what could not be compared, what is left
  out of a long one, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device.
  use ExUnit.Case, async: false

  import AshA2ui.Test.PartDiff, only: [diff: 1, diff: 2, hunk: 1, lines: 0]
  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias AshA2ui.{ActionHandler, Diff, Info}

  alias AshA2ui.Test.{
    Messages,
    Part,
    PartDiffLayoutUI,
    PartDiffUI,
    SchemaHelper,
    Surface
  }

  @engine %{"part" => %{"value" => "engine", "label" => "Engine"}}

  defp build(answer, opts \\ [], ui \\ PartDiffUI) do
    load = if is_function(answer, 2), do: answer, else: fn _id, _opts -> answer end

    defaults = [
      authorize?: false,
      actor: %{load: load},
      context_state: @engine,
      catalog: :admin_v1
    ]

    opts = Keyword.merge(defaults, opts)
    [message] = Info.build_surface(ui, opts)
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  defp state(answer, opts \\ []),
    do: Surface.data_model(build(answer, opts))["diff"]["comparison"]

  defp words(%{"notices" => notices}), do: Enum.map(notices, & &1["text"])
  defp words(%{"notes" => notes}), do: Enum.map(notes, & &1["text"])
  defp only_line(line), do: hd(hd(state({:ok, diff([hunk([line])])})["hunks"])["lines"])

  describe "what could not be compared" do
    test "is never said to be the same, whatever the source does, and the reason stays here" do
      answers = [
        fn _id, _opts -> raise "secret reason" end,
        fn _id, _opts -> exit("secret reason") end,
        fn _id, _opts -> throw("secret reason") end,
        nil,
        {:ok, nil},
        {:ok, %{}},
        {:ok, diff(nil)},
        {:ok, diff(%{})},
        {:ok, diff([], %{fingerprint: nil})},
        {:ok, diff([], %{fingerprint: ""})},
        {:ok, diff([hunk([]) | hunk([])])},
        {:error, {:secret, "secret reason"}},
        diff([])
      ]

      for answer <- answers do
        log =
          capture_log(fn ->
            state = state(answer)
            assert %{"status" => "failed", "hunks" => [], "counts" => ""} = state
            assert words(state) == ["This could not be compared."]
            refute inspect(state) =~ "secret"
          end)

        assert log =~ "diff :comparison: AshA2ui.Test.PartDiff.load/2"
      end

      assert %{"status" => "failed"} = Diff.unread(AshA2ui.ResolvedView.resolve(PartDiffUI).l10n)
    end

    test "says the words of the source when it has some" do
      state = state({:error, "The first version was erased."})
      assert state["status"] == "failed"
      assert words(state) == ["This could not be compared.", "The first version was erased."]
      assert words(state({:error, " "})) == ["This could not be compared."]
    end

    test "nothing is asked while nothing is selected" do
      state = state(fn _id, _opts -> flunk("asked") end, context_state: %{})
      assert %{"status" => "none", "hunks" => []} = state
      assert words(state) == ["Choose something to compare."]
    end

    test "a line says it is not known, also when its kind is not true of its sides" do
      unknown = [
        %{kind: :unknown, left: "a", right: "a"},
        %{kind: :context, left: "a", right: "b"},
        %{kind: :context},
        %{kind: :added, left: "a", right: "b"},
        %{kind: :added, left: "a"},
        %{kind: :removed, right: "b"},
        %{kind: :removed, left: 7},
        %{kind: :changed, left: "a", right: "b"},
        %{left: "a", right: "a"},
        %{},
        nil,
        "a"
      ]

      for line <- unknown do
        assert %{"kind" => "unknown", "said" => "Not known whether it differs"} = only_line(line)
      end

      # What is known of it is drawn all the same.
      assert %{"left" => "a", "right" => "b"} =
               only_line(%{kind: :context, left: "a", right: "b"})

      assert %{"left" => nil, "right" => nil} = only_line(%{kind: :removed, left: 7})
    end

    test "there are no differences only when every line was compared" do
      same = [%{kind: :context, left: "a", right: "a"}, %{kind: :context, left: "b"}]
      assert %{"status" => "same"} = state = state({:ok, diff([hunk(same)])})
      assert words(state) == ["There are no differences."]
      assert %{"left" => "b", "right" => "b"} = List.last(hd(state["hunks"])["lines"])
      assert %{"status" => "same", "hunks" => []} = state({:ok, diff([])})

      for hunks <- [[hunk(same ++ [%{kind: :unknown}])], [hunk(same), hunk(nil)], [nil]] do
        state = state({:ok, diff(hunks)})
        assert state["status"] == "ok"
        assert words(state) == []
        assert state["counts"] == "Lines added: 0, removed: 0, not known: 1"
      end

      assert [part] = state({:ok, diff([hunk(nil)])})["hunks"]
      assert words(part) == ["This part could not be read."]
    end
  end

  describe "the state" do
    test "the sides and the lines, as text" do
      state = state({:ok, diff([hunk(lines())])})

      assert %{
               "status" => "ok",
               "notices" => [],
               "title" => "Engine",
               "left" => %{
                 "label" => "Before",
                 "link" => [%{"href" => "/parts/engine?version=1", "text" => "Open page"}]
               },
               "right" => %{"label" => "After", "link" => []},
               "counts" => "Lines added: 1, removed: 1, not known: 1",
               "id" => "engine",
               "hunks" => [%{"key" => "0", "header" => "Engine", "notes" => [], "lines" => lines}]
             } = state

      assert [
               %{"kind" => "context", "said" => "The same", "receipt" => []},
               %{
                 "kind" => "removed",
                 "said" => "Removed",
                 "left" => "owner: Ana",
                 "right" => nil
               },
               %{
                 "kind" => "added",
                 "left" => nil,
                 "receipt" => [%{"address" => "owner-of-engine"}]
               },
               %{"kind" => "unknown", "left" => "serial: 22", "right" => nil}
             ] = lines
    end

    test "a side without a name says which it is, and no link runs a script" do
      state = state({:ok, diff([], %{title: nil, left: nil, right: %{href: "javascript:x"}})})
      assert %{"label" => "Left side", "link" => []} = state["left"]
      assert %{"label" => "Right side", "link" => []} = state["right"]
    end

    test "text is kept as it is, and what is no text does not stop the page" do
      for text <- ["  <b>x</b>\t", "", "a\nb", "\u202Eabc"] do
        assert %{"kind" => "added", "right" => ^text} = only_line(%{kind: :added, right: text})
      end

      assert %{"right" => "a\uFFFDb"} = only_line(%{kind: :added, right: <<"a", 255, "b">>})

      hidden = %Ash.ForbiddenField{field: :name, type: :attribute}

      assert %{"kind" => "removed", "left" => "Hidden"} =
               only_line(%{kind: :removed, left: hidden})
    end

    test "a long line is cut and says so" do
      long = String.duplicate("é", 2001)
      assert %{"right" => cut} = line = only_line(%{kind: :added, right: long})
      assert String.length(cut) == 2000
      assert words(line) == ["Only the first 2000 characters of this line are shown."]

      assert %{"notes" => []} =
               only_line(%{kind: :added, right: String.duplicate("é", 2000)})
    end

    test "a huge one is bounded, says so, and counts every line" do
      added = fn count -> for n <- 1..count, do: %{kind: :added, right: "line #{n}"} end
      hunks = [hunk(added.(1500)), hunk(added.(501)), hunk(added.(10)), hunk([nil]), hunk([])]
      state = state({:ok, diff(hunks)})

      assert Enum.map(state["hunks"], &length(&1["lines"])) == [1500, 500]
      assert words(state) == ["Only the first 2000 of 2012 lines are shown."]
      assert state["counts"] == "Lines added: 2011, removed: 0, not known: 1"

      state = state({:ok, diff([hunk(added.(2000))])})
      assert words(state) == []

      # What is the same as far as it is shown is not the same.
      same = for _n <- 1..2000, do: %{kind: :context, left: "a"}
      state = state({:ok, diff([hunk(same), hunk(added.(1))])})
      assert state["status"] == "ok"
      assert words(state) == ["Only the first 2000 of 2001 lines are shown."]
    end

    test "the source is asked as the reader, for what is selected" do
      test = self()
      at = ~U[2026-10-01 00:00:00Z]

      load = fn id, opts ->
        send(test, {:load, id, opts})
        {:ok, diff([])}
      end

      state(load, tenant: "acme", as_of: at, locale: "fr")
      assert_received {:load, "engine", opts}

      assert [actor: %{load: ^load}, as_of: ^at, locale: "fr", tenant: "acme"] = Enum.sort(opts)
    end
  end

  describe "one that changed since the reader opened it" do
    test "says so until something is selected again" do
      first = state({:ok, diff([])})
      assert first["opened"] == first["fingerprint"]

      again = fn answer, last -> state(answer, diff_state: %{"comparison" => last}) end
      assert words(again.({:ok, diff([])}, first)) == ["There are no differences."]

      changed = "This changed since you opened it. What you see is how it is now."
      second = again.({:ok, diff([hunk(lines())], %{fingerprint: "2"})}, first)
      assert words(second) == [changed]
      assert second["opened"] == first["opened"]
      assert words(again.({:ok, diff([hunk(lines())], %{fingerprint: "2"})}, second)) == [changed]

      # A read that fails in between does not forget it.
      capture_log(fn ->
        failed = again.(nil, second)
        assert failed["opened"] == first["opened"]

        assert words(again.({:ok, diff([hunk(lines())], %{fingerprint: "2"})}, failed)) ==
                 [changed]
      end)

      # Another thing is opened now, not then.
      other = %{first | "id" => "hull"}
      assert words(again.({:ok, diff([hunk(lines())], %{fingerprint: "2"})}, other)) == []

      for junk <- [nil, %{}, 7, %{"id" => "engine", "opened" => 7}],
          do: again.({:ok, diff([])}, junk)
    end

    test "selecting it compares it again" do
      Part |> Ash.Changeset.for_create(:create, %{id: "chosen", name: "Engine"}) |> Ash.create!()
      actor = %{load: fn _id, _opts -> {:ok, diff([hunk(lines())])} end}

      select = fn ->
        context = %{"context" => "part", "value" => "chosen", "contexts" => @engine}
        message = Messages.call("context_select", "part_diff", context)

        {:ok, messages} =
          ActionHandler.handle(PartDiffUI, message,
            actor: actor,
            authorize?: false,
            catalog: :admin_v1
          )

        Enum.find_value(messages, fn
          %{"updateDataModel" => %{"path" => "/diff/comparison", "value" => value}} -> value
          _other -> nil
        end)
      end

      assert %{"status" => "ok", "id" => "chosen", "notices" => []} = select.()
    end
  end

  describe "the admin catalog" do
    test "draws a diffView bound to the whole state, with what opens a receipt" do
      component = Surface.components_by_id(build({:ok, diff([])}))["diff_comparison"]

      assert %{
               "component" => "diffView",
               "label" => "What changes",
               "diff" => %{"@path" => "/diff/comparison"},
               "receiptAction" => %{
                 "label" => "Where this line came from",
                 "action" => "context_select",
                 "context" => %{"context" => "receipt"}
               }
             } = component
    end

    test "in a layout's column, and without a receipt no button" do
      components = Surface.components_by_id(build({:ok, diff([])}, [], PartDiffLayoutUI))
      split = Enum.find(Map.values(components), &(&1["component"] == "splitView"))
      assert inspect(split) =~ "diff_comparison"
      refute components["diff_comparison"]["receiptAction"]
    end
  end

  describe "the basic catalog" do
    test "draws one side, then the other, with the kind of each line in words" do
      message = build({:ok, diff([hunk(lines())])}, catalog: :basic)
      components = Surface.components_by_id(message)
      refute Enum.any?(Map.values(components), &(&1["component"] == "diffView"))

      assert [part] = Surface.data_model(message)["diff"]["comparison"]["hunks"]
      refute Map.has_key?(part, "lines")
      texts = fn side -> Enum.map(part[side], &String.replace(&1["text"], "\u00A0", " ")) end

      assert texts.("left") == [
               "The same: pressure: 4 bar",
               "Removed: owner: Ana",
               "Not known whether it differs: serial: 22"
             ]

      assert texts.("right") == [
               "The same: pressure: 4 bar",
               "Added: owner: Ben",
               "Not known whether it differs"
             ]

      button = components["diff_comparison_right_receipt_button"]["action"]

      assert %{
               "name" => "context_select",
               "context" => %{"context" => "receipt", "value" => %{"@path" => "address"}}
             } = Surface.event(button)

      layout =
        Surface.components_by_id(build({:ok, diff([])}, [catalog: :basic], PartDiffLayoutUI))

      refute layout["diff_comparison_right_receipt"]
    end

    test "no text of a line is read as Markdown" do
      nasty = "  # <img src=x> [a](b) `c`\n- d"
      message = build({:ok, diff([hunk([%{kind: :added, right: nasty}])])}, catalog: :basic)

      assert [%{"right" => [%{"text" => text}]}] =
               Surface.data_model(message)["diff"]["comparison"]["hunks"]

      nbsp = "\u00A0"

      assert text ==
               "Added: #{nbsp}#{nbsp}\\##{nbsp}\\<img#{nbsp}src=x\\>#{nbsp}" <>
                 "\\[a\\](b)#{nbsp}\\`c\\` -#{nbsp}d"
    end
  end

  describe "in another world" do
    setup do
      Application.put_env(:ash_a2ui, :world_provider, AshA2ui.Test.Worlds)
      on_exit(fn -> Application.delete_env(:ash_a2ui, :world_provider) end)
    end

    test "the source is told of it, and one that is not a world's source is not asked" do
      test = self()
      world = AshA2ui.World.open("sim:a")

      load = fn _id, opts ->
        send(test, {:world, opts[:world]})
        {:ok, diff([])}
      end

      log =
        capture_log(fn ->
          diffs = Surface.data_model(build(load, [world: world], PartDiffLayoutUI))["diff"]
          assert %{"status" => "same"} = diffs["comparison"]
          assert %{"status" => "failed"} = diffs["untold"]
        end)

      assert_received {:world, {:sim, "a"}}
      assert log =~ "UntoldDiff"
    end
  end

  describe "what does not compile" do
    defp compile_component(body, kind \\ ":diff, :comparison") do
      name = "AshA2ui.DiffTest.Compiled#{System.unique_integer([:positive])}"

      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule #{name} do
          use AshA2ui.Standalone

          a2ui do
            for_resource AshA2ui.Test.Part

            context :part do
              resource AshA2ui.Test.Part
              option_label :name
              picker false
            end

            component #{kind} do
              #{body}
            end
          end
        end
        """)
      end)
    end

    test "a comparison that is not sound" do
      sound = "source AshA2ui.Test.PartDiff\ncontext :part"

      for {body, words} <- [
            {"context :part", "must declare a `source`"},
            {"source AshA2ui.Test.PartDiff", "must declare the `context`"},
            {"source AshA2ui.Test.PartDiff\ncontext :other", "context :other is not a declared"},
            {"source String\ncontext :part", "does not export load/2"},
            {sound <> "\nfields [:name]", "`fields` is not an option of a :diff"}
          ] do
        assert compile_component(body) =~ words, body
      end

      assert compile_component(sound, ":diff, :\"My diff\"") =~ "lowercase identifier"
      assert compile_component(sound) == ""
    end
  end
end
