defmodule AshA2ui.ReceiptTest do
  @moduledoc """
  The `:receipt` component (admin catalog 3.53): what a source's answer
  becomes on the wire, what a receipt never does whatever the source says, the
  buttons that open one, in both catalogs, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixture is
  # a shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog

  alias Ash.DataLayer.Ets
  alias AshA2ui.{ActionHandler, Info}
  alias AshA2ui.Receipt.Address
  alias AshA2ui.Test.{Messages, SchemaHelper, Surface}
  alias AshA2ui.Test.ValueReceiptCase, as: ReceiptCase
  alias AshA2ui.Test.ValueReceiptDrawerUI, as: ReceiptDrawerUI
  alias AshA2ui.Test.ValueReceiptSource, as: Source
  alias AshA2ui.Test.ValueReceiptUI, as: ReceiptUI

  @hidden "Hidden. You do not have access to this value."

  setup do
    Ets.stop(ReceiptCase)
    on_exit(fn -> Ets.stop(ReceiptCase) end)
  end

  defp build(ui, opts) do
    opts = Keyword.put_new(opts, :authorize?, false)

    opts =
      if ids = opts[:ctx],
        do: Keyword.put(opts, :context_state, Info.context_state_for(ui, ids, opts)),
        else: opts

    [message] = Info.build_surface(ui, Keyword.delete(opts, :ctx))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_message(message, catalogs: catalogs)
    message
  end

  # `/receipt/why` with an address chosen, for this answer of the source.
  defp why(answer, address \\ "score/1", opts \\ []) do
    actor = %{explain: if(is_function(answer), do: answer, else: fn _, _ -> answer end)}
    opts = [actor: actor, ctx: %{"receipt" => address}] ++ opts
    Surface.data_model(build(ReceiptUI, opts))["receipt"]["why"]
  end

  defp with_steps(steps), do: {:ok, Source.receipt("score/1", %{steps: steps})}
  defp one(step), do: step |> List.wrap() |> with_steps() |> why() |> Map.fetch!("steps") |> hd()
  defp words(state), do: Enum.map(state["notices"], & &1["text"])
  defp text(step, kind), do: Enum.find_value(step["rows"], &(&1["kind"] == kind && &1["text"]))

  defp value(value) do
    step = one(%{what: "Score", mark: :admitted, value: value})
    row = Enum.find(step["rows"], &(&1["kind"] == "value"))
    {row["state"], row["text"]}
  end

  describe "the state" do
    test "a whole receipt" do
      state = why({:ok, Source.receipt("score/1")})

      assert %{
               "status" => "complete",
               "address" => "score/1",
               "subject" => "Score of score/1",
               "notices" => [],
               "cut" => "",
               "steps" => [score, income]
             } = state

      assert %{"title" => "Score", "mark" => "admitted", "gap" => ""} = score

      assert [
               %{"kind" => "value", "label" => "Value", "text" => "72", "state" => "value"},
               %{"kind" => "mark", "label" => "Status", "text" => "Admitted"},
               %{"kind" => "fact", "label" => "When", "at" => "2026-01-02T03:04:05.000006Z"} =
                 at,
               %{"kind" => "fact", "label" => "By", "text" => "Ana"}
             ] = score["rows"]

      assert at["text"] == "2026-01-02 03:04 UTC"
      assert %{"mark" => "proposed"} = income
      assert text(income, "relation") == "Derived from"
      assert text(income, "mark") == "Proposed"
    end

    test "every fact a step gives" do
      step =
        one(%{
          what: "Score",
          mark: :admitted,
          by: "Ana",
          on_behalf_of: "The board",
          summary: "Accepted",
          context: %{region: "north", stage: 2},
          integrity: "Hash matches",
          activity: ["merge", "approve"],
          correlation_id: "c-1"
        })

      facts = for %{"kind" => "fact"} = row <- step["rows"], do: {row["label"], row["text"]}

      assert facts == [
               {"By", "Ana"},
               {"On behalf of", "The board"},
               {"Summary", "Accepted"},
               {"Context", "region: north, stage: 2"},
               {"Integrity", "Hash matches"},
               {"Activity", "merge, approve"},
               {"Correlation", "c-1"}
             ]
    end

    test "a source is asked as the reader, with the address as it was given" do
      test = self()

      answer = fn address, opts ->
        send(test, {:asked, address, opts})
        {:ok, Source.receipt(address)}
      end

      as_of = ~U[2026-01-05 00:00:00Z]
      address = "score/1?x=%20 and #more"
      why(answer, address, tenant: "acme", as_of: as_of, locale: "fr")

      assert_received {:asked, ^address, opts}
      assert Keyword.keys(opts) == [:actor, :tenant, :as_of, :locale]
      assert %{explain: ^answer} = opts[:actor]
      assert [tenant: "acme", as_of: ^as_of, locale: "fr"] = Keyword.delete(opts, :actor)
      refute_received {:asked, _address, _opts}
    end

    test "nothing is asked while nothing is chosen" do
      answer = fn _address, _opts -> flunk("asked") end
      state = Surface.data_model(build(ReceiptUI, actor: %{explain: answer}))["receipt"]["why"]
      assert %{"status" => "none", "address" => "", "steps" => []} = state
      assert words(state) == ["Choose a value to see where it came from."]
    end
  end

  describe "a fact that links" do
    @step %{
      what: "Score",
      mark: :admitted,
      at: ~U[2026-01-02 03:04:05.000006Z],
      by: "Ana",
      activity: "approve",
      correlation_id: "c-1"
    }

    defp links(step), do: for(%{"href" => href} = row <- step["rows"], do: {row["label"], href})

    test "carries the page its source names" do
      step = one(Map.put(@step, :hrefs, %{correlation_id: "/x?ctx%5Brun%5D=1"}))

      assert links(step) == [{"Correlation", "/x?ctx%5Brun%5D=1"}]

      assert %{"kind" => "fact", "text" => "c-1"} =
               Enum.find(step["rows"], &(&1["label"] == "Correlation"))
    end

    test "a moment is never a link" do
      step = one(Map.put(@step, :hrefs, %{at: "/x"}))

      assert links(step) == []

      assert %{"at" => "2026-01-02T03:04:05.000006Z"} =
               Enum.find(step["rows"], &(&1["label"] == "When"))
    end

    test "a blank page, one that is not a text, or none, is no link" do
      for hrefs <- [
            %{activity: ""},
            %{activity: "  "},
            %{activity: 7},
            %{activity: nil},
            "/x",
            nil
          ] do
        assert links(one(Map.put(@step, :hrefs, hrefs))) == [], inspect(hrefs)
      end

      assert links(one(@step)) == []
    end

    test "a link to a fact the step does not give is not drawn" do
      assert links(one(Map.put(@step, :hrefs, %{summary: "/x"}))) == []
    end

    test "a receipt whose steps link nothing is the same as one without hrefs" do
      unlinked = Map.put(@step, :hrefs, %{at: "/x", activity: "", by: 7})

      assert why(with_steps([@step])) == why(with_steps([unlinked]))
    end
  end

  describe "what is not known" do
    test "a step with a gap is unknown, whatever its mark says" do
      reasons = %{
        unreadable: "This step cannot be read.",
        failed: "Reading this step failed.",
        erased: "This step has been erased.",
        not_recorded: "This step was not recorded.",
        archived: "This step has been archived."
      }

      for {kind, reason} <- reasons, mark <- [:admitted, :proposed, :unknown, nil, "admitted"] do
        step = %{what: "Income", mark: mark, gap: %{kind: kind, detail: "Ask the archive."}}
        state = why(with_steps([step]))

        assert [%{"mark" => "unknown", "gap" => gap} = drawn] = state["steps"]
        assert gap == to_string(kind)
        assert text(drawn, "mark") == "Unknown"
        assert text(drawn, "gap") == reason <> " Ask the archive."
        assert state["status"] == "incomplete"
        assert words(state) == ["1 of 1 steps is unknown."]
      end
    end

    test "a gap needs no detail, and no value is drawn beside it" do
      for value <- [nil, {:value, "48,000"}, {:value, ""}] do
        step = one(%{what: "Income", mark: :admitted, value: value, gap: %{kind: :erased}})
        assert text(step, "gap") == "This step has been erased."
        refute text(step, "value")
        refute inspect(step) =~ "48,000"
      end

      step = one(%{what: "Income", value: :masked, gap: %{kind: :unreadable}})
      assert text(step, "value") == @hidden
    end

    test "an unknown step with no gap is counted too" do
      state = why(with_steps([%{what: "A", mark: :admitted}, %{what: "B", mark: :unknown}]))
      assert state["status"] == "incomplete"
      assert words(state) == ["1 of 2 steps is unknown."]
    end

    test "no steps is never a complete receipt" do
      state = why(with_steps([]))
      assert state["status"] == "incomplete"
      assert words(state) == ["No steps are recorded."]
    end
  end

  describe "a step whose sources disagree" do
    @claims [
      %{value: 1200, source: "Rent roll", at: ~U[2026-11-03 09:00:00Z]},
      %{value: Decimal.new("1250.50"), source: "Signed lease"},
      :withheld
    ]

    test "says what each of them says, and is conflicting whatever its mark is" do
      for mark <- [:admitted, :proposed, :unknown, :conflicting] do
        state = why(with_steps([%{what: "Rent", mark: mark, value: {:claims, @claims}}]))

        assert state["status"] == "incomplete"
        assert words(state) == ["The sources of 1 of 1 steps disagree."]

        assert [%{"mark" => "conflicting", "gap" => "", "rows" => rows}] = state["steps"]

        assert [
                 %{"kind" => "value", "state" => "claims", "text" => "3 claims, 1 withheld"},
                 %{
                   "kind" => "claim",
                   "label" => "Rent roll",
                   "text" => "1200 (2026-11-03 09:00 UTC)",
                   "value" => "1200",
                   "at" => "2026-11-03T09:00:00Z",
                   "when" => "2026-11-03 09:00 UTC"
                 },
                 %{
                   "kind" => "claim",
                   "label" => "Signed lease",
                   "text" => "1250.50 (Time not given)"
                 },
                 %{"kind" => "claim", "text" => "1 claim is withheld." <> _} = withheld,
                 %{"kind" => "mark", "text" => "Conflicting"}
               ] = rows

        refute withheld["value"]
      end
    end

    test "is counted apart from one that is not known" do
      steps = [
        %{what: "Rent", mark: :admitted, value: {:claims, @claims}},
        %{what: "Area", mark: :unknown},
        %{what: "Term", mark: :admitted}
      ]

      assert words(why(with_steps(steps))) == [
               "1 of 3 steps is unknown.",
               "The sources of 1 of 3 steps disagree."
             ]
    end

    test "says no claim where there is a gap, and is not read without a list" do
      step = one(%{what: "Rent", value: {:claims, @claims}, gap: %{kind: :erased}})
      assert step["mark"] == "unknown"
      refute inspect(step) =~ "1200"

      for claims <- [nil, %{}, "1200"] do
        state = why(with_steps([%{what: "Rent", mark: :admitted, value: {:claims, claims}}]))
        assert %{"status" => "failed", "steps" => [%{"mark" => "unknown"}]} = state
      end
    end

    test "does not disclose a claim that may not be read" do
      hidden = %Ash.ForbiddenField{field: :rent, type: :attribute, original_value: "7777"}
      step = one(%{what: "Rent", mark: :admitted, value: {:claims, [%{value: hidden}]}})
      assert text(step, "value") == "1 claim, 1 withheld"
      refute inspect(step) =~ "7777"
    end
  end

  describe "values" do
    test "hidden, empty and not given are three things" do
      assert value(:masked) == {"masked", @hidden}

      assert value({:value, %Ash.ForbiddenField{field: :score, type: :attribute}}) ==
               {"masked", @hidden}

      assert value(nil) == {"none", "This step gives no value."}

      for empty <- [nil, "", "  ", []] do
        assert value({:value, empty}) == {"empty", "Empty"}
      end

      assert {"value", "false"} = value({:value, false})
      assert {"value", "0"} = value({:value, 0})
    end

    test "terms are written in words, and what may not be seen is not in them" do
      hidden = %Ash.ForbiddenField{field: :x, type: :attribute, original_value: "secret"}

      assert value({:value, [1, :two, Decimal.new("3.50")]}) == {"value", "1, two, 3.50"}
      assert value({:value, ~D[2026-01-02]}) == {"value", "2026-01-02"}
      assert value({:value, %{"b" => hidden, a: [hidden]}}) == {"value", "a: Hidden, b: Hidden"}

      for odd <- [{1, 2}, self(), <<255>>, [1 | 2], %ReceiptCase{}, %Ash.NotLoaded{field: :x}] do
        assert value({:value, odd}) == {"value", "(a value that cannot be shown)"}
      end
    end
  end

  describe "where it was cut" do
    test "its bounds are said" do
      bounds = %{max_depth: 8, max_steps: 2, depth: 1, step_count: 2}
      state = why({:ok, Source.receipt("score/1", %{cut?: true, bounds: bounds})})
      assert state["status"] == "incomplete"

      assert state["cut"] ==
               "The receipt stops here. There is more that is not shown. " <>
                 "Steps: 2 of at most 2. Levels: 1 of at most 8."
    end

    test "with no bounds, or odd ones, it is still said" do
      for bounds <- [nil, [], %{}, %{step_count: "two"}] do
        state = why({:ok, Source.receipt("score/1", %{cut?: true, bounds: bounds})})
        assert state["cut"] =~ "The receipt stops here."
        assert state["cut"] =~ "Steps: (not given) of at most (not given)."
      end

      state = why({:ok, Map.delete(Source.receipt("score/1", %{cut?: true}), :bounds)})
      assert state["cut"] =~ "(not given)"
    end

    test "a receipt that does not say whether it was cut is not a whole one" do
      whole = Source.receipt("score/1")

      for receipt <- [Map.delete(whole, :cut?), %{whole | cut?: nil}, %{whole | cut?: "no"}] do
        state = why({:ok, receipt})
        assert state["status"] == "incomplete"
        assert state["cut"] == "It is not known whether there is more than this."
      end
    end
  end

  describe "failures" do
    test "{:error, receipt} draws its steps under words that say so" do
      state = why({:error, Source.receipt("score/1")})
      assert state["status"] == "failed"
      assert [_score, _income] = state["steps"]
      assert words(state) == ["This receipt could not be read in full."]
    end

    test "a source that raises, throws, exits or answers something else" do
      answers = [
        fn _, _ -> raise "the password is hunter2" end,
        fn _, _ -> throw(:hunter2) end,
        fn _, _ -> exit(:hunter2) end,
        {:ok, nil},
        {:ok, %{steps: nil}},
        {:ok, %{}},
        {:error, :hunter2},
        Source.receipt("score/1"),
        nil,
        # Read without an error, and cannot be walked.
        {:ok, Source.receipt("score/1", %{steps: [%{what: "A", mark: :admitted} | :hunter2]})}
      ]

      for answer <- answers do
        {state, log} = with_log(fn -> why(answer) end)
        assert %{"status" => "failed", "steps" => [], "address" => "score/1"} = state
        assert words(state) == ["This receipt could not be read."]
        assert log =~ "receipt :why"
        refute inspect(state) =~ "hunter2"
      end
    end

    test "a step that is not one is drawn as a failed step, and the rest are kept" do
      fine = %{what: "Score", mark: :admitted}

      malformed = [
        nil,
        "a step",
        %{},
        %{mark: :admitted},
        %{what: " ", mark: :admitted},
        %{what: "Income"},
        %{what: "Income", mark: :certain},
        %{what: "Income", mark: "admitted"},
        %{what: "Income", mark: :admitted, value: 72},
        %{what: "Income", mark: :admitted, gap: :erased},
        %{what: "Income", mark: :admitted, gap: %{kind: :lost}}
      ]

      for step <- malformed do
        state = why(with_steps([fine, step]))
        assert state["status"] == "failed", inspect(step)

        assert words(state) == [
                 "This receipt could not be read in full.",
                 "1 of 2 steps is unknown."
               ]

        assert [%{"mark" => "admitted"}, %{"mark" => "unknown", "gap" => "failed"} = drawn] =
                 state["steps"]

        assert drawn["title"] in ["Income", "Step 2"]
        assert text(drawn, "gap") == "Reading this step failed."
      end
    end

    test "a receipt for another address, or for none" do
      state = why({:ok, Source.receipt("score/2")})
      assert %{"status" => "incomplete", "address" => "score/1"} = state
      assert words(state) == ["This is the receipt of another value than the one asked for."]

      for receipt <- [
            Source.receipt("x", %{address: nil}),
            Map.delete(Source.receipt("x"), :address)
          ] do
        assert %{"status" => "failed"} = why({:ok, receipt})
      end
    end

    test "a subject that is missing is left out" do
      for label <- [nil, "", %Ash.NotLoaded{field: :x}] do
        state = why({:ok, Source.receipt("score/1", %{subject_label: label})})
        assert state["subject"] in ["", "(a value that cannot be shown)"]
      end

      state = why({:ok, Map.delete(Source.receipt("score/1"), :subject_label)})
      assert %{"status" => "complete", "subject" => ""} = state
    end

    test "an encoder called without the values says that nothing was read" do
      view = AshA2ui.ResolvedView.resolve(ReceiptUI)
      state = Surface.data_model(AshA2ui.Encoder.encode_surface(view, [], []))["receipt"]["why"]
      assert state["status"] == "failed"
      assert words(state) == ["This receipt could not be read."]
    end
  end

  describe "the address" do
    test "is the record the context selects, as it is" do
      require Ash.Query
      address = " score/1 ?&=%2F "
      assert [%Address{id: ^address}] = Address |> Ash.Query.filter(id == ^address) |> Ash.read!()
    end

    test "without one there are no records" do
      require Ash.Query
      assert Ash.read!(Address) == []
      assert Address |> Ash.Query.filter(id in ["a", "b"]) |> Ash.read!() == []
      assert Address |> Ash.Query.filter(is_nil(id)) |> Ash.read!() == []
    end

    test "a record carries it at _receipt_<field>, or an empty list" do
      for {address, expected} <- [
            {"score/1", [%{"address" => "score/1"}]},
            {nil, []},
            {"", []},
            {"  ", []}
          ] do
        Ash.create!(ReceiptCase, %{name: "Acme", score: 72, score_receipt: address})
        [row] = Surface.data_model(build(ReceiptUI, []))["records"]
        assert row["_receipt_score"] == expected
        # The title's, from a calculation the table loads for it.
        assert row["_receipt_name"] == [%{"address" => "case/Acme"}]
        refute Map.has_key?(row, "score_receipt")
        Ets.stop(ReceiptCase)
      end

      for other <- [
            %Ash.ForbiddenField{field: :x, type: :attribute},
            %Ash.NotLoaded{field: :x},
            7
          ] do
        record = %{score_receipt: other}

        assert AshA2ui.Receipt.row_data(%{score: :score_receipt}, record) == %{
                 "_receipt_score" => []
               }
      end
    end
  end

  describe "the admin catalog" do
    setup do
      case = Ash.create!(ReceiptCase, %{name: "Acme", score: 72, score_receipt: "score/1"})
      surface = build(ReceiptUI, catalog: :admin_v1, ctx: %{"case" => case.id})
      %{surface: surface, components: Surface.components_by_id(surface)}
    end

    test "draws a receiptDrawer, a pane in the layout's column", %{components: components} do
      assert %{
               "component" => "receiptDrawer",
               "label" => "Where this came from",
               "receipt" => %{"@path" => "/receipt/why"},
               "presentation" => "pane",
               "closeAction" => %{
                 "label" => "Close",
                 "action" => "context_clear",
                 "context" => %{"context" => "receipt", "contexts" => %{"@path" => "/context"}}
               }
             } = components["receipt_why"]

      assert %{"columns" => [_cases, %{"childIds" => ["receipt_why"]}]} =
               Enum.find(Map.values(components), &(&1["component"] == "splitView"))
    end

    test "and one that opens over the page without a place for it" do
      components = Surface.components_by_id(build(ReceiptDrawerUI, catalog: :admin_v1))
      assert %{"presentation" => "drawer"} = components["receipt_receipt"]
      assert "receipt_receipt" in components["root"]["children"]
    end

    test "a value and a row's title have a button", %{surface: surface, components: components} do
      field = components["detail_case_field_score"]
      path = "/detail/case/_receipt_score/0/address"

      assert field["receipt"] == %{
               "label" => "Receipt for Risk score",
               "action" => "context_select",
               "context" => %{
                 "context" => "receipt",
                 "value" => %{"@path" => path},
                 "contexts" => %{"@path" => "/context"}
               }
             }

      assert field["receiptAddress"] == %{"@path" => path}
      refute Map.has_key?(components["detail_case_field_name"], "receipt")
      assert %{"_receipt_score" => [%{"address" => "score/1"}]} = detail(surface)

      columns = Map.new(components["data_grid"]["columns"], &{&1["path"], &1})
      assert columns["score"]["receiptAddress"] == %{"path" => "_receipt_score/0/address"}
      assert columns["name"]["receiptAddress"] == %{"path" => "_receipt_name/0/address"}

      assert %{"value" => %{"@path" => "_receipt_name/0/address"}} =
               columns["name"]["receipt"]["context"]

      refute Map.has_key?(columns["status"], "receipt")
    end
  end

  defp detail(surface), do: Surface.data_model(surface)["detail"]["case"]

  describe "the basic catalog" do
    test "draws the steps as nested lists, and a way back" do
      components = Surface.components_by_id(build(ReceiptUI, []))

      assert %{"component" => "List", "children" => %{"path" => "/receipt/why/steps"}} =
               components["receipt_why_steps"]

      assert %{"component" => "List", "children" => %{"path" => "rows"}} =
               components["receipt_why_step_rows"]

      assert %{"children" => %{"path" => "/receipt/why/notices"}} =
               components["receipt_why_notices"]

      assert %{"text" => %{"@path" => "/receipt/why/cut"}} = components["receipt_why_cut"]

      assert %{"name" => "context_clear", "context" => %{"context" => "receipt"}} =
               Surface.event(components["receipt_why_close"])
    end

    test "has a button for each value that has an address" do
      for {ui, ids} <- [
            {ReceiptUI,
             %{
               "detail_case_field_score_receipt" => "/detail/case/_receipt_score",
               "record_row_title_receipt" => "_receipt_name",
               "record_row_meta_score_receipt" => "_receipt_score"
             }},
            {ReceiptDrawerUI, %{"table_cell_score_receipt" => "_receipt_score"}}
          ] do
        components = Surface.components_by_id(build(ui, []))

        placed =
          for %{"children" => children} when is_list(children) <- Map.values(components),
              id <- children,
              do: id

        for {id, path} <- ids do
          assert components[id]["children"] == %{"componentId" => id <> "_button", "path" => path}
          assert Enum.count(placed, &(&1 == id)) == 1

          assert %{"name" => "context_select", "context" => context} =
                   Surface.event(components[id <> "_button"])

          assert %{"context" => "receipt", "value" => %{"@path" => "address"}} = context
          assert components[id <> "_text"]["text"] =~ "Receipt for "
        end

        assert Enum.count(components, fn {id, _} ->
                 String.ends_with?(id, "_receipt") and id != "receipt_receipt"
               end) ==
                 map_size(ids)
      end
    end

    test "a surface without a receipt has no /receipt" do
      surface = Info.build_surface(AshA2ui.Test.TimeTravel.PlanUI, authorize?: false)
      refute Map.has_key?(Surface.data_model(surface), "receipt")
    end
  end

  describe "choosing a value" do
    defp handle(name, context, opts \\ []) do
      opts = Keyword.put_new(opts, :authorize?, false)
      ActionHandler.handle(ReceiptUI, Messages.call(name, "receipt_cases", context), opts)
    end

    defp written(messages) do
      for %{"updateDataModel" => %{"path" => "/receipt/why", "value" => value}} <- messages,
          do: value
    end

    test "reads its receipt, and only that context's change does" do
      assert {:ok, messages} =
               handle("context_select", %{"context" => "receipt", "value" => "score/1"})

      assert [%{"status" => "complete", "address" => "score/1"}] = written(messages)

      case = Ash.create!(ReceiptCase, %{name: "Acme", score_receipt: "score/9"})

      assert {:ok, messages} =
               handle("context_select", %{"context" => "case", "value" => case.id})

      assert written(messages) == []

      assert [%{"_receipt_score" => [%{"address" => "score/9"}]}] =
               for(
                 %{"updateDataModel" => %{"path" => "/detail/case", "value" => value}} <- messages,
                 do: value
               )
    end

    test "is read as the reader, in their language" do
      test = self()

      actor = %{
        explain: fn address, opts ->
          send(test, {:asked, opts})
          {:ok, Source.receipt(address)}
        end
      }

      as_of = ~U[2026-01-05 00:00:00Z]
      opts = [actor: actor, tenant: "acme", as_of: as_of, locale: "fr"]
      context = %{"context" => "receipt", "value" => "score/1"}
      assert {:ok, _messages} = handle("context_select", context, opts)
      assert_received {:asked, ^opts}
    end

    test "the same value again is read again" do
      selected = %{"receipt" => %{"value" => "score/1", "label" => "score/1", "search" => ""}}
      context = %{"context" => "receipt", "value" => "score/1", "contexts" => selected}
      assert {:ok, messages} = handle("context_select", context)
      assert [%{"status" => "complete"}] = written(messages)
    end

    test "clearing empties it" do
      selected = %{"receipt" => %{"value" => "score/1", "label" => "score/1", "search" => ""}}

      assert {:ok, messages} =
               handle("context_clear", %{"context" => "receipt", "contexts" => selected})

      assert [%{"status" => "none", "steps" => []}] = written(messages)
    end

    test "a source that fails writes a receipt that says so" do
      actor = %{explain: fn _, _ -> raise "down" end}

      {result, _log} =
        with_log(fn ->
          handle("context_select", %{"context" => "receipt", "value" => "score/1"}, actor: actor)
        end)

      assert {:ok, messages} = result
      assert [%{"status" => "failed"}] = written(messages)
    end
  end

  # `AshA2ui.Field` and `AshA2ui.RowLayout` grow by an optional key only.
  describe "the additive options" do
    test "default to none" do
      assert %AshA2ui.Field{}.receipt == nil
      assert %AshA2ui.RowLayout{}.receipt == nil
    end

    test "are read from the DSL" do
      assert %{score: %{receipt: true}} = AshA2ui.ResolvedView.resolve(ReceiptUI).fields

      assert %{row_layout: %{receipt: {:calc, :case_receipt}}} =
               Enum.find(Info.components(ReceiptUI), &(&1.name == :table))
    end
  end

  describe "does not compile" do
    defmodule NoExplain do
      def marks(_context, _opts), do: []
    end

    defp compile(body) do
      capture_io(:stderr, fn ->
        Code.compile_quoted(
          quote do
            defmodule unquote(
                        Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")
                      ) do
              use AshA2ui.Standalone

              a2ui do
                for_resource ReceiptCase

                context :receipt do
                  resource Address
                  picker false
                end

                unquote(body)
              end
            end
          end
        )
      end)
    end

    defp table(more \\ nil) do
      quote do
        component :table do
          fields [:name, :score, :status]
          unquote(more)
        end
      end
    end

    defp receipt(more \\ nil) do
      quote do
        component :receipt do
          context :receipt
          source Source
          unquote(more)
        end
      end
    end

    defp field(name, receipt) do
      quote do
        field unquote(name) do
          receipt(unquote(receipt))
        end
      end
    end

    defp all(parts), do: {:__block__, [], parts}

    test "what is sound does" do
      for body <- [
            all([table(), receipt()]),
            all([table(), receipt(), field(:score, true), field(:name, {:calc, :case_receipt})]),
            all([
              table(
                quote do
                  row_layout do
                    title :score
                    receipt(true)
                  end
                end
              ),
              receipt()
            ])
          ] do
        assert compile(body) == ""
      end
    end

    test "a receipt without what it needs, or with what it does not take" do
      for {component, message} <- [
            {quote(do: component(:receipt, do: source(Source))), ~r/must declare the `context`/},
            {quote(do: component(:receipt, do: context(:receipt))), ~r/must declare a `source`/},
            {quote do
               component :receipt do
                 context :nope
                 source Source
               end
             end, ~r/context :nope is not a declared context/},
            {quote do
               component :receipt do
                 context :receipt
                 source NoExplain
               end
             end, ~r/does not export explain\/2/},
            {quote do
               component :receipt, :Why do
                 context :receipt
                 source Source
               end
             end, ~r/must be a lowercase identifier/},
            {receipt(quote(do: fields([:name]))), ~r/`fields` is not an option of a :receipt/},
            {receipt(quote(do: window({:hours, 1}))), ~r/is an? (not an )?option of/}
          ] do
        assert compile(all([table(), component])) =~ message
      end
    end

    test "a button with nothing to open, or with two" do
      assert compile(all([table(), field(:score, true)])) =~ ~r/needs a :receipt component/

      layout =
        quote do
          row_layout do
            title :score
            receipt(true)
          end
        end

      assert compile(all([table(layout)])) =~ ~r/needs a :receipt component/

      second =
        quote do
          context :other do
            resource Address
            picker false
          end

          component :receipt, :two do
            context :other
            source Source
          end
        end

      assert compile(all([table(), field(:score, true), receipt(), second])) =~
               ~r/must be over one context, got: :receipt, :other/
    end

    test "an address that is not a public field of the record" do
      for {field, source} <- [
            {field(:status, true), "status_receipt"},
            {field(:score, {:calc, :nope}), "nope"}
          ] do
        assert compile(all([table(), receipt(), field])) =~
                 ~r/reads its address from "#{source}", which is not a public attribute/
      end
    end

    test "a field no record draws, and a title with two receipts" do
      assert compile(
               all([
                 quote(do: component(:table, do: fields([:name]))),
                 receipt(),
                 field(:score, true)
               ])
             ) =~
               ~r/no table or :detail component of the surface draws this field/

      layout =
        quote do
          row_layout do
            title :score
            receipt(true)
          end
        end

      assert compile(all([table(layout), receipt(), field(:score, true)])) =~
               ~r/its title :score declares a `receipt` already/
    end

    test "anything but true or a named field" do
      for receipt <- [false, :name, {:other, :name}] do
        assert_raise Spark.Error.DslError, ~r/receipt/, fn ->
          compile(all([table(), receipt(), field(:score, receipt)]))
        end
      end
    end
  end
end
