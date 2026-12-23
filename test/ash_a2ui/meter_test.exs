defmodule AshA2ui.MeterTest do
  @moduledoc """
  A value against its limit (admin catalog 3.67): what each record says, and that
  a value or a limit that is not known is neither 0 nor "no limit".
  """

  # Not async: capture_io(:stderr) captures a global device, and the fixture is a
  # shared ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Ash.DataLayer.Ets
  alias AshA2ui.Dynamic.Importer
  alias AshA2ui.{Info, Meter, ResolvedView}
  alias AshA2ui.Test.{MarkedLease, MeteredBudget, MeteredBudgetUI, SchemaHelper, Surface}

  @admin %{role: :admin}
  @reader %{role: :reader}
  @unknown %{
    "state" => "unknown",
    "tone" => "neutral",
    "words" => "Share of the limit: not known",
    "text" => "Share of the limit: not known",
    "label" => "Share of the limit: not known"
  }

  setup do
    Ets.stop(MeteredBudget)
    on_exit(fn -> Ets.stop(MeteredBudget) end)
  end

  defp build(opts) do
    messages = Info.build_surface(MeteredBudgetUI, Keyword.put_new(opts, :actor, @reader))
    catalogs = if opts[:catalog] == :admin_v1, do: SchemaHelper.admin_catalogs()
    Enum.each(messages, &SchemaHelper.assert_valid_agent_message(&1, catalogs: catalogs))
    messages
  end

  defp budget!(values),
    do: Ash.create!(MeteredBudget, Map.put_new(values, :name, "a"), authorize?: false)

  defp row(values, opts \\ []) do
    Ets.stop(MeteredBudget)
    budget!(values)
    [message] = build(opts)
    [row] = Surface.data_model(message)["records"]
    row
  end

  defp spent(values, opts \\ []), do: row(values, opts)["_meter_spent"]

  describe "a value" do
    test "within its limit says how much that is" do
      assert spent(%{spent: 4200, budget: 5000}) == %{
               "state" => "within",
               "value" => 4200,
               "maximum" => 5000,
               "tone" => "neutral",
               "words" => "of {maximum}",
               "text" => "{value} of {maximum}",
               "label" => "of 5000"
             }

      for {spent, budget} <- [{5000, 5000}, {"5000.00", 5000}, {-50, 5000}, {0, 0}],
          do: assert(spent(%{spent: spent, budget: budget})["state"] == "within")
    end

    test "of 0 was measured" do
      assert %{"state" => "within", "value" => 0, "label" => "of 5000"} =
               spent(%{spent: 0, budget: 5000})
    end

    test "over its limit says by how much" do
      assert spent(%{spent: "6250.50", budget: "5000.25"}) == %{
               "state" => "over",
               "value" => 6250.5,
               "maximum" => 5000.25,
               "over" => 1250.25,
               "tone" => "danger",
               "words" => "over {maximum} by {over}",
               "text" => "{value}, over {maximum} by {over}",
               "label" => "over 5000.25 by 1250.25"
             }

      assert %{"state" => "over", "over" => 0.01} = spent(%{spent: "5000.01", budget: 5000})
      assert %{"state" => "over"} = spent(%{spent: 1, budget: 0})
    end

    test "without a limit says so, where its record does" do
      assert spent(%{spent: 4200, uncapped: true}) == %{
               "state" => "unlimited",
               "value" => 4200,
               "tone" => "neutral",
               "words" => "no limit",
               "text" => "{value}, no limit",
               "label" => "no limit"
             }
    end

    test "of any kind of number" do
      assert %{"state" => "within", "value" => 3, "maximum" => 4} =
               row(%{hours: 3, margin: 2}, actor: @admin)["_meter_hours"]

      assert %{"value" => 0.25, "maximum" => 0.5, "label" => "of 0.5", "tone" => "info"} =
               row(%{share: 0.25, anything: 0.5}, actor: @admin)["_meter_share"]
    end
  end

  describe "not known, and neither 0 nor without a limit, is" do
    test "a value or a limit that nobody gave" do
      for values <- [
            %{},
            %{budget: 5000},
            %{uncapped: true},
            %{spent: 4200},
            %{spent: 4200, uncapped: false}
          ],
          do: assert(spent(values) == @unknown)
    end

    test "a limit that is none, and one of a record that says it has none" do
      assert spent(%{spent: 4200, budget: -1}) == @unknown
      assert spent(%{spent: 4200, budget: 5000, uncapped: true}) == @unknown

      for said <- ["5000", :none, :infinity, %{}, Decimal.new("NaN"), Decimal.new("Infinity")],
          do:
            assert(row(%{share: 0.1, anything: said}, actor: @admin)["_meter_share"] == @unknown)
    end

    test "a value or a limit that the reader may not see" do
      sealed = %{spent: 4200, budget: 5000, sealed: true}
      assert spent(sealed) == @unknown
      assert spent(sealed, actor: @admin)["state"] == "within"

      # Not even that there is no limit.
      assert spent(%{spent: 4200, uncapped: true, sealed: true}) == @unknown

      read = fn unseen ->
        &if(&1 == unseen, do: :unseen, else: {:ok, %{budget: 5, uncapped: true}[&1]})
      end

      declared = [maximum: {:calc, :budget}, unlimited: {:calc, :uncapped}]

      for unseen <- [:budget, :uncapped],
          do: assert(Meter.wire(declared, {:ok, 4}, read.(unseen)) == @unknown)

      assert Meter.wire(declared, :unseen, read.(nil)) == @unknown
    end

    test "a limit computed from what the reader may not see, whatever it comes to" do
      for margin <- [1, 99] do
        values = %{hours: 3, share: 0.1, margin: margin}
        assert row(values)["_meter_hours"] == @unknown
        assert row(values)["_meter_share"] == @unknown
      end

      assert row(%{hours: 3, margin: 1}, actor: @admin)["_meter_hours"]["state"] == "over"
      assert row(%{share: 0.1, margin: 99}, actor: @admin)["_meter_share"]["state"] == "unlimited"
    end

    test "a value that nothing read, and one that is masked where its record still has it" do
      view = ResolvedView.resolve(MeteredBudgetUI)
      meter = &ResolvedView.put_marks(&1, view, &2, [:spent])["_meter_spent"]
      record = %MeteredBudget{spent: Decimal.new(4200), budget: Decimal.new(5000)}

      assert meter.(%{}, record)["state"] == "within"
      assert meter.(%{}, %{record | spent: %Ash.NotLoaded{}}) == @unknown
      assert meter.(%{"_masked" => %{"spent" => "No access"}}, record) == @unknown
    end
  end

  describe "the tone" do
    test "is the record's, and does not change what the meter says" do
      over = spent(%{spent: 6000, budget: 5000})
      told = spent(%{spent: 6000, budget: 5000, budget_tone: "success"})
      assert told == %{over | "tone" => "success"}

      assert spent(%{spent: 1, budget: 5000, budget_tone: "warning"})["tone"] == "warning"
      assert spent(%{spent: 1, budget: 5000, budget_tone: "crimson"})["tone"] == "neutral"
      assert spent(%{spent: 6000, budget: 5000, budget_tone: "crimson"})["tone"] == "danger"
      assert spent(%{budget: 5000, budget_tone: "warning"})["tone"] == "neutral"
    end

    test "does not tell of a field that the reader may not see" do
      declared = [maximum: {:calc, :budget}, tone: {:calc, :margin_tone}]
      read = &if(&1 == :margin_tone, do: :unseen, else: {:ok, 5})
      assert Meter.wire(declared, {:ok, 1}, read)["tone"] == "neutral"
    end
  end

  test "the words are the reader's, with the numbers left to the renderer" do
    said = spent(%{spent: 4200, budget: 5000}, locale: "fr", gettext_fn: {__MODULE__, :french})

    assert %{"words" => "sur {maximum}", "text" => "{value} sur {maximum}", "label" => "sur 5000"} =
             said
  end

  def french("of {maximum}", _bindings, "fr"), do: "sur {maximum}"
  def french("{value} of {maximum}", _bindings, "fr"), do: "{value} sur {maximum}"
  def french(text, _bindings, "fr"), do: text

  test "the admin catalog binds it in a column, on a card and in the record panel" do
    budget = budget!(%{spent: 4200, budget: 5000})
    opts = [actor: @admin, catalog: :admin_v1]
    state = Info.context_state_for(MeteredBudgetUI, %{"budget" => budget.id}, opts)
    [message] = messages = build(opts ++ [context_state: state])
    components = Surface.components_by_id(messages)

    grid = Enum.find(Map.values(components), &(&1["component"] == "dataGrid"))

    assert %{"meter" => %{"path" => "_meter_spent"}} =
             Enum.find(grid["columns"], &(&1["path"] == "spent"))

    refute Enum.find(grid["columns"], &(&1["path"] == "name"))["meter"]

    card = components["detail_facts_field_spent"]
    assert card["meter"] == %{"@path" => "/detail/budget/_meter_spent"}
    assert card["meterUnsaved"] == "Share of the limit: not known"
    refute card["hideWhenEmpty"]
    assert Surface.data_model(message)["detail"]["budget"]["_meter_spent"]["state"] == "within"

    assert components["field_display_spent"]["meter"] == %{
             "@path" => "/ui/panel/record/_meter_spent"
           }
  end

  test "the basic catalog says it in words" do
    texts = for {_id, c} <- Surface.components_by_id(build([])), do: c["text"]
    assert %{"@path" => "_meter_spent/label"} in texts
  end

  test "importing a surface says that a spec has none" do
    assert {:ok, spec, rejections} = Importer.import(MeteredBudgetUI)
    refute inspect(spec) =~ "meter"
    assert "meter" in Enum.map(rejections, & &1.feature)
  end

  describe "does not compile" do
    defp compile(parts, resource \\ MeteredBudget) do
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
          fields [:name, :spent]
          unquote(more)
        end
      end
    end

    defp meter(options, more \\ nil, name \\ :spent) do
      quote do
        field unquote(name) do
          meter unquote(options)
          unquote(more)
        end
      end
    end

    test "one whose fields cannot be read, or tell of a hidden one" do
      assert compile([table(), meter(maximum: {:calc, :budget})]) == ""

      for option <- [:maximum, :unlimited, :tone], name <- [:nope, :secret] do
        options = Keyword.merge([maximum: {:calc, :budget}], [{option, {:calc, name}}])

        assert compile([table(), meter(options)]) =~
                 "the meter of :spent is read from :#{name}, which is not a public attribute"
      end

      assert compile([table(), meter([maximum: {:calc, :direct}], nil, :name)], MarkedLease) =~
               "A field policy can hide"
    end

    test "one that names no limit, or names it in another way" do
      for options <- [
            [],
            [tone: :info],
            [maximum: 5000],
            [maximum: {:calc, :budget}, tone: :crimson],
            [maximum: {:calc, :budget}, low: 1]
          ] do
        assert_raise Spark.Error.DslError, ~r/meter/, fn -> compile([table(), meter(options)]) end
      end
    end

    test "one of a value that is no number of its own" do
      others = [
        source: quote(do: source([:budget, :spent])),
        steps: quote(do: steps(true)),
        pairs: quote(do: pairs(true))
      ]

      for {option, more} <- others do
        assert compile([table(), meter([maximum: {:calc, :budget}], more)]) =~
                 "a field with a `meter` holds a number, and no `#{option}`"
      end
    end

    test "one that nothing draws, or where the value is drawn without it" do
      drawn_by = &meter([maximum: {:calc, :budget}], nil, &1)
      assert compile([table(), drawn_by.(:hours)]) =~ "surface draws this field"

      matrix =
        quote do
          component :table, :grid do
            fields [:name, :hours, :spent]
            display :matrix
            row_field :name
            column_field :hours
            cell_field :spent
          end
        end

      assert compile([matrix, drawn_by.(:spent)]) =~
               ~r/:spent declares a `meter`, and a :matrix table/

      group =
        quote(
          do:
            row_layout do
              title(:name)
              group_by(:spent)
            end
        )

      assert compile([table(group), drawn_by.(:spent)]) =~
               ~r/:spent declares a `meter`, and the header of a group/
    end
  end
end
