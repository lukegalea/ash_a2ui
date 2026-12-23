# Records the surface of AshA2ui.Graph for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_graph.exs
#
# AshA2ui.Test.JobGraphUI in both catalogs, with a node chosen.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

import AshA2ui.Test.JobGraph, only: [jobs: 0]

graph = update_in(jobs().nodes, &(&1 ++ [%{id: "notes", label: "*FP_22_01* <b>C</b>"}]))
actor = %{graph: fn _context, _opts -> {:ok, graph} end}

Ash.create!(AshA2ui.Test.Part, %{id: "load", name: "Load"}, authorize?: false)

for {name, catalog} <- [{"graph_admin", :admin_v1}, {"graph_basic", :basic}] do
  opts = [authorize?: false, catalog: catalog, actor: actor]
  ui = AshA2ui.Test.JobGraphUI
  state = AshA2ui.Info.context_state_for(ui, %{"job" => "load"}, opts)
  messages = AshA2ui.Info.build_surface(ui, opts ++ [context_state: state])

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
