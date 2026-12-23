# 0037. Sources that disagree are not unknown

- Status: proposed
- Date: 2026-12-13
- Amends: [0031](0031-a-mark-fails-towards-unknown.md) (a seventh mark),
  [0032](0032-evidence-decides-the-mark.md) (what `:conflicting` decides)

## Context

Evidence that conflicts decided the mark `:unknown` (ADR 0032), so a value that two sources dispute
was hatched like one that nobody has looked at. They are not alike. Of one, something is known, and
more than once: a person has to settle it. Of the other there is nothing, and a person has to go and
look. In a dense row and in a matrix, where a mark has no words, only the sign told them apart.

Hatching means unknown and nothing else. While a disputed value had it, it meant two things.

## Decision

1. **There is a seventh mark, `:conflicting`**: the value's sources disagree, and nobody has settled
   it. A record or a surface may say it, as any other mark.
2. **`evidence :conflicting` decides it**, and nothing else does. `:unverified` is the one state that
   still decides `:unknown`. What is not a state, or may not be seen, is `:unknown` as before: the
   library does not say that sources disagree unless the record does.
3. **It is drawn as two lines**, closed on every side, each as thick as the line of any other mark and
   with as much paper between them. They are a border, so forced colours and paper keep them. A theme
   that rules one edge of a notice twice has not drawn a mark: a mark has all four.
4. **It vouches for nothing.** An empty value in a cell of a matrix is "Not known" under it, as under
   `:unknown`: the sources have not settled that there is no value.
5. **It has no token of its own.** Its line, its ink and its ground are those of every mark, and where
   evidence decided it those of `evidence-conflicting`, as they were.

## Consequences

- A surface that declares `evidence` draws another outline round a value in that state. The words, the
  sign and the tint are the same.
- A renderer of an earlier catalog draws it as unknown, under that name, because it draws so every mark
  that it does not know. It does not draw it as settled.
- How far the sources disagree is still `disagreement` (ADR 0033), a bar beside the mark.
