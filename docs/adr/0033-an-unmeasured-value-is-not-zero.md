# 0033. How far a value was tested, and how far its sources disagree

- Status: proposed
- Date: 2026-12-13
- Builds on: [0031](0031-a-mark-fails-towards-unknown.md) (six marks, unknown by default),
  [0032](0032-evidence-decides-the-mark.md) (evidence decides the mark)

## Context

Two values with the same mark are not equally well founded. One suggestion has passed four of five
checks and another none. One value is unknown because two sources differ a little, another because they
have nothing in common. Both are amounts, and a mark is a kind. An amount drawn as a mark would need
more marks, or a colour.

## Decision

1. **Two options, each read from the record**: `assurance {:calc, name}`, a whole number from 0 to 5,
   and `disagreement {:calc, name}`, a number from 0.0 to 1.0. They go where `mark` goes, with one or
   without.
2. **They are not marks and decide none.** Five ticks filled do not admit a value. A host that wants
   the one to follow from the other computes both.
3. **A number that is not known is not 0.** 0 of 5 says that the value was tested and passed nothing,
   and 0% that the sources agree. `nil`, a number out of its range or of another kind, and everything
   that ADR 0031 hides, is "not known", said in words and drawn hatched.
4. **Nothing is rounded into an answer.** 0.001 is 1% and 0.999 is 99%. Only none is 0%, and only all
   is 100%.
5. **The shapes are their own.** Assurance is five ticks. Disagreement is a bar split in the middle,
   whose two arms grow away from each other, and the split stays when both are full, so that it does
   not look like a measure that is complete. Both always have their words, as the name and the tooltip
   in a dense row.
6. **The steps are the host's.** What the third of five means differs from one kind of value to
   another, so the library counts them and does not name them.
7. **One number, not the shares.** `disagreement` says how far, not between whom. A page that has to
   show each candidate's share shows them as values.

## Consequences

- `AshA2ui.Field` and `AshA2ui.RowLayout` have two new keys, `assurance` and `disagreement`, `nil` by
  default.
- The compiler refuses them where it refuses a mark (ADR 0031, decisions 5 and 7).
- The basic catalog says both in words.
- A composed surface shows a value's own, from `<field>_assurance` and `<field>_disagreement`.
- A change that is not saved has neither.
