# 0047. A mark may stand beside a title, and keeps its word

- Status: proposed
- Date: 2026-12-14
- Amends: [0031](0031-a-mark-fails-towards-unknown.md) (a mark is drawn round its value)

## Context

In a list whose titles have no mark but for a few ([0044](0044-a-list-says-once-what-every-row-does.md)), the box round
the one that is stale makes its row higher than the others and its name the last thing in it. The mark says something
about the record, whose name is not in doubt.

Two sets of words were the library's alone: "Assurance: 3 of 5" does not say what was passed, and in a matrix of rules
"Yes" does not say that the rule holds.

A host also asked for its own word alone on a value that is not decided, "Ask next" in place of "Inferred: Ask next".

## Decision

1. **`mark_place :beside` on a `row_layout`** draws the title's mark as its sign, in its own outline, after the title. It
   is the title's only: a value in a cell or on a card is what its mark is about, and keeps it round it.
2. **The word is never lost.** It is the name of the sign, read before the title as it was, and its tooltip. A mark that
   has no sign and is told by its outline has its word written there. The basic catalog writes every word.
3. **The steps of an assurance have names, or none has.** A value that passed none, or of which that is not known, is
   described as before: there is no name for that.
4. **The words for a yes and a no of a matrix** are two, different, and neither is the library's for the other or for what
   is not known.
5. **The host's word is not alone on a value that is not settled**, as [0043](0043-a-host-names-a-mark-and-a-mark-keeps-its-meaning.md)
   says. The library cannot read the word. "Final" alone in a dashed outline would leave the outline as the only thing
   that says otherwise, and a screen reader does not read outlines. Keeping the mark's word for assistive technology only
   would tell two readers two things. A page that wants "Ask next" to be what is read first has the field's label for it.

## Consequences

- On a screen without a pointer there is no tooltip, and a sign alone is read by those who know it. A list whose marks
  differ from row to row is better with the words, which is the default.
- What an agent composes cannot set these words (`AshA2ui.Dynamic`), as it cannot set those of a mark.
