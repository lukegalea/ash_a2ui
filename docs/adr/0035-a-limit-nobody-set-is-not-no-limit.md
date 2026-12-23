# 0035. A limit that nobody set is not "no limit"

- Status: proposed
- Date: 2026-12-13
- Builds on: [0031](0031-a-mark-fails-towards-unknown.md) (what is not known is said to be),
  [0033](0033-an-unmeasured-value-is-not-zero.md) (a number that is not known is not 0)

## Context

A budget is read as a share: how much of it is spent. A bar shows that at once, and it has a full and an
empty end, so it also says something of records that have no share. A budget without a limit drawn full
looks exhausted and drawn empty looks untouched. One that nobody entered looks the same as either.

A column that holds a limit is `nil` for both: for "there is none" and for "nobody said".

## Decision

1. **`meter` is an option of the field that holds the value**, and names the field that holds the limit:
   `meter maximum: {:calc, name}`. The share is computed here and not by the host.
2. **`nil` is not known.** A record has no limit where another field says so, `unlimited: {:calc, name}`,
   with `true`. A record that says so and has a limit contradicts itself, and is not known.
3. **Four states, each with a shape and words of its own**: a bar that is filled as far, a full bar with a
   part past its end, a line that is no bar, and a hatched one. Only what is not known is hatched.
4. **Nothing is rounded into an end.** Only 0 is drawn empty, and only the limit itself full.
5. **The tone is colour and no more.** A value over its limit is `danger` unless the host says otherwise,
   and is over in its shape and its words under any tone.
6. **The numbers are written by the renderer**, in the reader's locale as the value beside them, into words
   that the server translates. The element is a `meter` to assistive technology, with the whole sentence
   as its value.
7. **Both are numbers.** An amount with a currency has a calculation that returns its number. Two amounts
   are only a share when they are of one currency, and the host knows that.

## Consequences

- `AshA2ui.Field` has a new key, `meter`, `nil` by default.
- The compiler refuses it where it refuses a mark, and beside `source`, `steps` and `pairs`.
- A limit computed from a field that the reader may not see is not known, as for a mark.
- The basic catalog says the words. A composed surface has no meter: importing a surface reports it.
- A change that is not saved has its share not known until it is.
