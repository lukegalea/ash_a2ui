# 0058. The LiveView hands its work to tasks and keeps the order

- Status: proposed
- Date: 2026-12-17

## Context

`AshA2ui.LiveRenderer` ran every `callAgentFunction` in `handle_event`, every refresh read
in `handle_info` and every URL-context read in `handle_params`. One slow action held the
whole page: a second action, a refresh from elsewhere and a URL patch all queued behind it.
A documented deviation said this was deliberate.

## Decision

1. **A scheduler owns the work** (`AshA2ui.LiveRenderer.Scheduler`, pure, no Phoenix):
   writes and model rebuilds apply in send order on one serial lane; reads run beside them,
   four at a time, and are re-run when a write lands first; a newer read of the same scope
   supersedes the older, whose writes are dropped.
2. **Delivery rides a hook, not a `handle_async` clause** — hosts override `handle_async/3`
   without a catch-all, and the hook halts for the scheduler's keys before their code runs.
3. **Tasks touch plain values only.** `task_inputs/2` builds actor, tenant, inputs, form
   reporting and l10n on the LiveView process; the socket never crosses.
4. **Refreshes and URL-context reads are model jobs** on the same serial lane; a URL patch
   that arrives during a bootstrap is remembered and applied when it lands; a built extra
   surface whose selection changed is re-read and pushed as one root write, never
   restarted.
5. **Submits report back through a stash** (`handle_notification` for
   `{:form_submitted, record, action}`): the task's send now beats the apply, and an idle
   `handle_info` would have read it as a broadcast.
6. **Telemetry per settled call and per refresh** (`[:ash_a2ui, :live_view, :call | :model]`),
   plus `on_settled` for hosts and `defer_surface`/`start_surface/3` for hosts that must
   read before the surface can start.

## Consequences

- A gated action no longer blocks a second action, a refresh or a patch; callbacks stay
  under their budget.
- Fixtures that read `private? true` ETS from tasks read nothing: refresh-read fixtures in
  tests are shared (`private? false`). Real storage (Postgres) is unaffected.
- A host that reads `ash_a2ui_query_state` right after `handle_event("a2ui:message")` now
  reads stale state — the answer lands later. `query_in_url: true` replaces the one such
  host flow.

## Reversal

Delete the scheduler and the hook; the inline clauses return, with the deviation note in
`usage-rules/zero-jank.md`.
