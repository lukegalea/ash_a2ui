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

## Remaining
- 2.1 Scribble fixture page (storybook/ or test/live) exercising: scoped pending, outcomes
  beside a row, retained inspector, optimistic overlay, row_opens, keyed rows, scheduler
  under parallel calls.
- 2.2 Eight contract tests (test/live/*_test.exs run via scripts/live-tests.sh; NOT mix test).
  Suggested: (1) busy button settles on own call; (2) error beside its row; (3) two
  out-of-order searches, first never writes; (4) retained inspector keeps its pane mounted
  through open; (5) optimistic overlay written at dispatch and replaced by the answer,
  restored on failure; (6) row_opens navigates, no read dispatched; (7) back keeps scroll +
  keyed rows (no row remount); (8) URL and surface query agree.
- 2.3 Full verification + PR (baseline caveats above; use devenv shell).
- Part 3 vendorpm-keystone (pin branch to this ash_a2ui rev, repeat the pages, browser
  evidence via scripts/live-tests.sh), Part 4 ash_enterprise + aegis (pin, update
  explorer/time_travel/import/agent lives, conformance test), Part 5 vendorpm-platform ->
  vendorpm-bos bumps + smoke.
