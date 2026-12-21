defmodule AshA2ui.ChartTypesTest.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource AshA2ui.ChartTypesTest.Runs
  end
end

defmodule AshA2ui.ChartTypesTest.Runs do
  @moduledoc false
  use Ash.Resource, domain: AshA2ui.ChartTypesTest.Domain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
  end

  actions do
    action :buckets, {:array, :map} do
      run fn _input, _context ->
        facts = %{
          lambda: Decimal.new("0.72"),
          band_source: "240 replies",
          band_age: "12 days",
          secret: "S"
        }

        {:ok,
         [
           Map.merge(facts, %{predicted: 0.1, observed: Decimal.new("0.12"), count: 30}),
           Map.merge(facts, %{predicted: 0.5, observed: nil, count: 0}),
           %{predicted: 0.9, observed: forbidden("0.4711"), count: 3, lambda: forbidden(0.4711)},
           "not a row"
         ]}
      end
    end

    action :paths, {:array, :map} do
      run fn _input, _context ->
        event = %{at: ~D[2026-03-02], label: "New form", tone: :info, secret: "S"}

        {:ok,
         [
           %{week: ~D[2026-03-01], balance: 4, x_events: [event, %{"at" => nil, "label" => 5}]},
           %{week: ~D[2026-03-08], balance: 5, x_events: nil},
           %{week: ~D[2026-03-15], balance: 6, x_events: "soon"},
           %{week: ~D[2026-03-22], balance: 7, x_events: [nil, ~D[2026-03-22], "x"]},
           %{week: ~D[2026-03-29], balance: 8, x_events: forbidden("hidden event")}
         ]}
      end
    end
  end

  def forbidden(value),
    do: %Ash.ForbiddenField{field: :observed, type: :attribute, original_value: value}
end

defmodule AshA2ui.ChartTypesTest.ChartsUI do
  @moduledoc false
  use AshA2ui.Standalone

  a2ui do
    for_resource AshA2ui.ChartTypesTest.Runs
    surface_id "chart_types"

    component :chart, :calibration do
      action :buckets
      type :calibration
      x :predicted
      y [:observed]
      rules [:lambda]
      synthetic true
    end

    component :chart, :plain_calibration do
      action :buckets
      type :calibration
      x :predicted
      y [:observed]
      synthetic false
    end

    component :chart, :samples do
      action :paths
      type :dots
      x :week
      y [:balance]
      events :x_events
      simulated true
    end

    field :count, label: "Replies"
    field :lambda, label: "Accept from"
  end
end

