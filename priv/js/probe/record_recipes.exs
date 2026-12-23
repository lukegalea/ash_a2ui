# Records the surfaces of the recipes of AshA2ui.Dynamic for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_recipes.exs
#
# AshA2ui.Dynamic.Recipes.Review, .Directory and .Compare over AshA2ui.Test.CaptionedTask,
# with their records chosen.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Dynamic
alias AshA2ui.Dynamic.Recipes.{Compare, Directory, Review}
alias AshA2ui.Test.{CaptionedTask, PartDiff}

Application.put_env(:ash_a2ui, :recipes, [Review, Directory, Compare])

[first, second | _] =
  for {title, name, status, due} <- [
        {"Check the fuel pump", "Ana Reyes", :open, ~D[2026-03-04]},
        {"Order dressings", "Ben Okafor", :open, ~D[2026-03-09]},
        {"Replace the seal", "Ana Reyes", :done, ~D[2026-02-20]},
        {"Survey the hull", "Chi Tran", :open, ~D[2026-03-22]}
      ] do
    values = %{
      title: title,
      assignee_name: name,
      status: status,
      due_on: due,
      created_on: ~D[2026-02-01]
    }

    Recording.create!(CaptionedTask, values)
  end

record = ["title", "assignee_name", "status", "due_on", "created_on"]

surfaces = [
  {"recipe_review", "review",
   %{
     "title" => "Tasks to review",
     "resource" => "CaptionedTask",
     "queue" => ["title", "due_on"],
     "record" => record,
     "evidence" => [
       %{"kind" => "diff", "name" => "changes", "source" => "changes", "context" => "record"}
     ]
   }, %{"record" => first.id}},
  {"recipe_directory", "directory",
   %{"resource" => "CaptionedTask", "list" => ["title", "assignee_name"], "record" => record},
   %{"record" => first.id}},
  {"recipe_compare", "compare", %{"resource" => "CaptionedTask", "fields" => record},
   %{"baseline" => first.id, "candidate" => second.id}}
]

for {file, recipe, bindings, chosen} <- surfaces do
  {:ok, surface} =
    Dynamic.resolve(%{"recipe" => recipe, "bindings" => bindings},
      allowlist: Dynamic.allowlist([CaptionedTask]),
      sources: %{"changes" => PartDiff},
      surface_id: file
    )

  opts = [authorize?: false, catalog: :admin_v1]
  state = AshA2ui.Info.context_state_for(surface.dsl_state, chosen, opts)
  messages = Dynamic.build_surface(surface, opts ++ [context_state: state])

  Recording.write!("#{file}_payload", %{messages: messages})
end

IO.puts("recorded")
