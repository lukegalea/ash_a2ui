defmodule AshA2ui.QuietRowsTest do
  @moduledoc """
  A list whose rows are quiet (admin catalog 3.77, ADR 0044): how a row is opened, where the gauge
  of its title is, and a value that says that it has no mark.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Info, Mark, ResolvedView}
  alias AshA2ui.Test.{MarkedValue, QuietRowsUI, SchemaHelper}

  @admin %{role: :admin}
  @reader %{role: :reader}

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
  end

  defp create(attrs), do: Ash.create!(MarkedValue, Map.new(attrs), authorize?: false)

  defp surface(actor) do
    [%{"createSurface" => surface}] = Info.build_surface(QuietRowsUI, actor: actor)
    surface
  end

  defp row(attrs, actor \\ @admin) do
    %{id: id} = create([name: "Harbour"] ++ attrs)
    Enum.find(surface(actor)["dataModel"]["records"], &(&1["id"] == id))
  end

  defp grid do
    Enum.find(surface(@admin)["components"], &(&1["component"] == "dataGrid"))
  end

  describe "the button of a row" do
    test "has the host's words, its icon in their place, and is seen while it has the focus" do
      assert %{"iconPosition" => "only", "icon" => "chevron_right", "shown" => "focus"} =
               grid()["rowClick"]

      assert row([])["_primary_label"] == "Show its history"
      # It is the act that selects the row, and is there once.
      assert grid()["rowClick"]["action"] == "context_select"
      refute Enum.any?(grid()["rowActions"], &(&1["action"] == "context_select"))
    end

    test "is valid in the catalog" do
      catalog = "priv/a2ui/admin_v1/catalog.json" |> File.read!() |> Jason.decode!()
      assert SchemaHelper.validate_catalog_component(catalog, "dataGrid", grid()) == :ok
    end

    test "says nothing of when it is seen where nothing was declared" do
      [%{"createSurface" => %{"components" => components}}] =
        Info.build_surface(AshA2ui.Test.SubmissionSelectUI, authorize?: false)

      refute Enum.any?(components, &(is_map(&1["rowClick"]) and &1["rowClick"]["shown"]))
    end
  end

  describe "the gauges of a title" do
    test "are said to be at the foot on its column alone" do
      assert %{"name" => "foot"} ==
               for(
                 %{"gaugePlace" => place, "path" => path} <- grid()["columns"],
                 into: %{},
                 do: {path, place}
               )
    end

    test "need a gauge, and a row or a card" do
      without = quote(do: gauges(:foot))

      assert compile([display: :rows], without) =~
               "its title has no `assurance` and no `disagreement` to draw there"

      with_gauge =
        quote(
          do:
            (
              disagreement({:calc, :name_disagreement})
              gauges(:foot)
            )
        )

      assert compile([], with_gauge) =~ "needs `display :rows` or `display :cards`"
      assert compile([display: :rows], with_gauge) == ""
      assert compile([display: :cards], with_gauge) == ""
    end
  end

  describe "a value that has no mark" do
    test "says so itself, as a title or as a field" do
      row = row(name_mark: "none", score: 1, score_mark: "none")

      assert row["_mark_name"] == %{"mark" => "none", "label" => ""}
      assert row["_mark_score"] == %{"mark" => "none", "label" => ""}
      assert row(name_mark: "stale")["_mark_name"]["mark"] == "stale"
    end

    test "is unknown where nothing was said, or something else" do
      for said <- [nil, "", "None", "no", "nothing"] do
        assert row(name_mark: said)["_mark_name"]["mark"] == "unknown"
      end
    end

    test "does not tell what the reader may not see" do
      assert row(income: 1)["_mark_status"]["mark"] == "none"
      assert row([income: 1], @reader)["_mark_status"]["mark"] == "unknown"
      assert row([income: 99], @reader)["_mark_status"]["mark"] == "unknown"
    end

    test "cannot be declared for every value" do
      assert compile([display: :rows], quote(do: mark(:none))) =~ "invalid value for :mark option"
      refute Mark.valid?(:none)
    end

    test "keeps what the host calls another mark" do
      sources = %{
        {:mark, :score} => {:calc, :score_mark},
        {:mark_words, :score} => [stale: "Old"]
      }

      data =
        &Mark.data(sources, struct(MarkedValue, score: 1, score_mark: &1), %{"score" => 1}, nil)

      assert data.("none")["_mark_score"] == %{"mark" => "none", "label" => ""}
      assert data.("stale")["_mark_score"]["label"] == "Stale: Old"
    end
  end

  test "an import says what a composed surface cannot have" do
    {:ok, _spec, rejections} = Importer.import(QuietRowsUI)
    said = inspect(rejections)
    for option <- ["gauges", "shown", "icon_position"], do: assert(said =~ option)
  end

  test "the basic catalog draws an empty word" do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :basic)
    create(name: "Harbour", name_mark: "none")
    view = ResolvedView.resolve(QuietRowsUI)
    assert view.surface_id == "quiet_rows"
    assert [%{"_mark_name" => %{"label" => ""}}] = surface(@admin)["dataModel"]["records"]
  end

  defp compile(options, layout) do
    name = Module.concat(__MODULE__, "Case#{System.unique_integer([:positive])}")
    options = for {option, value} <- options, do: {option, [], [value]}

    Warnings.capture(fn ->
      Code.compile_quoted(
        quote do
          defmodule unquote(name) do
            use AshA2ui.Standalone

            a2ui do
              for_resource unquote(MarkedValue)

              component :table do
                fields [:name, :score]
                unquote({:__block__, [], options})

                row_layout do
                  title :name
                  unquote(layout)
                end
              end
            end
          end
        end
      )
    end)
  rescue
    error -> Exception.message(error)
  end
end
