defmodule AshA2ui.Dynamic.JudgeTest.Judge do
  @moduledoc false
  @behaviour AshA2ui.Dynamic.Judge

  @impl true
  def judge(spec, opts), do: opts[:answer].(spec)
end

defmodule AshA2ui.Dynamic.JudgeTest do
  @moduledoc """
  The ladder: valid, then executable, then judged. What nobody judged is not a pass.
  """

  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias AshA2ui.Dynamic
  alias AshA2ui.Dynamic.Judge
  alias AshA2ui.Test.{CompositionLadder, Part}

  @host [allowlist: Dynamic.allowlist([Part])]
  @spec_map %{"resource" => "Part", "components" => [%{"kind" => "table", "fields" => ["name"]}]}

  setup do
    ScopedEnv.Test.put_env(:ash_a2ui, :judge, __MODULE__.Judge)
  end

  defp climb(answer, spec \\ @spec_map),
    do: CompositionLadder.evaluate(spec, @host, answer: answer)

  test "a judge passes or fails a surface, with a reason" do
    for verdict <- [{:pass, "it lists the parts"}, {:fail, "it shows no parts"}] do
      assert climb(fn @spec_map -> verdict end) ==
               %{schema: :pass, executable: :pass, judged: verdict}
    end
  end

  test "a missing or failing judge has not judged" do
    for {answer, word} <- [
          {fn _spec -> raise "a private word" end, "failed"},
          {fn _spec -> throw(:no) end, "failed"},
          {fn _spec -> exit(:timeout) end, "failed"},
          {fn _spec -> :pass end, "no verdict"},
          {fn _spec -> true end, "no verdict"},
          {fn _spec -> {:pass, nil} end, "no verdict"},
          {fn _spec -> {:ok, "fine"} end, "no verdict"}
        ] do
      log =
        capture_log(fn ->
          assert {:not_judged, reason} = climb(answer).judged
          assert reason =~ word
        end)

      refute log =~ "a private word"
    end

    ScopedEnv.Test.put_env(:ash_a2ui, :judge, NoSuchJudge)
    capture_log(fn -> assert Judge.judge(@spec_map) == {:not_judged, "the judge failed"} end)

    ScopedEnv.Test.delete_env(:ash_a2ui, :judge)
    assert Judge.judge(@spec_map) == {:not_judged, "no judge is configured"}
  end

  test "a rung is not climbed when the one before it failed" do
    never = fn _spec -> flunk("the judge was asked") end

    assert %{schema: {:fail, [_ | _]}, executable: :not_reached, judged: {:not_judged, reason}} =
             climb(never, Map.put(@spec_map, "colour", "red"))

    assert reason == "it failed the rung before: schema"

    missing = put_in(@spec_map, ["components", Access.at(0), "fields"], ["password"])

    assert %{schema: :pass, executable: {:fail, [_ | _]}, judged: {:not_judged, reason}} =
             climb(never, missing)

    assert reason == "it failed the rung before: executable"
  end

  test "the count keeps what was not judged apart from the passes" do
    pass = fn _spec -> {:pass, "yes"} end
    fail = fn _spec -> {:fail, "no"} end
    odd = fn _spec -> nil end

    results = [
      climb(pass),
      climb(fail),
      climb(odd),
      climb(odd),
      climb(pass, Map.put(@spec_map, "colour", "red"))
    ]

    assert CompositionLadder.tally(results) ==
             %{schema: 1, executable: 0, judge: 1, not_judged: 2, pass: 1}
  end
end
