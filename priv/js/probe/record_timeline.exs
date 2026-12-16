# Records a timeline on an admin surface, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_timeline.exs

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Info
alias AshA2ui.Test.TableDisplays.{TimelineUI, Visit}

Application.delete_env(:ash_a2ui, :catalog)

for {summary, seen_at} <- [
      {"Follow-up", ~U[2026-03-20 14:05:00Z]},
      {"Intake", ~U[2026-03-02 09:30:00Z]},
      {"Not yet seen", nil},
      {"Check-in", ~U[2026-03-07 09:00:00Z]}
    ] do
  Recording.create!(Visit, %{summary: summary, seen_at: seen_at})
end

messages = Info.build_surface(TimelineUI, authorize?: false, catalog: :admin_v1)
Recording.write!("timeline_admin_payload", %{messages: messages})
