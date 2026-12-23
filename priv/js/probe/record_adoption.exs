# Records the adoption probe fixtures (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_adoption.exs
#
# (run against a fresh test build — the fixtures live in private ETS, so
# every record and reply is made in this one process).

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.ActionHandler
alias AshA2ui.Test.Adoption.{Clerk, Job, JobBoardUI, JobsUI, PromptBoardUI}

actor = %{id: "u-red", team: "red"}

Recording.create!(Clerk, %{name: "Rhea", team: "red"})
Recording.create!(Clerk, %{name: "Ravi", team: "red"})

open = Recording.create!(Job, %{title: "Open job", team: "red"})
_claimed = Recording.create!(Job, %{title: "Claimed job", team: "red", status: :claimed})

# Board cards with long, unbroken-ish titles: lanes must not size to them.
for {title, status} <- [
      {"Replace the rooftop condenser fan motor on building C before the heat wave", :open},
      {"Quarterly fire-panel inspection for every tower in the north portfolio", :open},
      {"Re-key the parking garage access readers after the tenant turnover", :claimed},
      {"Annual backflow preventer certification with the municipal water authority", :done}
    ] do
  Recording.create!(Job, %{title: title, team: "red", status: status})
end

write = fn name, messages -> Recording.write!(name, %{messages: messages}) end

envelope = fn surface, name, context ->
  %{
    "version" => "1.0",
    "callAgentFunction" => %{
      "surfaceId" => surface,
      "functionCallId" => "probe-call",
      "callFunction" => %{
        "@call" => "ashAction",
        "catalogId" => AshA2ui.Encoder.ash_catalog_id(),
        "args" => %{
          "name" => name,
          "sourceComponentId" => "data_grid",
          "context" => context
        }
      }
    }
  }
end

reply = fn ui, surface, name, context ->
  {_tag, messages} = ActionHandler.handle(ui, envelope.(surface, name, context), actor: actor)
  messages
end

# A LiveRenderer PubSub refresh: the whole data model rewritten at "/"
# (resetting /ui/feedback), which is not an action's outcome.
refresh = fn ui -> [AshA2ui.Info.build_data_model(ui, actor: actor)] end

# A row that no longer exists: a non-field error (no /errors/<field>).
missing_id = Recording.next_id()

# --- admin catalog: prompts, per-row visibility, the View panel ---------------
Application.put_env(:ash_a2ui, :catalog, :admin_v1)

write.("adoption_admin_payload", AshA2ui.Info.build_surface(JobsUI, actor: actor))
write.("adoption_admin_refresh_payload", refresh.(JobsUI))

write.(
  "adoption_admin_view_payload",
  reply.(JobsUI, "adoption_jobs", "view_record", %{"recordId" => open.id, "component" => "table"})
)

write.(
  "adoption_admin_cancel_payload",
  reply.(JobsUI, "adoption_jobs", "cancel_record_task", %{"component" => "table"})
)

write.(
  "adoption_admin_annotate_ok_payload",
  reply.(JobsUI, "adoption_jobs", "invoke", %{
    "action" => "annotate",
    "recordId" => open.id,
    "component" => "table",
    "values" => %{"note" => "Called the owner"}
  })
)

write.(
  "adoption_admin_annotate_error_payload",
  reply.(JobsUI, "adoption_jobs", "invoke", %{
    "action" => "annotate",
    "recordId" => open.id,
    "component" => "table",
    "values" => %{"note" => ""}
  })
)

# A board's prompt row actions (clinic-demo's Complete / Delegate): the
# dialog closes on a successful confirm and stays open on an error.
board_annotate = fn values, record_id ->
  reply.(PromptBoardUI, "adoption_prompt_board", "invoke", %{
    "action" => "annotate",
    "recordId" => record_id,
    "component" => "board_open",
    "values" => values
  })
end

write.(
  "adoption_prompt_board_admin_payload",
  AshA2ui.Info.build_surface(PromptBoardUI, actor: actor)
)

write.(
  "adoption_prompt_board_admin_ok_payload",
  board_annotate.(%{"note" => "Called the owner"}, open.id)
)

write.("adoption_prompt_board_admin_error_payload", board_annotate.(%{"note" => ""}, open.id))

write.(
  "adoption_prompt_board_admin_missing_payload",
  board_annotate.(%{"note" => "x"}, missing_id)
)

write.("adoption_prompt_board_admin_refresh_payload", refresh.(PromptBoardUI))

# --- basic catalog: the board, prompt widgets --------------------------------
Application.put_env(:ash_a2ui, :catalog, :basic)

write.("adoption_board_payload", AshA2ui.Info.build_surface(JobBoardUI, actor: actor))
write.("adoption_basic_payload", AshA2ui.Info.build_surface(JobsUI, actor: actor))

write.("adoption_prompt_board_payload", AshA2ui.Info.build_surface(PromptBoardUI, actor: actor))

write.(
  "adoption_prompt_board_ok_payload",
  board_annotate.(%{"note" => "Called the owner"}, open.id)
)

write.("adoption_prompt_board_error_payload", board_annotate.(%{"note" => ""}, open.id))
write.("adoption_prompt_board_missing_payload", board_annotate.(%{"note" => "x"}, missing_id))
write.("adoption_prompt_board_refresh_payload", refresh.(PromptBoardUI))

write.(
  "adoption_basic_annotate_ok_payload",
  reply.(JobsUI, "adoption_jobs", "invoke", %{
    "action" => "annotate",
    "recordId" => open.id,
    "component" => "table",
    "values" => %{"note" => "Called the owner"}
  })
)

write.("adoption_basic_annotate_refresh_payload", refresh.(JobsUI))

IO.puts("recorded")
