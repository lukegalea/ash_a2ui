# Responsiveness-contract PR handoff (ash_a2ui)

Branch `feat/responsiveness-contract` in `~/wb/ash_a2ui` (based on origin/main a9d7ec3).
15 commits, Part 1 (library contract) complete. Parts 2-5 remain.

## Environment facts (this machine)
- Toolchain via `devenv shell -- bash -lc '<cmd>'` at the repo root (Elixir 1.20.5, PG 18 on PATH).
  System elixir is 1.18 and CANNOT compile the repo.
- Verification: `PATH="$HOME/.local/bin:$PATH" ex_check-wt ~/wb/ash_a2ui origin/main`
  (compile --warnings-as-errors + focused tests + iron-laws on the diff). PASSED at a577ba1.
- Full `mix test`: 3818 passed at baseline; JS `mix js.test`: 596/598 — the 2 tour tests
  (ash_a2ui_tour.test.mjs 129/139) are flaky under parallel load, pass in isolation.
- 3 LiveRendererTest tests (pubsub refresh / document_submit / document pane) rotate
  failures under machine load (~100ms timing); pre-existing, not from this branch.

## Done (Part 1) — see git log; highlights
- Refresh writes only changed rows (/records narrowed; regression test pinned whole-array today).
- Keyed rows + picker options through lit/repeat.
- /ui/pending/<scope> + /ui/outcomes/<scope> (ADR 0055); catalog 3.86.
- Superseded search settles, never writes (hook).
- lib/ash_a2ui/live_renderer/scheduler.ex: serial writes, 4 concurrent reads, re-run after
  writes, drop superseded (ADR 0058); verifier: verifiers/verify_action_feedback.ex.
- query_in_url agreement; retained inspector column (preset + context, ADR 0057);
  optimistic overlays (ADR 0056); document pane prefetches pdf module;
  instrumentation ring (ash-a2ui:metrics, el._ashA2uiMetrics, 200 records);
  catalog bumped 3.88.0 -> 3.89.0 (3 copies), ADRs 0055-0059 + README, zero-jank deviations
  rewritten, docs (actions/layout/rendering-clients), changelog;
  row_opens (ADR 0059) with compile-time verifier (uses declared field entities for links);
  spec input never mints atoms (String.to_existing_atom + fixed allowlist; iron-laws clean).

## Remaining — Part 2 is DONE except the PR (commit b799e21 on the branch)
- 2.1/2.2 shipped: scribble fixture + /scribble-links in test/live/page.exs; five browser
  conformance tests in test/live/responsiveness_test.exs; run
  `PG_BIN=<nix postgres bin> scripts/live-tests.sh test/live/responsiveness_test.exs`
  INSIDE devenv shell (system elixir cannot run it). Full live suite: 26 passed.
  JS suite: 607 pass / 0 fail. Gettext pot + l10n golden regenerated (3cc8752, b799e21).
- 2.3: open the PR (branch feat/responsiveness-contract), BUT disclose the two regressions
  below first, or fix them:

### Regression A — public ETS fixtures pollute async tests (17 failures)
Bisected to 99bfef4: it flipped AshA2ui.Test.Paginated / ReviewItem to `ets private? false`
because scheduler tasks cannot read a private table made in the LiveView's process
dictionary (Ash Ets private tables live in Process dict; a task's fresh pdict sees none).
Public tables are global (Ash TableManager), so every async test seeding those fixtures now
shares one table — QueryRunnerTest fails alone (records leak across tests).
Fix options (pick one):
  1. Ash Ets: let private tables be created in a supervised owner process that tasks can
     adopt (needs Ash support or a fork of wrap_or_create_table).
  2. Per-test isolation by tenant: give the fixtures context multitenancy and a unique
     tenant per test.
  3. Duplicate the fixtures into public clones used ONLY by live_renderer_test (which is
     async: false), restoring private? true for everyone else.

### Regression B — tape moves navigate only after async delivery (3 failures)
Bisected to 9f400cb. time_travel_live_test.exs:135 etc. expect render_hook to return the
`{:error, {:live_redirect, kind: :replace}}` of the tape's push_patch→handle_params
push_navigate. With the scheduler the reply is delivered by handle_async after the render,
so the test's render_hook returns plain HTML. Product behaviour is likely fine (the
navigation still happens); the tests must await it (e.g. assert_redirect/await the
navigate) or the reply's URL patch must stay synchronous for URL-affecting actions.

### Also pre-existing flaky
- 3 LiveRendererTest tests rotate (~100 ms timing) under machine load.
- 2 tour JS tests fail under full-suite parallel load, pass in isolation.
- Part 3 vendorpm-keystone (pin branch to this ash_a2ui rev, repeat the pages, browser
  evidence via scripts/live-tests.sh), Part 4 ash_enterprise + aegis (pin, update
  explorer/time_travel/import/agent lives, conformance test), Part 5 vendorpm-platform ->
  vendorpm-bos bumps + smoke.
