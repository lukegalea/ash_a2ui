# Records the sortable-header probe fixture (synthetic data only) under the
# admin catalog:
#
#     MIX_ENV=test mix run priv/js/probe/record_sort.exs
#
# PagedNotesUI sorts by title (default asc); the links probe's `sort` case
# replays it.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.Test.Links.{Note, PagedNotesUI}

Application.put_env(:ash_a2ui, :catalog, :admin_v1)

for title <- ["Kickoff", "Retro", "Planning"],
    do: Recording.create!(Note, %{title: title, amount: 1})

Recording.write!("sort_payload", %{messages: AshA2ui.Info.build_surface(PagedNotesUI)})

IO.puts("recorded")
