# Records lists with bulk actions, for Storybook and the JavaScript tests (synthetic
# data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_bulk.exs

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Info
alias AshA2ui.Test.{BulkProject, LeaveDeskUI, LeaveRequest, LeaveRequestsGridUI, LeaveRequestsUI}

Application.delete_env(:ash_a2ui, :catalog)

team =
  Recording.create!(BulkProject, %{name: "Field team: 3 people are away in July"})

for {title, filed_at, starts_on, days, state} <- [
      {"Two weeks in July", ~U[2026-03-02 09:30:00Z], ~D[2026-07-06], 10, :waiting},
      {"Parental leave, to be taken in three parts over the year", ~U[2026-03-04 14:05:00Z],
       ~D[2026-09-01], 60, :waiting},
      {"Moving house", ~U[2026-03-05 11:00:00Z], nil, 1, :approved},
      {"Study leave", ~U[2026-03-09 08:00:00Z], ~D[2026-05-18], 5, :declined}
    ] do
  attrs = %{title: title, filed_at: filed_at, starts_on: starts_on, days: days, state: state}
  Recording.create!(LeaveRequest, Map.put(attrs, :team_id, team.id))
end

opts = [authorize?: false, catalog: :admin_v1]

for {name, ui} <- [
      {"list", LeaveRequestsUI},
      {"grid", LeaveRequestsGridUI},
      {"desk", LeaveDeskUI}
    ] do
  state = Info.context_state_for(ui, %{"team" => team.id}, opts)
  messages = Info.build_surface(ui, opts ++ [context_state: state])
  Recording.write!("bulk_#{name}_admin_payload", %{messages: messages})
end
