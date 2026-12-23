# Records the links probe fixtures (synthetic data only) under the admin catalog:
#
#     MIX_ENV=test mix run priv/js/probe/record_links.exs
#
# (run against a fresh test build — the link fixtures live in shared ETS).

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.Links.{Note, Participant, Person, NotesUI, PagedNotesUI}

Application.put_env(:ash_a2ui, :catalog, :admin_v1)
Application.put_env(:ash_a2ui, :open_surface_url, "/app/r/{surface}/{recordId}")

ada = Recording.create!(Person, %{name: "Ada"})
bob = Recording.create!(Person, %{name: "Bob"})
hidden = Recording.create!(Person, %{name: "Hidden", visible: false})

kickoff =
  Recording.create!(Note, %{
    title: "Kickoff",
    person_id: ada.id,
    subject_id: bob.id,
    amount: 1200,
    status: :open,
    body: "- first point\n- second point\n- third point"
  })

for p <- [ada, bob, hidden],
    do: Recording.create!(Participant, %{note_id: kickoff.id, person_id: p.id})

Recording.create!(Note, %{title: "Retro", person_id: bob.id, amount: 7, status: :closed})
for i <- 1..5, do: Recording.create!(Note, %{title: "Zz #{i}", amount: i})

write = fn name, messages -> Recording.write!(name, %{messages: messages}) end

write.("links_payload", AshA2ui.Info.build_surface(NotesUI))

{:ok, select} =
  AshA2ui.ActionHandler.handle(NotesUI, %{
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
  })

write.("links_select_payload", select)

# page 4 of 8 — the windowed pager shows 1 … 3 4 5 … 8
paged = AshA2ui.Info.build_surface(PagedNotesUI, query_state: %{"page" => 4})
write.("links_paged_payload", paged)
IO.puts("recorded")