defmodule AshA2ui.ChartTypesTest do
  @moduledoc """
  The chart's `:dots` and `:calibration`, its `events`, and the labels for
  `simulated` and `synthetic` rows (admin catalog 3.51): what compiles, what
  the wire says, and what a run writes when a value is missing or forbidden.
  """

  use ExUnit.Case, async: true

  alias AshA2ui.Test.Warnings

  alias AshA2ui.ActionHandler
  alias AshA2ui.ChartTypesTest.ChartsUI
  alias AshA2ui.Test.Messages
  alias AshA2ui.Test.SchemaHelper

  defp charts(opts \\ []) do
    ScopedEnv.Test.put_env(:ash_a2ui, :catalog, :admin_v1)
    messages = AshA2ui.Info.build_surface(ChartsUI, [authorize?: false] ++ opts)

    SchemaHelper.assert_valid_agent_messages(messages, catalogs: SchemaHelper.admin_catalogs())

    messages
    |> Enum.find_value(& &1["createSurface"])
    |> Map.fetch!("components")
    |> Enum.filter(&(&1["component"] == "chart"))
    |> Map.new(&{&1["id"], &1})
  end

  defp run(component) do
    envelope = Messages.call("chart", "chart_types", %{"component" => component}, source: "run")
    assert {:ok, messages} = ActionHandler.handle(ChartsUI, envelope, actor: nil)

    Enum.find_value(messages, fn
      %{"updateDataModel" => %{"path" => "/chart/" <> _rest = path, "value" => value}} ->
        path == "/chart/#{component}/points" && value

      _other ->
        nil
    end)
  end

  defp compile(body) do
    name = "AshA2ui.ChartTypesTest.Declared#{System.unique_integer([:positive])}"

    source = """
    defmodule #{name} do
      use AshA2ui.Standalone

      a2ui do
        for_resource AshA2ui.ChartTypesTest.Runs

        #{body}
      end
    end
    """

    Warnings.capture(fn -> Code.compile_string(source) end)
  end

  defp chart(type, options, y \\ [:observed]) do
    compile("""
    component :chart, :declared do
      action :buckets
      type #{inspect(type)}
      x :predicted
      y #{inspect(y)}
      #{options}
    end
    """)
  end

  describe "what compiles" do
    test "each type, with the options that are for it" do
      assert chart(:calibration, "rules [:lambda_low, :lambda]\nsynthetic false") == ""
      assert chart(:calibration, "synthetic true") == ""
      assert chart(:dots, "events :x_events", [:a, :b]) == ""
      assert chart(:line, "events :x_events") == ""
      assert chart(:stacked_bar, "simulated true\nsynthetic true") == ""
      assert chart(:line, "synthetic false") == ""
    end

    test "a calibration says whether its set is synthetic, and why it has to" do
      for options <- ["", "rules [:lambda]", "simulated true"] do
        output = chart(:calibration, options)

        assert output =~ "must declare `synthetic true` or `synthetic false`", options
        assert output =~ "a made-up set is read as a real result", options
      end
    end

    test "the other types may leave it out" do
      for type <- AshA2ui.Chart.types() -- [:calibration] do
        assert chart(type, "") == "", inspect(type)
      end
    end

    test "an option of another type does not" do
      assert chart(:line, "rules [:lambda]") =~ "`rules` is `:calibration` only"
      assert chart(:calibration, "events :x_events") =~ "`events` is `:line` and `:dots` only"
      assert chart(:stacked_bar, "events :x_events") =~ "`events` is `:line` and `:dots` only"
      assert chart(:dots, "band [1, 2]") =~ "`band` is `:line` only"
      assert chart(:calibration, "band [0, 1]") =~ "`band` is `:line` only"
    end

    test "a calibration has one y" do
      assert chart(:calibration, "", [:observed, :other]) =~ "a :calibration chart has one `y`"
    end

    test "a chart's option on another component does not" do
      for option <- [
            "simulated true",
            "synthetic true",
            "synthetic false",
            "events :x_events",
            "rules [:lambda]"
          ] do
        output = compile("component :table do\n fields [:id]\n #{option}\n end")
        assert output =~ "is a :chart option", option
      end
    end

    test "a field may label a calibration's rules, count and facts, and no other name" do
      labels = "field :count, label: \"N\"\nfield :band_age, label: \"Age\""

      chart = """
      component :chart, :declared do
        action :buckets
        type :calibration
        x :predicted
        y [:observed]
        rules [:lambda]
        synthetic false
      end
      """

      assert compile(chart <> labels) == ""
      assert compile(chart <> "field :nowhere, label: \"N\"") =~ "nowhere"
    end
  end

  describe "the wire" do
    test "a calibration names its count, rules and their source" do
      chart = charts()["chart_calibration"]

      assert chart["type"] == "calibration"
      assert chart["count"] == %{"key" => "count", "label" => "Replies"}
      assert chart["rules"] == [%{"key" => "lambda", "label" => "Accept from"}]
      assert chart["bandSource"] == %{"key" => "band_source", "label" => "Band source"}
      assert chart["bandAge"] == %{"key" => "band_age", "label" => "Band age"}
    end

    test "without rules there is no source to name" do
      chart = charts()["chart_plain_calibration"]

      assert chart["count"]["key"] == "count"
      for key <- ~w(rules bandSource bandAge events), do: refute(Map.has_key?(chart, key))
    end

    test "simulated and synthetic are in the words too, for a renderer that does not know them" do
      assert %{"simulated" => true, "events" => %{"key" => "x_events"}} =
               samples = charts()["chart_samples"]

      assert samples["series"] == [%{"key" => "balance", "label" => "Balance (simulated)"}]
      refute Map.has_key?(samples, "synthetic")

      calibration = charts()["chart_calibration"]
      assert calibration["synthetic"] == true
      assert calibration["title"] == "Calibration (synthetic set)"
      refute Map.has_key?(calibration, "simulated")

      plain = charts()["chart_plain_calibration"]
      assert plain["title"] == "Plain calibration"
      for key <- ~w(simulated synthetic), do: refute(Map.has_key?(plain, key))
    end

    test "every word of the element is translated" do
      opts = [gettext_fn: {AshA2ui.Test.DomainPseudoLocale, :translate}, locale: "pseudo"]
      english = charts()["chart_samples"]
      pseudo = charts(opts)["chart_samples"]

      for {key, text} <- english["strings"] do
        assert is_binary(text) and text != ""
        assert pseudo["strings"][key] != text, "#{key} is not translated"
      end

      assert hd(pseudo["series"])["label"] != hd(english["series"])["label"]
    end
  end

  describe "a run" do
    test "a calibration's rows keep its keys only; a forbidden value is null and named" do
      assert [first, empty, masked, not_a_row] = run("calibration")

      assert first == %{
               "predicted" => 0.1,
               "observed" => "0.12",
               "count" => 30,
               "lambda" => "0.72",
               "band_source" => "240 replies",
               "band_age" => "12 days"
             }

      assert %{"observed" => nil, "count" => 0} = empty
      assert %{"observed" => nil, "lambda" => nil, "_masked" => reasons} = masked
      assert Map.keys(reasons) == ["lambda", "observed"]
      refute Jason.encode!(run("calibration")) =~ "4711"
      assert not_a_row |> Map.values() |> Enum.uniq() == [nil]
    end

    test "an event keeps its place, label and tone; anything else is no event" do
      rows = run("samples")

      assert [
               [
                 %{"at" => "2026-03-02", "label" => "New form", "tone" => "info"},
                 %{"at" => nil, "label" => 5, "tone" => nil}
               ],
               [],
               [],
               [],
               []
             ] = Enum.map(rows, & &1["x_events"])

      refute Jason.encode!(rows) =~ "secret"
      refute Jason.encode!(rows) =~ "hidden event"
    end
  end
end
