# Records a surface with values against their limits, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_meters.exs
#
# (run against a fresh test build: the fixture resource lives in private ETS, so
# every record is made in this one process). AshA2ui.Test.MeteredBudgetUI: a
# table and a :detail card, in both catalogs, for a reader who may not see the
# numbers of the last one.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.{MeteredBudget, MeteredBudgetUI}

[budget | _] =
  for values <- [
        %{
          name: "Harbour lease",
          spent: "4200.50",
          budget: 5000,
          hours: 12,
          share: 0.2,
          anything: 0.5
        },
        %{name: "Elm Court", spent: 6250, budget: 5000},
        %{name: "Maple Plaza", spent: 0, budget: 5000},
        %{name: "North depot", spent: 4200, uncapped: true},
        %{name: "East depot", spent: 4200},
        %{name: "Quay house", spent: 900, budget: 1000, sealed: true}
      ],
      do: Recording.create!(MeteredBudget, values)

for catalog <- [:admin_v1, :basic] do
  opts = [actor: %{role: :reader}, catalog: catalog]
  state = AshA2ui.Info.context_state_for(MeteredBudgetUI, %{"budget" => budget.id}, opts)
  messages = AshA2ui.Info.build_surface(MeteredBudgetUI, opts ++ [context_state: state])
  name = if catalog == :basic, do: "meters_basic", else: "meters_admin"

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
