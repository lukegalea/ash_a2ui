defmodule AshA2ui.GaugeTest do
  @moduledoc """
  How far a value was tested and how far its sources disagree (admin catalog
  3.64): what each number says, and that one that is not known is never 0.
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixtures
  # are shared ETS tables.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.{Dynamic, Gauge, Info, ResolvedView}
  alias AshA2ui.Test.{GaugedValuesUI, MarkedLease, MarkedValue, SchemaHelper, Surface}

  @admin %{role: :admin}
  @untested %{"value" => nil, "label" => "Assurance: not known"}
  @unmeasured %{"value" => nil, "label" => "Disagreement: not known"}

  setup do
    Ets.stop(MarkedValue)
    on_exit(fn -> Ets.stop(MarkedValue) end)
  end

  defp build(opts) do
    opts = Keyword.put_new(opts, :actor, @admin)
    messages = Info.build_surface(GaugedValuesUI, opts)
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()

    Enum.each(messages, &SchemaHelper.assert_valid_agent_message(&1, catalogs: catalogs))
    messages
  end

  defp row(values, opts \\ []) do
    Ets.stop(MarkedValue)
    Ash.create!(MarkedValue, Map.put_new(values, :name, "a"), authorize?: false)
    [message] = build(opts)
    [row] = Surface.data_model(message)["records"]
    row
  end

  test "assurance is how many of five steps the value has passed" do
    for passed <- 0..5 do
      assert row(%{score: 7, score_assurance: passed})["_assurance_score"] ==
               %{"value" => passed, "label" => "Assurance: #{passed} of 5"}
    end
  end

  test "disagreement is from none to all, and only says so of none and of all" do
    for {value, percent} <- [
          {0, 0},
          {0.0, 0},
          {0.001, 1},
          {0.454, 45},
          {0.999, 99},
          {1.0, 100},
          {1, 100}
        ] do
      assert row(%{score: 7, score_disagreement: value})["_disagreement_score"] ==
               %{"value" => value, "label" => "Disagreement: #{percent}%"}
    end
  end

  test "a number that is no answer is not known, and never 0" do
    for said <- [nil, -1, 6, 2.5, "3", :three, true, %Ash.NotLoaded{}, {:error, :timeout}],
        do: assert(Gauge.normalize(:assurance, said) == nil)

    for said <- [nil, -0.1, 1.1, 45, "0.4", true, %Ash.ForbiddenField{}, {:error, :timeout}],
        do: assert(Gauge.normalize(:disagreement, said) == nil)

    row = row(%{score: 7, score_assurance: 6, score_disagreement: "0.4"})
    assert row["_assurance_score"] == @untested
    assert row["_disagreement_score"] == @unmeasured
  end

  test "neither changes the mark" do
    row = row(%{score: 7, score_mark: "proposed", score_assurance: 5, score_disagreement: 0.0})
    assert row["_mark_score"]["mark"] == "proposed"
    assert row(%{score: 7, score_assurance: 5})["_mark_score"]["mark"] == "unknown"
  end

  test "the numbers of a value the reader may not see are not known" do
    view = ResolvedView.resolve(GaugedValuesUI)
    hidden = %Ash.ForbiddenField{field: :score, type: :attribute, original_value: 7}
    record = %MarkedValue{score: hidden, score_assurance: 5, score_disagreement: 0.2}
    row = ResolvedView.record_values(view, record, [:score])
    row = ResolvedView.put_marks(row, view, record, [:score])
    assert row["_assurance_score"] == @untested
    assert row["_disagreement_score"] == @unmeasured
  end

  test "a number computed from a field the reader may not see does not tell what it holds" do
    for {income, passed, apart} <- [{99, 5, 0.9}, {1, 1, 0.1}] do
      seen = row(%{income: income})
      assert seen["_assurance_band"]["value"] == passed
      assert seen["_disagreement_band"]["value"] == apart

      hidden = row(%{income: income}, actor: %{role: :reader})
      assert hidden["_assurance_band"] == @untested
      assert hidden["_disagreement_band"] == @unmeasured
    end
  end

  test "a title has its own" do
    assert row(%{name_assurance: 2})["_assurance_name"]["value"] == 2
  end

  test "the words are the reader's" do
    assert row(%{score: 7, score_assurance: 3},
             locale: "fr",
             gettext_fn: {__MODULE__, :french}
           )["_assurance_score"]["label"] == "Vérifié : 3 sur 5"
  end

  def french("Assurance: %{passed} of %{steps}", bindings, "fr"),
    do: "Vérifié : #{bindings[:passed]} sur #{bindings[:steps]}"

  def french(text, _bindings, "fr"), do: text

  describe "the admin catalog" do
    test "binds them in a column, on a card and in the record panel, beside the mark" do
      value = Ash.create!(MarkedValue, %{name: "a", score: 7}, authorize?: false)
      opts = [actor: @admin, catalog: :admin_v1]
      state = Info.context_state_for(GaugedValuesUI, %{"value" => value.id}, opts)
      components = Surface.components_by_id(build(opts ++ [context_state: state]))

      grid = Enum.find(Map.values(components), &(&1["component"] == "dataGrid"))
      score = Enum.find(grid["columns"], &(&1["path"] == "score"))
      assert score["mark"] == %{"path" => "_mark_score"}
      assert score["assurance"] == %{"path" => "_assurance_score"}
      assert score["disagreement"] == %{"path" => "_disagreement_score"}

      name = Enum.find(grid["columns"], &(&1["path"] == "name"))
      assert name["assurance"] == %{"path" => "_assurance_name"}
      refute name["disagreement"] || name["mark"]

      for {id, base} <- [
            {"detail_facts_field_score", "/detail/value/"},
            {"field_display_score", "/ui/panel/record/"}
          ] do
        assert components[id]["assurance"] == %{"@path" => "#{base}_assurance_score"}
        assert components[id]["disagreement"] == %{"@path" => "#{base}_disagreement_score"}
      end
    end

    test "has the words for a change that is not saved, and keeps an empty value's card row" do
      components = Surface.components_by_id(build(catalog: :admin_v1))
      field = components["detail_facts_field_score"]
      assert field["assuranceUnsaved"] == "Assurance: not known"
      assert field["disagreementUnsaved"] == "Disagreement: not known"
      refute field["hideWhenEmpty"]
    end
  end

  test "the basic catalog says them in words" do
    texts = for {_id, c} <- Surface.components_by_id(build([])), do: c["text"]

    for channel <- ["mark", "assurance", "disagreement"],
        do: assert(%{"@path" => "_#{channel}_score/label"} in texts)
  end

  test "a composed surface can only show the value's own" do
    for option <- ["assurance", "disagreement"] do
      resolve = fn calc ->
        Dynamic.resolve(
          %{
            "resource" => "MarkedValue",
            "components" => [%{"kind" => "table", "fields" => ["name", "score"]}],
            "fields" => [%{"name" => "score", option => %{"calc" => calc}}]
          },
          surface_id: "s",
          allowlist: Dynamic.allowlist([MarkedValue])
        )
      end

      assert {:ok, _surface} = resolve.("score_#{option}")
      assert {:error, [%{message: message}]} = resolve.("band_#{option}")
      assert message =~ "only show the value's own #{option}, from score_#{option}"
    end
  end

  describe "does not compile" do
    defp compile(parts, resource \\ MarkedValue) do
      name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")

      capture_io(:stderr, fn ->
        Code.compile_quoted(
          quote do
            defmodule unquote(name) do
              use AshA2ui.Standalone

              a2ui do
                for_resource unquote(resource)
                unquote({:__block__, [], parts})
              end
            end
          end
        )
      end)
    end

    defp table(more \\ nil) do
      quote do
        component :table do
          fields [:name]
          unquote(more)
        end
      end
    end

    defp field(name, option, source) do
      quote do
        field unquote(name) do
          unquote(option)({:calc, unquote(source)})
        end
      end
    end

    test "a number that cannot be read, that nothing draws, or that tells of a hidden field" do
      for option <- [:assurance, :disagreement] do
        assert compile([table(), field(:name, option, :name_assurance)]) == ""

        assert compile([table(), field(:name, option, :nope)]) =~
                 "the #{option} of :name is read from :nope, which is not a public attribute"

        assert compile([table(), field(:score, option, :score_assurance)]) =~
                 "surface draws this field"

        assert compile([table(), field(:name, option, :direct)], MarkedLease) =~
                 "A field policy can hide"
      end
    end

    test "a place that draws the value without it" do
      matrix =
        quote do
          component :table, :grid do
            fields [:name]
            display :matrix
          end
        end

      assert compile([matrix, field(:name, :assurance, :name_assurance)]) =~
               ~r/declares a `assurance`, and a :matrix table that does not declare the same/
    end

    test "a title with two of the same, and one with each of them does" do
      layout = fn option ->
        quote do
          row_layout do
            title :name
            unquote(option)({:calc, :name_assurance})
          end
        end
      end

      assert compile([table(layout.(:assurance)), field(:name, :assurance, :name_assurance)]) =~
               "its title :name declares a `assurance` already"

      assert compile([table(layout.(:assurance)), field(:name, :disagreement, :name_assurance)]) ==
               ""
    end
  end
end
