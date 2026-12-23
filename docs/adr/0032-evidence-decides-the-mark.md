# 0032. Evidence decides the mark

- Status: proposed
- Date: 2026-12-13
- Builds on: [0031](0031-a-mark-fails-towards-unknown.md) (six marks, unknown by default)

## Context

A mark says how far to trust a value. Where a value rests on evidence, the reader also needs the
reason: a suggestion that a document was submitted for is not one that was inferred, and a value that
is unknown because two sources disagree needs other work than one nobody has checked. A host could
say that in a badge beside the mark, and then the two can disagree.

## Decision

1. **`evidence {:calc, name}` goes where `mark` goes**: on a `field` and on a `row_layout`. It reads
   the state from a public field of the record. It takes no state of its own, since evidence is about
   one record's value.
2. **Eight states, and each decides one mark**: `:observed` is observed; `:inferred` and `:submitted`
   are proposed; `:accepted` and `:established` are admitted; `:unverified` and `:conflicting` are
   unknown; `:stale` is stale. No state is `:authorized`: evidence supports a fact, and a grant is
   not one.
3. **One value has a mark or evidence, not both.** Both on one field, both on one row layout, or one
   on each for the same title, does not compile.
4. **Each channel keeps its own signs.** The mark has the outline and the pattern. Evidence has the
   glyph, the words and the tint. Two states of one mark have the same outline and are told apart
   without colour by the glyph and the words.
5. **What is not a state is the mark `:unknown`**, in that mark's words and with no state. Everything
   ADR 0031 says of a mark that is hidden, missing or computed from a hidden field holds for a state.
   `:unverified` is something a host says; the library never says it for one.
6. **It travels in the mark.** `_mark_<field>` carries `evidence` beside `mark` and `label`, so a
   renderer of catalog 3.62 draws the right outline with the state's words. An element that is sent a
   state with a mark it does not decide draws unknown, and does not choose between them.
7. **A theme may tint a state**, its ink and its ground. Until it does, a state has the colours of
   every mark. `:observed` has no ground to tint.

## Consequences

- `AshA2ui.Field` and `AshA2ui.RowLayout` have a new key, `evidence`, `nil` by default.
- The basic catalog says the state in words.
- A composed surface shows a value's own evidence, from `<field>_evidence`, and no other.
- Compact rows show the glyph and not the words, which the cell's accessible name and title have.
