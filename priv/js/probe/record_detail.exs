# A list with detail cards, without a chosen record and with one, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_detail.exs

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Info
alias AshA2ui.Test.{LeaveRequest, LeaveRequestPageUI}

request =
  Recording.create!(LeaveRequest, %{
    title: "Moving house",
    filed_at: ~U[2026-03-05 11:00:00Z],
    days: 1
  })

for {name, chosen} <- [{"none", %{}}, {"chosen", %{"request" => request.id}}] do
  opts = [authorize?: false, catalog: :admin_v1]
  state = Info.context_state_for(LeaveRequestPageUI, chosen, opts)
  messages = Info.build_surface(LeaveRequestPageUI, opts ++ [context_state: state])
  Recording.write!("detail_#{name}_admin_payload", %{messages: messages})
end
