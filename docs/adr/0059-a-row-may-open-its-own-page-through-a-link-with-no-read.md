# 0059. A row may open its own page through a link, with no read

- Status: proposed
- Date: 2026-12-17

## Context

A list row whose click navigates to the record's own page paid a `context_select` round
trip first, to remember the selection on a surface that the next page does not show.

## Decision

1. **A table may declare `row_opens: <field>`** — the row click and its primary button
   follow the record's link for that field instead of selecting a context or opening View.
2. **The envelope is the linked cell's**: `open_surface` with the field's surface and
   record id — validated server-side against the declared links, no record read. The host's
   `open_surface/2` navigates.
3. **Verified at compile time**: the field must declare a link, and `row_opens` excludes
   `select_context` rows; a host that cannot navigate is told so.

## Consequences

- Hub-to-record navigation loses its round trip; the address's `q` carries over through the
  host's link.
- Renderers dispatch it as any quiet row action.

## Reversal

Remove `row_opens`; rows select contexts again.
