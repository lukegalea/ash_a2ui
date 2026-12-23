# 0048. A record says why a measure is not known, and that its evidence needs no mark

- Status: proposed
- Date: 2026-12-14
- Amends: [0033](0033-an-unmeasured-value-is-not-zero.md) (what is said of a number that is not known),
  [0044](0044-a-list-says-once-what-every-row-does.md) (evidence has no `:none`)

## Context

A number that a record does not have is "not known" ([0033](0033-an-unmeasured-value-is-not-zero.md)). Often the record
knows why: nobody has proposed anything yet that could disagree. A value can say so (`empty_text {:calc, name}`), and the
measure beside it could not.

[0044](0044-a-list-says-once-what-every-row-does.md) lets a record say that its value has no mark, for a `mark` and not
for `evidence`: "a value has evidence, or nothing establishes it". That holds for one value. In a list whose titles have
the state of their evidence, the rows that rest on nothing that has to be shown were hatched as unknown, or the host
gave up the states for a `mark`, which does not have them.

## Decision

1. **`assurance_empty_text` and `disagreement_empty_text` on a `field`** read the reason from another public field of
   the record, as `empty_text {:calc, name}` does. There is no literal: one reason for every record would be given where
   nobody knows it.
2. **The reason stands after "not known", never in place of it.** The library cannot read the words. "0%" or "Low" alone
   beside an empty bar would be taken for the number. The bar is hatched, as without a reason.
3. **Only a number that is `nil` has a reason.** One that is out of its range is a mistake, and the reason of another case
   would hide it. A number that the reader may not see has none, since that there is none would tell them of it, and a
   reason that they may not see is not given.
4. **The calculation of an `evidence` may return `:none`**, and that record's value has no mark. It has to be said, as for
   a mark: `nil`, another word, and what the reader may not see, or that is computed from that, stay unknown. It is no
   state, so it decides no mark, has no word and cannot be given one. Both `mark` and `evidence` on one value still do not
   compile.

## Consequences

- Before, `:none` from an `evidence` was unknown, as any word that is no state. A host that returned it for "there is no
  evidence" loses the hatching there. It should return `nil`.
- What is sent has the shape that it had, so a renderer of an earlier version draws both.
- What an agent composes cannot set the reasons (`AshA2ui.Dynamic`), and an import reports it.
