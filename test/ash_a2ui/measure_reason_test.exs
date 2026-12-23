defmodule AshA2ui.MeasureReasonTest do
  @moduledoc """
  What a record says of a measure that it does not have (ADR 0048): its words follow "not
  known" and never replace it, and its reader is told nothing that they may not see. And a
  record whose `evidence` is `:none`, which has no mark.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixture is a
  # shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Info, Mark}
  alias AshA2ui.Test.{Asked, AskedMatrixUI, AskedUI, PseudoLocale, SchemaHelper, Surface}

  @admin %{role: :admin}
  @reader %{role: :reader}
  @unmeasured %{"value" => nil, "label" => "Disagreement: not known"}
  @untested %{"value" => nil, "label" => "Assurance: not known"}
  @unmarked %{"mark" => "none", "label" => ""}
  @unknown %{"mark" => "unknown", "label" => "Unknown"}
  @why "No candidates yet"

  setup do
    Ets.stop(Asked)
    on_exit(fn -> Ets.stop(Asked) end)
  end

  defp build(values, opts) do
    {ui, opts} = Keyword.pop(opts, :ui, AskedUI)
    Ets.stop(Asked)
    values = Map.merge(%{name: "Gauge", topic: "Visits"}, values)
    %{id: id} = Ash.create!(Asked, values, authorize?: false)

    state = %{"asked" => %{"search" => "", "value" => id, "label" => "Gauge"}}
    opts = Keyword.merge([actor: @admin, catalog: :admin_v1, context_state: state], opts)
    surface = Info.build_surface(ui, opts)
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    SchemaHelper.assert_valid_agent_messages(surface, catalogs: catalogs)
    surface
  end

  defp row(values, opts \\ []),
    do: values |> build(opts) |> Surface.data_model() |> Map.fetch!("records") |> hd()

  defp card(values),
    do: values |> build([]) |> Surface.data_model() |> get_in(["detail", "asked"])

  describe "why a measure is not known" do
    test "follows that it is not, in a list and on a card" do
      for record <- [&row/1, &card/1] do
        assert record.(%{why_no_split: @why})["_disagreement_name"] ==
                 %{"value" => nil, "label" => "Disagreement: not known. No candidates yet"}

        assert record.(%{sealed: "Closed"})["_assurance_topic"] ==
                 %{"value" => nil, "label" => "Assurance: not known. Closed"}
      end
    end

    test "is not said where the record says nothing" do
      for why <- [nil, "", "  "] do
        row = row(%{why_no_split: why, sealed: why})
        assert row["_disagreement_name"] == @unmeasured
        assert row["_assurance_topic"] == @untested
      end
    end

    test "is not said of a number that is there" do
      row = row(%{split: 0.0, why_no_split: @why, passed: 0, sealed: "Closed"})
      assert row["_disagreement_name"] == %{"value" => 0.0, "label" => "Disagreement: 0%"}
      assert row["_assurance_topic"] == %{"value" => 0, "label" => "Assurance: 0 of 5"}
    end

    test "is not said of one that is no answer, whose reason is another" do
      row = row(%{split: 1.7, why_no_split: @why, passed: 9, sealed: "Closed"})
      assert row["_disagreement_name"] == @unmeasured
      assert row["_assurance_topic"] == @untested
    end

    test "does not make it look known, whatever it says" do
      assert row(%{why_no_split: "0%"})["_disagreement_name"] ==
               %{"value" => nil, "label" => "Disagreement: not known. 0%"}
    end

    test "tells the reader nothing that they may not see" do
      # The reason is computed from a field that is for admins.
      assert row(%{sealed: "Closed"}, actor: @reader)["_assurance_topic"] == @untested

      # The number is, and whether there is one is not told either.
      for values <- [%{weight: 0.4}, %{}] do
        row = row(Map.put(values, :why_no_split, @why), actor: @reader)
        assert row["_disagreement_topic"] == @unmeasured
      end
    end

    test "is not said of a value that may not be seen, or that nothing read" do
      sources = %{
        {:disagreement, :name} => {:calc, :split},
        {:disagreement_empty_text, :name} => {:calc, :why_no_split}
      }

      record = struct(Asked, name: "Gauge", split: nil, why_no_split: @why)
      masked = %{"name" => "Hidden", "_masked" => %{"name" => "Hidden"}}
      data = &Mark.data(sources, record, &1, nil, fn _field -> &2 end)["_disagreement_name"]

      assert data.(%{"name" => "Gauge"}, false)["label"] =~ @why
      assert data.(%{"name" => "Gauge"}, true) == @unmeasured
      assert data.(masked, false) == @unmeasured

      # Words that are only a space, and what is no text.
      for why <- ["", " \n ", :pending, 3] do
        row = Mark.data(sources, %{record | why_no_split: why}, %{"name" => "Gauge"}, nil)
        assert row["_disagreement_name"] == @unmeasured
      end

      unread = %{record | split: %Ash.NotLoaded{}}

      assert Mark.data(sources, unread, %{"name" => "Gauge"}, nil)["_disagreement_name"] ==
               @unmeasured
    end

    test "stands in the sentence of the reader's language" do
      label =
        row(%{why_no_split: @why}, gettext_fn: {PseudoLocale, :translate}, locale: "pseudo")[
          "_disagreement_name"
        ]["label"]

      assert label == "⟦Disagreement: not known. No candidates yet⟧"
    end

    test "is in the basic catalog too" do
      assert row(%{why_no_split: @why}, catalog: :basic)["_disagreement_name"]["label"] =~ @why
    end

    test "is under the cells of a matrix that have the measure of the field" do
      values = %{rests_on: "stale", why_no_split: @why}
      data = values |> build(ui: AskedMatrixUI) |> Surface.data_model()
      [%{"cells" => [_heading, cell]}] = data["_matrix_table"]["rows"]

      assert cell["disagreement"] == %{
               "value" => nil,
               "label" => "Disagreement: not known. #{@why}"
             }
    end

    test "is for a field that has the measure, from a public field of the record" do
      measure = quote(do: disagreement({:calc, :split}))
      why = &quote(do: disagreement_empty_text({:calc, unquote(&1)}))

      assert compile([measure, why.(:why_no_split)]) == ""
      assert compile([why.(:why_no_split)]) =~ "where it has no `disagreement`"

      assert compile([measure, why.(:nothing)]) =~
               ~r/the disagreement_empty_text of :name is\s+read from :nothing/

      assert compile([measure, quote(do: disagreement_empty_text("None"))]) =~
               "invalid value for :disagreement_empty_text option"

      assert compile([quote(do: assurance_empty_text({:calc, :why_no_split}))]) =~
               "where it has no `assurance`"
    end

    test "is nothing that a matrix has to declare again for its cells" do
      measure = quote(do: disagreement({:calc, :split}))
      why = quote(do: disagreement_empty_text({:calc, :why_no_split}))

      matrix =
        quote do
          component :table do
            fields [:name, :topic, :rests_on]
            display :matrix
            row_field :name
            column_field :topic
            cell_field :rests_on
            cell_disagreement {:calc, :split}
          end
        end

      assert compile([measure, why], :rests_on, matrix) == ""
    end

    test "is what an import reports, since a composed surface cannot have it" do
      assert {:ok, _spec, rejections} = Importer.import(AskedUI)
      said = inspect(rejections)

      for option <- ["assurance_empty_text", "disagreement_empty_text"],
          do: assert(said =~ option)
    end
  end

  describe "evidence that is :none" do
    test "leaves a title, a field and a cell without a mark" do
      row = row(%{rests_on: "none", weight: 0.1})
      assert row["_mark_name"] == @unmarked
      assert row["_mark_topic"] == @unmarked

      data = %{rests_on: "none"} |> build(ui: AskedMatrixUI) |> Surface.data_model()
      [%{"cells" => [_heading, cell]}] = data["_matrix_table"]["rows"]
      assert cell["mark"] == @unmarked
    end

    test "has to be said" do
      for said <- [nil, "", "None", "no", "nothing"],
          do: assert(row(%{rests_on: said})["_mark_name"] == @unknown)

      assert %{"mark" => "stale", "evidence" => "stale"} =
               row(%{rests_on: "stale"})["_mark_name"]
    end

    test "does not tell what the reader may not see" do
      for weight <- [0.1, 0.9],
          do: assert(row(%{weight: weight}, actor: @reader)["_mark_topic"] == @unknown)
    end

    test "is not said of a value that may not be seen" do
      masked = %{"name" => "Hidden", "_masked" => %{"name" => "Hidden"}}
      record = struct(Asked, name: "Gauge", rests_on: :none)
      sources = %{{:mark, :name} => {:evidence, :rests_on}}
      assert Mark.data(sources, record, %{"name" => "Gauge"}, nil)["_mark_name"] == @unmarked
      assert Mark.data(sources, record, masked, nil)["_mark_name"] == @unknown
    end

    test "is no state, and one value has no mark and evidence" do
      evidence = quote(do: evidence({:calc, :rests_on}))

      assert compile([evidence, quote(do: mark_words(none: "Fine"))]) =~
               "has a word for :none, which this field never says"

      assert compile([evidence, quote(do: mark({:calc, :rests_on}))]) =~
               "declares `mark` and `evidence`"
    end
  end

  defp compile(options, field \\ :name, component \\ nil) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

    component =
      component ||
        quote do
          component :table do
            fields [:name, :topic]
          end
        end

    capture_io(:stderr, fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(Asked)

              field unquote(field) do
                (unquote_splicing(options))
              end

              unquote(component)
            end
          end
        end
      )
    end)
  rescue
    error -> Exception.message(error)
  end
end
