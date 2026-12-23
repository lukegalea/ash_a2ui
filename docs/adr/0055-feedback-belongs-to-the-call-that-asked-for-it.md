# 0055. Feedback belongs to the call that asked for it

- Status: proposed
- Date: 2026-12-17

## Context

A surface-wide pending state (one `/ui/feedback` map, one `data-a2ui-pending` on the
container) settles on any outcome write. Two row actions in flight at once settle each
other's buttons, a failure shows its error in a banner far from the row it belonged to, and
a search that answers after a newer one puts stale rows back.

## Decision

1. **Pending and outcomes are scoped to the call.** Each `ashAction` call writes its pending
   entry at `/ui/pending/<scope>` and, when it fails, its error at `/ui/outcomes/<scope>`,
   where the scope is `name|target|record` — another row's action can never settle it. Both
   paths are client-only: the server learns nothing of them.
2. **Busy buttons watch their own scope.** A button is busy while its call's entry sits at
   its pending path; its disappearance settles it. The surface-wide `/ui/feedback` banner and
   `data-a2ui-pending` stay exactly as they were.
3. **Searches answer out of order.** A search that the person has superseded settles (its
   response lands) but its data-model writes are dropped: one push carries one call's
   follow-ups, so dropping a batch cannot drop another call's.
4. **An error is shown where the row is.** A failed action's outcome carries the record id;
   the grid draws it beside the row's actions.

## Consequences

- Two rows' actions may be busy at once, and only the answered one un-busies.
- The watchdog (TIMEOUT with no answer) now clears the call's own pending entry: the button
  re-enables while the banner still says the server may be running it.
- Renderers that ignore `/ui/pending` and `/ui/outcomes` lose nothing: rows are positional,
  feedback is surface-wide, as before.
- Hosts get `on_settled` — every settled write, with the messages it pushed.

## Reversal

Revert the scoped paths and the search-sequence drop; the surface-wide settle and in-order
answers return. The catalog change is additive and carries no server payload.
