# Records a surface whose values have marks, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_marks.exs
#
# (run against a fresh test build: the fixture resource lives in private ETS, so
# every record is made in this one process). AshA2ui.Test.MarkedValuesUI: a
# table, a table drawn as cards and a :detail card, in both catalogs.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.{MarkedValue, MarkedValuesUI}

[value | _] =
  for {name, score, mark, status, income} <- [
        {"Harbour lease", 72, "proposed", "Signed", 60},
        {"Elm Court", 41, "observed", "Draft", 40},
        {"Maple Plaza", 88, "admitted", "Signed", 90},
        {"North depot", 12, "stale", "Signed", 20},
        {"East depot", nil, nil, nil, nil}
      ] do
    Recording.create!(
      MarkedValue,
      %{
        name: name,
        score: score,
        score_mark: mark,
        status: status,
        income: income,
        income_mark: income && :admitted
      }
    )
  end

for catalog <- [:admin_v1, :basic] do
  opts = [actor: %{role: :reader}, catalog: catalog]
  state = AshA2ui.Info.context_state_for(MarkedValuesUI, %{"value" => value.id}, opts)
  messages = AshA2ui.Info.build_surface(MarkedValuesUI, opts ++ [context_state: state])
  name = if catalog == :basic, do: "marks_basic", else: "marks_admin"

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
