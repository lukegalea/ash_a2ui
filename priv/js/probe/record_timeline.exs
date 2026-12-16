# Records a timeline on an admin surface, for Storybook (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_timeline.exs

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Info
alias AshA2ui.Test.TableDisplays.{TimelineUI, Visit}

Application.delete_env(:ash_a2ui, :catalog)

for {summary, seen_at, note} <- [
      {"Follow-up", ~U[2026-03-20 14:05:00Z], "Seen with the results of the blood test"},
      {"Intake", ~U[2026-03-02 09:30:00Z], "Referred by the family doctor for a second opinion"},
      {"Not yet seen", nil, nil},
      {"Check-in", ~U[2026-03-07 09:00:00Z], nil}
    ] do
  Recording.create!(Visit, %{summary: summary, seen_at: seen_at, note: note})
end

messages = Info.build_surface(TimelineUI, authorize?: false, catalog: :admin_v1)
Recording.write!("timeline_admin_payload", %{messages: messages})

# The same timeline with a row layout: each record a card, its moment above its title.
Application.put_env(:ash_a2ui, :catalog, :admin_v1)

{:ok, cards} =
  AshA2ui.Dynamic.resolve(
    %{
      "resource" => "Visit",
      "queries" => [%{"name" => "history", "page_size" => 20}],
      "components" => [
        %{
          "kind" => "table",
          "name" => "history",
          "fields" => ["summary", "note"],
          "display" => "timeline",
          "date_field" => "seen_at",
          "query" => "history",
          "row_layout" => %{"title" => "summary", "meta" => ["note"]}
        }
      ]
    },
    allowlist: AshA2ui.Dynamic.allowlist([Visit]),
    surface_id: "visit_timeline_cards"
  )

messages = AshA2ui.Dynamic.build_surface(cards, authorize?: false)
Recording.write!("timeline_cards_admin_payload", %{messages: messages})
