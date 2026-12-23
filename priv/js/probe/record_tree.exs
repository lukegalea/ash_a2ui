# Records the surface of AshA2ui.Tree for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_tree.exs
#
# AshA2ui.Test.PartsTreeUI in both catalogs, with entries open, one that could not
# be read (its error is logged) and one that is also above itself.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

import AshA2ui.Test.PartsTree, only: [entry: 2]

pump = %{
  label: "Fuel *pump*",
  badge: %{text: "Late", tone: :warning},
  assurance: 2,
  stale?: true,
  meta: %{"Owner" => "Ana Reyes", "Serial" => "FP_22_01"},
  href: "#pump"
}

below = %{
  nil => [
    entry("engine", %{badge: %{text: "In service", tone: :success}}),
    entry("hull", %{}),
    entry("mast", %{})
  ],
  "engine" => [entry("pump", pump), entry("seal", %{})],
  "pump" => [entry("engine", %{}), entry("valve", %{})],
  "seal" => [],
  "hull" => {:error, :not_answered}
}

actor = %{roots: fn _opts -> below[nil] end, children: fn node, _opts -> below[node.id] || [] end}
open = [["engine", "pump"], ["engine", "seal"], ["hull"]]

Ash.create!(AshA2ui.Test.Part, %{id: "pump", name: "Fuel pump"}, authorize?: false)

for {name, catalog} <- [{"tree_admin", :admin_v1}, {"tree_basic", :basic}] do
  opts = [authorize?: false, catalog: catalog, actor: actor, tree_state: %{"parts" => open}]
  ui = AshA2ui.Test.PartsTreeUI
  state = AshA2ui.Info.context_state_for(ui, %{"part" => "pump"}, opts)
  messages = AshA2ui.Info.build_surface(ui, opts ++ [context_state: state])

  Recording.write!("#{name}_payload", %{messages: messages})
end

IO.puts("recorded")
