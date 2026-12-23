# Records the manifest probe fixtures (synthetic data only):
#
#     MIX_ENV=test mix run priv/js/probe/record_manifest.exs
#
# The row-action surfaces — AshA2ui.Test.ManifestTask (two named tables, a
# prompt, a destroy, visible_when on one value and on a list) and
# AshA2ui.Test.Referral (one table, a visible_when that differs per row) —
# under both catalogs, and ManifestTask under the admin catalog through the
# pseudo-locale translator. Then the surfaces the manifest's forms, search,
# primary action, wizard steps, page header and sections are probed on:
# AshA2ui.Test.ManifestNote (a create and an edit form over every input
# widget, a search and a primary action), AshA2ui.Test.Enrollment (a stepped
# form) and AshA2ui.Test.DossierPageUI (a page header and a section nav).
#
# Each case writes the surface payload and its AshA2ui.Manifest, plus the
# server's replies the probe feeds after a click (it has no server): opening
# the create and edit forms, and each wizard Next.
# priv/js/probe/manifest_probe.mjs checks them against the rendered page.

Code.require_file("recording.exs", __DIR__)
alias AshA2ui.Probe.Recording

alias AshA2ui.ActionHandler

alias AshA2ui.Test.{
  Dossier,
  DossierPageUI,
  Enrollment,
  ManifestNote,
  ManifestTask,
  PseudoLocale,
  Referral
}

for {title, status} <- [{"Write", :open}, {"Ship", :open}, {"Plan", :done}] do
  Recording.create!(ManifestTask, %{title: title, status: status})
end

for {code, status} <- [{"R-PEND", :pending}, {"R-APPR", :approved}, {"R-DECL", :declined}] do
  Recording.create!(Referral, %{code: code, status: status})
end

note = Recording.create!(ManifestNote, %{title: "Call the vet", kind: :task})

Ash.Seed.seed!(ManifestNote, %{
  id: Recording.next_id(),
  title: "Paint the fence",
  kind: :idea,
  stage: :done
})

dossier =
  Recording.create!(Dossier, %{name: "Harbour lease", owner: "Ana", file_url: "/files/7"})

pseudo = [gettext_fn: {PseudoLocale, :translate}, locale: "pseudo"]

dossier_opts = [
  actor: %{id: "m1", role: :manager},
  context_state: %{
    "dossier" => %{"search" => "", "value" => dossier.id, "label" => dossier.name}
  }
]

# The server's reply to one ashAction call.
reply = fn ui, surface, name, context, opts ->
  call = %{
    "version" => "1.0",
    "callAgentFunction" => %{
      "surfaceId" => surface,
      "functionCallId" => "probe-#{name}",
      "callFunction" => %{
        "@call" => "ashAction",
        "catalogId" => AshA2ui.Encoder.ash_catalog_id(),
        "args" => %{"name" => name, "sourceComponentId" => "probe", "context" => context}
      }
    }
  }

  {:ok, messages} = ActionHandler.handle(ui, call, [authorize?: false] ++ opts)
  messages
end

note_replies = fn opts ->
  %{
    start_create: reply.(ManifestNote, "manifest_notes", "start_create", %{}, opts),
    start_edit:
      reply.(ManifestNote, "manifest_notes", "start_edit", %{"recordId" => note.id}, opts)
  }
end

# Opening the create form, then Next from every step but the last, with the
# fields filled.
wizard_replies = fn opts ->
  values = %{"name" => "Grace", "email" => "grace@example.com", "role" => "Lead", "team" => "Ops"}
  next = &%{"values" => values, "recordId" => nil, "index" => &1}

  %{
    start_create: reply.(Enrollment, "enrollments", "start_create", %{}, opts),
    wizard_next_0: reply.(Enrollment, "enrollments", "wizard_next", next.(0), opts),
    wizard_next_1: reply.(Enrollment, "enrollments", "wizard_next", next.(1), opts)
  }
end

none = fn _opts -> %{} end

cases = [
  {"manifest_tasks_basic", ManifestTask, [catalog: :basic], none},
  {"manifest_tasks_admin", ManifestTask, [catalog: :admin_v1], none},
  {"manifest_tasks_admin_pseudo", ManifestTask, [catalog: :admin_v1] ++ pseudo, none},
  {"manifest_referrals_basic", Referral, [catalog: :basic], none},
  {"manifest_referrals_admin", Referral, [catalog: :admin_v1], none},
  {"manifest_notes_basic", ManifestNote, [catalog: :basic], note_replies},
  {"manifest_notes_admin", ManifestNote, [catalog: :admin_v1], note_replies},
  {"manifest_notes_admin_pseudo", ManifestNote, [catalog: :admin_v1] ++ pseudo, note_replies},
  {"manifest_enrollments_basic", Enrollment, [catalog: :basic], wizard_replies},
  {"manifest_enrollments_admin", Enrollment, [catalog: :admin_v1], wizard_replies},
  {"manifest_dossier_admin", DossierPageUI, [catalog: :admin_v1] ++ dossier_opts, none},
  {"manifest_dossier_admin_pseudo", DossierPageUI, [catalog: :admin_v1] ++ dossier_opts ++ pseudo,
   none}
]

for {name, ui, opts, replies} <- cases do
  build_opts = if opts[:actor], do: opts, else: [authorize?: false] ++ opts

  fixture = %{
    messages: AshA2ui.Info.build_surface(ui, build_opts),
    manifest: AshA2ui.Manifest.for_surface(ui, opts)
  }

  fixture =
    case replies.(Keyword.drop(opts, [:context_state, :actor])) do
      empty when map_size(empty) == 0 -> fixture
      recorded -> Map.put(fixture, :replies, recorded)
    end

  Recording.write!("#{name}_payload", fixture)
end

IO.puts("recorded")
