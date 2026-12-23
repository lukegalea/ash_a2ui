# Records the surface of AshA2ui.Diff for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_diff.exs
#
# AshA2ui.Test.PartDiffUI in both catalogs: a line of each kind, one that could not be
# compared, and one that has changed since it was opened.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

import AshA2ui.Test.PartDiff, only: [diff: 2, hunk: 2, lines: 0]

hunks = [
  hunk(lines(), "Engine"),
  hunk([%{kind: :added, right: "  drawing: *FP_22_01* <b>C</b>"}, %{kind: :unknown}], "Documents")
]

answer = {:ok, diff(hunks, %{title: "Fuel pump", fingerprint: "2"})}
Ash.create!(AshA2ui.Test.Part, %{id: "pump", name: "Fuel pump"}, authorize?: false)

for {name, catalog} <- [{"diff_admin", :admin_v1}, {"diff_basic", :basic}] do
  opts = [
    authorize?: false,
    catalog: catalog,
    actor: %{load: fn _id, _opts -> answer end},
    diff_state: %{"comparison" => %{"id" => "pump", "opened" => "1"}}
  ]

  ui = AshA2ui.Test.PartDiffUI
  state = AshA2ui.Info.context_state_for(ui, %{"part" => "pump"}, opts)
  messages = AshA2ui.Info.build_surface(ui, opts ++ [context_state: state])

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
