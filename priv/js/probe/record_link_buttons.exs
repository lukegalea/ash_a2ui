# Records the basic-catalog link-button fixtures (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_link_buttons.exs
#
# (run against a fresh test build — the link fixtures live in shared ETS).
# The basic composition with `link_buttons: true`, as `AshA2ui.LiveRenderer`
# builds it when it has an `:open_surface_url` template; the
# `link_buttons_select` reply fills the link-aware detail. Driven by
# priv/js/probe/link_buttons_probe.mjs.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.Links.{Note, Participant, Person, NotesUI}

Application.delete_env(:ash_a2ui, :catalog)

ada = Recording.create!(Person, %{name: "Ada"})
bob = Recording.create!(Person, %{name: "Bob"})

kickoff =
  Recording.create!(
    Note,
    %{title: "Kickoff", person_id: ada.id, subject_id: bob.id, amount: 1200, status: :open}
  )

for p <- [ada, bob],
    do: Recording.create!(Participant, %{note_id: kickoff.id, person_id: p.id})

Recording.create!(Note, %{title: "Unlinked", amount: 7, status: :closed})

write = fn name, messages -> Recording.write!(name, %{messages: messages}) end

write.("link_buttons_payload", AshA2ui.Info.build_surface(NotesUI, link_buttons: true))

{:ok, select} =
  AshA2ui.ActionHandler.handle(
    NotesUI,
    %{
      "version" => "1.0",
      "callAgentFunction" => %{
        "surfaceId" => "notes",
        "functionCallId" => "probe-call",
        "callFunction" => %{
          "@call" => "ashAction",
          "catalogId" => AshA2ui.Encoder.ash_catalog_id(),
          "args" => %{
            "name" => "context_select",
            "sourceComponentId" => "data_grid",
            "context" => %{"context" => "note", "value" => kickoff.id}
          }
        }
      }
    }
  )

write.("link_buttons_select_payload", select)
IO.puts("recorded")
