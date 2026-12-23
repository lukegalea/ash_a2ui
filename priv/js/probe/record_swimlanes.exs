# Records the board-swimlanes probe fixture (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_swimlanes.exs
#
# (run against a fresh test build — the fixture resource lives in private
# ETS, so every record is made in this one process). The swimlaned
# AshA2ui.Test.SwimlaneBoardUI (stages open/claimed/completed, swimlanes
# very_high "Critical" (danger) and low (success)), driven by
# priv/js/probe/swimlanes_probe.mjs; swimlanes_admin is the same board on an
# admin_v1 surface. swimlanes_not_counted_admin is a board with a
# counts_source that did not count every cell.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.{BoardTask, SwimlaneBoardUI}

Application.delete_env(:ash_a2ui, :catalog)

for {name, status, severity} <- [
      {"Chest pain, short of breath", :open, :very_high},
      {"Allergic reaction after the second dose of the new prescription", :claimed, :very_high},
      {"Sprained ankle", :open, :low},
      {"Repeat prescription", :completed, :low},
      {"Routine check-up", :open, :low},
      # A third open low-severity task: that cell (page_size 2) pages, so
      # its pager text sits on the band.
      {"Twisted wrist", :open, :low}
    ] do
  Recording.create!(BoardTask, %{name: name, status: status, severity: severity, priority: :high})
end

Recording.write!("swimlanes_payload", %{
  messages: AshA2ui.Info.build_surface(SwimlaneBoardUI, authorize?: false)
})

# The same board on an admin_v1 surface: the board falls back to the basic
# composition inside the admin entityPage.
Application.put_env(:ash_a2ui, :catalog, :admin_v1)

Recording.write!("swimlanes_admin_payload", %{
  messages: AshA2ui.Info.build_surface(SwimlaneBoardUI, authorize?: false)
})

# A board counted by a `counts_source` (AshA2ui.Board.Counts) that left one
# cell out: that cell's total, its swimlane's and its stage's say so.
alias AshA2ui.Test.{CountedBoardUI, CountedTask, TaskCounts}

for {name, stage, role} <- [
      {"Draft the discharge summary", :todo, :planner},
      {"Check the referral against the booking", :todo, :planner},
      {"Collect the missing consent form", :todo, :builder},
      {"Code the visit", :doing, :builder}
    ] do
  Recording.create!(CountedTask, %{name: name, stage: stage, role: role})
end

TaskCounts.answer(&Map.delete(&1, "board_doing__planner"))

Recording.write!("swimlanes_not_counted_admin_payload", %{
  messages: AshA2ui.Info.build_surface(CountedBoardUI, authorize?: false)
})

Application.delete_env(:ash_a2ui, :catalog)

IO.puts("recorded")
