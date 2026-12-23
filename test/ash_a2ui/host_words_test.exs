defmodule AshA2ui.HostWordsTest do
  @moduledoc """
  The mark beside a title, the names of the steps of an assurance and the words of a matrix for a
  yes and a no (admin catalog 3.81, ADR 0047): what goes to the wire, what says nothing more than
  it did, and what does not compile.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixtures are
  # shared ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Gauge, Info}
  alias AshA2ui.Gettext.Metadata
  alias AshA2ui.Test.{HostWordsMatrixUI, HostWordsUI, MarkedResult, MarkedValue}
  alias AshA2ui.Test.{PseudoLocale, QuietRowsUI, SchemaHelper, Surface}

  @admin %{role: :admin}
  @steps ["Read", "Parsed", "Property", "Proved", "Signed"]

  setup do
    for resource <- [MarkedValue, MarkedResult], do: Ets.stop(resource)
    on_exit(fn -> for resource <- [MarkedValue, MarkedResult], do: Ets.stop(resource) end)
  end

  defp build(ui, opts \\ []) do
    [message] = Info.build_surface(ui, [actor: @admin, catalog: :admin_v1] ++ opts)
    SchemaHelper.assert_valid_agent_message(message, catalogs: SchemaHelper.admin_catalogs())
    message
  end

  defp row(values, opts \\ []) do
    Ets.stop(MarkedValue)
    Ash.create!(MarkedValue, Map.put_new(values, :name, "Harbour"), authorize?: false)
    [row] = HostWordsUI |> build(opts) |> Surface.data_model() |> Map.fetch!("records")
    row
  end

  describe "the mark beside a title" do
    defp columns(ui) do
      %{"createSurface" => %{"components" => components}} = build(ui)
      Enum.find(components, &(&1["component"] == "dataGrid"))["columns"]
    end

    test "is said on its column alone, and the mark keeps its word" do
      assert for(
               %{"markPlace" => place, "path" => path} <- columns(HostWordsUI),
               do: {path, place}
             ) ==
               [{"name", "beside"}]

      assert row(%{name_mark: "stale"})["_mark_name"] == %{"mark" => "stale", "label" => "Stale"}
    end

    test "is said of no other list" do
      refute Enum.any?(columns(QuietRowsUI), &Map.has_key?(&1, "markPlace"))
    end
  end

  describe "the steps of an assurance" do
    test "are named where the value passed one" do
      for {name, passed} <- Enum.with_index(@steps, 1) do
        assert row(%{score: 7, score_assurance: passed})["_assurance_score"] ==
                 %{"value" => passed, "label" => "#{passed} of 5: #{name}"}
      end
    end

    test "are not where it passed none, or nobody knows" do
      assert row(%{score: 7, score_assurance: 0})["_assurance_score"]["label"] ==
               "Assurance: 0 of 5"

      for said <- [nil, 6, "3"] do
        assert row(%{score: 7, score_assurance: said})["_assurance_score"] ==
                 %{"value" => nil, "label" => "Assurance: not known"}
      end
    end

    test "are those of the title of a row too" do
      assert row(%{name_assurance: 3})["_assurance_name"]["label"] == "3 of 5: Property"
    end

    test "leave the other measure as it was" do
      assert Gauge.label(:disagreement, 1.0, nil, @steps) == "Disagreement: 100%"
    end
  end

  describe "the words of a matrix for a yes and a no" do
    defp cells(opts \\ []) do
      for {candidate, holds} <- [{"a", true}, {"b", false}, {"c", nil}],
          do:
            Ash.create!(MarkedResult, %{case_name: "x", candidate: candidate, holds: holds},
              authorize?: false
            )

      grid =
        HostWordsMatrixUI |> build(opts) |> Surface.data_model() |> Map.fetch!("_matrix_rules")

      for %{"cells" => cells} <- grid["rows"], cell <- cells, do: {cell["sign"], cell["text"]}
    end

    test "are the host's, and what is not known keeps its own" do
      cells = cells()

      assert for({sign, text} when sign != nil <- cells, do: {sign, text}) |> Enum.sort() == [
               {"no", "Does not hold"},
               {"yes", "Holds"}
             ]

      assert {nil, "Not known"} in cells
    end
  end

  test "the words are translated, and collected to be" do
    opts = [gettext_fn: {PseudoLocale, :translate}, locale: "pseudo"]

    assert row(%{score: 7, score_assurance: 3}, opts)["_assurance_score"]["label"] ==
             "⟦3 of 5: ⟦Property⟧⟧"

    said = for {_context, id} <- Metadata.surface_messages(HostWordsUI), do: id
    assert @steps -- said == []
    said = for {_context, id} <- Metadata.surface_messages(HostWordsMatrixUI), do: id
    assert ["Holds", "Does not hold"] -- said == []
  end

  test "an import says what a composed surface cannot have" do
    assert {:ok, _spec, rejections} = Importer.import(HostWordsUI)
    for option <- ["mark_place", "assurance_steps"], do: assert(inspect(rejections) =~ option)
    assert {:ok, _spec, rejections} = Importer.import(HostWordsMatrixUI)
    assert inspect(rejections) =~ "cell_sign_words"
  end

  describe "does not compile" do
    test "a mark beside a title that has none" do
      assert table([:title], quote(do: mark_place(:beside))) =~
               "its title has no `mark` and no `evidence` to draw there"

      assert table(
               [:title],
               quote(
                 do:
                   (
                     mark(:stale)
                     mark_place(:beside)
                   )
               )
             ) == ""

      assert table([:title], quote(do: mark_place(:over))) =~ "mark_place"
    end

    test "steps that are not five names" do
      said = ~r/the names of its 5 steps,\s+one for each/

      for names <- [
            ["Read"],
            @steps ++ ["Sold"],
            ["Read", "Read", "Property", "Proved", "Signed"],
            ["Read", " ", "Property", "Proved", "Signed"]
          ],
          do: assert(field(assurance: {:calc, :score_assurance}, assurance_steps: names) =~ said)

      assert field(assurance_steps: @steps) =~ ~r/an `assurance`, which\s+it does not declare/
      assert field(assurance: {:calc, :score_assurance}, assurance_steps: @steps) == ""
    end

    test "words for a sign that mislead, or are not two" do
      for words <- [
            [yes: "Holds"],
            [yes: "Holds", no: " holds "],
            [yes: "Holds", no: " "],
            [yes: "No", no: "Yes"],
            [yes: "Not known", no: "No"],
            [yes: "Holds", no: "Not known"],
            [yes: "Holds", no: "Does not", maybe: "May"],
            [yes: "Holds", no: 0]
          ],
          do: assert(matrix(cell_sign: :yes_no, cell_sign_words: words) =~ "neither is the word")

      good = [yes: "Holds", no: "Does not hold"]
      assert matrix(cell_sign: :yes_no, cell_sign_words: good) == ""
      assert matrix(cell_sign_words: good) =~ "are the words of a cell_sign"
      assert matrix([cell_sign_words: good], :list) =~ "only supported with display :matrix"
    end
  end

  defp field(options) do
    compile(
      MarkedValue,
      quote do
        field :score do
          (unquote_splicing(calls(options)))
        end

        component :table do
          fields [:name, :score]
        end
      end
    )
  end

  defp table([:title], layout) do
    compile(
      MarkedValue,
      quote do
        component :table do
          fields [:name, :score]
          display :rows

          row_layout do
            title :name
            unquote(layout)
          end
        end
      end
    )
  end

  defp matrix(options, display \\ :matrix) do
    places =
      if display == :matrix,
        do: [row_field: :case_name, column_field: :candidate, cell_field: :holds],
        else: []

    compile(
      MarkedResult,
      quote do
        component :table do
          fields [:case_name, :candidate, :holds]
          unquote_splicing(calls([display: display] ++ places ++ options))
        end
      end
    )
  end

  defp calls(options),
    do: for({option, value} <- options, do: {option, [], [Macro.escape(value)]})

  defp compile(resource, parts) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

    capture_io(:stderr, fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(resource)
              unquote(parts)
            end
          end
        end
      )
    end)
  rescue
    error -> Exception.message(error)
  end
end
