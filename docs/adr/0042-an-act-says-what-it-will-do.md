# 0042. An act says what it will do, or that this is not known

- Status: proposed
- Date: 2026-12-13

## Context

A confirmation asks whether the reader is sure, and gives them nothing to be sure of. What an act does beyond its name (a
mail that goes out, a record that closes) is known to the code that does it. A dialog that shows it helps, and one that
shows it wrongly is worse than none: an empty space where a list failed to load reads as "nothing happens".

## Decision

1. **The host declares the preview**, as a calculation that returns sentences: `effects :release_effects` on the
   surface's `action`. The library does not work it out from the action, whose hooks and notifiers it cannot see into.
   It is declared on the surface, unlike a refusal (ADR 0041), because it refuses nothing and only a surface asks.
2. **Only an empty list says that there is nothing more.** `nil`, no list, a failure, an answer that does not come and
   an answer that cannot be read are said to be not known, with the words that there can be effects which are not shown.
   Effects that are withheld or cannot be read are counted beside those that are told.
3. **What is hidden from the reader is not told by it**, by the same rule as for the reasons of a refusal.
4. **It is read when the dialog opens, for one record and as the reader.** With the rows it would be computed for every
   row of a table to be seen for one, and could be old when it is read.
5. **The act waits for the answer and not for a good one.** While the preview is read it cannot be confirmed. After ten
   seconds it is not known, and the reader decides. A preview that could block an act would be a second rule beside the
   one that refuses it.
6. **What is confirmed is run on the record that was asked about**, also when the page has changed under the dialog.

## Consequences

- A button that declares it asks first. `confirm :destructive` is not needed beside it, and colours the button that
  confirms when it is there.
- A press costs a call before the dialog has its answer. The dialog is there at once and says that it is reading.
- `AshA2ui.LiveRenderer` reads the preview beside the page's process. Read in it, one that does not come would hold up
  the act, which can be confirmed without it, and everything else on the page. There is one at a time: the one of a
  dialog that was closed ends when the next is asked for.
- Nothing holds the action to its preview. A host that computes both from one function keeps them together.
- Prompts, bulk actions, field actions, a form's submit and the basic catalog do not show it.
