# 0036. A sign says what a value is, and a mark how it is known

- Status: proposed
- Date: 2026-12-13
- Builds on: [0031](0031-a-mark-fails-towards-unknown.md) (a mark fails towards unknown),
  [0032](0032-evidence-decides-the-mark.md) (evidence decides the mark),
  [0034](0034-a-cell-without-one-record-is-unknown.md) (a cell without one record to show is unknown)

## Context

Many matrices ask one question of every cell, and the answer is yes or no. "true" and "false" in each of
them is slow to read, and a tick and a cross are not.

A mark has signs too, and one is a tick: that of evidence `:accepted`. A host that wants ticks can reach
for it, and then a plain "no" is captioned "Established fact". That says how the value is known, in the
place where the reader looks for what it is.

## Decision

1. **The sign of the value is an option of its own**, `cell_sign :yes_no`. It goes with a `cell_mark`,
   with a `cell_evidence`, with the other options, or alone.
2. **It names no field.** The sign is of the `cell_field` itself, so it cannot disagree with the value.
   The compiler asks for a boolean.
3. **There are two signs, and a third case that is neither.** Only `true` and `false` of one record that
   the reader may see have a sign. Every other cell is unknown as ADR 0034 has it, hatched, and never a no.
   A value that is there under a mark nobody vouches for keeps its sign, as any value keeps its words.
4. **The sign takes the place of the word on the screen, and nowhere else.** The server sends "Yes" or
   "No", translated. That is the cell's name to assistive technology and its tooltip, it is under the table
   beside its sign, and it is what the basic catalog draws. A cell whose words say more than "not known"
   ("Hidden", "More than one record", "No value") shows them.
5. **A no is not a refusal.** A tick and a cross differ in their shape, and both have the ink of the mark
   that they are in. Neither is red or green.
6. **A signed cell has one tick.** Accepted evidence leaves out its own there, in the cell and under the
   table. It is still apart from every other state: it alone has a solid line and no sign of a mark, and its
   words are in the tooltip and the cell's name.
7. **The table explains the two apart.** The signs and their words are one list, and the marks another.

## Consequences

- `AshA2ui.Component` has a new key, `cell_sign`, `nil` by default, and a matrix that declares none sends
  what it sent. A matrix that declares only a sign is a marked one, so a missing cell in it is unknown.
- A signed cell has `"sign"` beside its text. A renderer that does not know it draws the word.
- A field that is a yes or a no has no sign on a card or in a table. No caller asked for one.
- The words are "Yes" and "No". Another pair would be another value of the option.
