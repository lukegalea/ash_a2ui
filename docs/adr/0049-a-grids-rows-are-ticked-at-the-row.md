# 0049. A grid's rows are ticked at the row, and its buttons stay over it

- Status: proposed
- Date: 2026-12-14

## Context

A table with `bulk_actions` is drawn from basic components on an admin surface, because the `dataGrid` had no way to pick
several rows. So the table that is worked through in bulk, which is often the longest one, is the one without columns, and
its rows run past their cards on a phone.

The server needs nothing new for a grid. A selection is the key `_selected` of the rows that the client has. A bulk action
sends those rows, and the server takes only the ids of the ticked ones and reads them again as the reader, in the scope of
the table.

## Decision

1. **It is an option of the table**: `bulk_selection :grid`. The list stays the default, because a grid is another drawing
   of a page that its readers know. It is refused where there would be no grid.
2. **The grid writes the tick where the list's CheckBox writes it**, at the row. Apart from "Select page", every write of
   the rows by the server comes without ticks, so a page, a filter, a refresh or an act leaves none behind for a row that
   is out of sight. A tick is given to the record that was shown: where the rows are new and not drawn yet, it is dropped.
3. **The buttons stay over the grid, as the basic components they are.** They hold the prompts, the tones and the rule
   that "Select page" ticks no more rows than a run accepts. A second set inside the grid would be the same thing twice.
4. **There is no checkbox in the header.** It would look like "Select page" without that rule. The header says "Select" to
   a screen reader.
5. **The checkbox is the browser's own**, in the order of the tab key, pressed with Space. A click on it, on its label or
   beside it in its cell opens nothing, and a click on the row ticks nothing.

## Consequences

- A selection is still one page, as it was.
- A renderer that does not know `bulkSelect` draws the rows without checkboxes, and the buttons answer that no record is
  selected. "Select page" still works there, unseen, so a host serves the scripts of the version that it runs.
- How many rows are ticked is not said in words. Each checkbox says its own state.
- A list in groups (`sections`) is still drawn from basic components.
