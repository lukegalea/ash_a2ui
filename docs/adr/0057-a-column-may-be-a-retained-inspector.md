# 0057. A column may be a retained inspector

- Status: proposed
- Date: 2026-12-17

## Context

A work surface's record pane shows nothing until the record's read lands, and the read
starts when the row is clicked. The blank pane, then a full one, moves the page: the person
watched a layout change twice for one click.

## Decision

1. **A layout column may declare `preset :retained_inspector`** — one context, never
   `collapse`, one per layout. The wire carries `preset` and `context` on the column.
2. **The slot keeps its children mounted in every state** — `empty`, `loading`, `ready` —
   with the box reserved (`min-height`). While loading it draws a header (the row's title,
   from the `ash-a2ui:slot-open` event the grid raises before the context_select dispatches)
   over skeleton bars, with the children hidden but mounted.
3. **State is client-derived**: `loading` while a `context_select` for the wanted record is
   in the call's pending entries, `ready` when the context value is in.

## Consequences

- Opening a record never remounts the pane, never moves the page, and never blanks it.
- Renderers that ignore `preset` draw the column as any other, as before.

## Reversal

Drop the `preset` option and the split's slot rendering. Columns go back to plain panels.
