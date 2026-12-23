# 0056. Optimism is an overlay the answer replaces

- Status: proposed
- Date: 2026-12-17

## Context

A row action round-trips before anything moves. On a slow link a board move shows nothing
for a second: the card sits in the lane it is leaving. Simulating the move in place without
a contract leaves the browser and the server disagreeing about where the row is, with no
story for a refusal.

## Decision

1. **Optimism is declared, never inferred.** An action says `optimistic :remove` (the row
   leaves its list) or `optimistic {:set, field, from: prompt_field}` (a board move: a copy
   of the row, carrying `field = value`, joins the lane whose section value is the typed
   value). Verified at compile time: row actions only; `confirm :destructive`, `tone
   :danger` and `via` actions are never optimistic; the field is a public attribute or
   calculation; the prompt field is declared.
2. **The overlay lives in the call's pending entry.** The browser writes it the moment the
   action dispatches; the hook's pending write merges over it; the answer's writes land and
   the entry (with the overlay) is removed. Nothing is reconciled twice.
3. **Failure restores.** `on_failure :restore` drops the overlay and the error is shown
   beside the row. A draft typed over the overlay is untouched: it lives in `/ui/edits`,
   keyed by its own record.

## Consequences

- An optimistic move is on screen at 0 RTT and correct at 1 RTT, with one code path for the
  answer.
- Renderers that ignore overlays draw rows positionally, as before.

## Reversal

Remove the `optimistic`/`on_failure` options and the grid's overlay filter. The wire keys
are additive and ignored by older renderers.
