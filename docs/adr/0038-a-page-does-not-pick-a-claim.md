# 0038. A page does not pick one of the claims

- Status: proposed
- Date: 2026-12-13
- Amends: [0024](0024-a-receipt-says-what-it-does-not-know.md) (a step can be conflicting)

## Context

A mark says that the sources of a value disagree (ADR 0037), and it is drawn round a value. Which
one? The record holds the last that was written, or the first that was read. A page that shows it
inside the mark has picked it, and a reader in a hurry reads the number and not the mark.

What each source says is in the host's data, under its policies. Some of it may be for other readers.
A page that leaves those claims out tells the reader that there are fewer, and two claims that agree
look settled. A page that names their source has disclosed something.

## Decision

1. **`claims {:calc, :name}` on a field** names a public field of the same record that returns a list:
   what each source says, who, and when. It is read as `evidence` is, so nothing new is declared about
   where claims live, and the host decides their order.
2. **They are drawn while the value is in conflict**, as its `evidence` or its `mark` says, in the
   place of the value. The value of the record is then not sent, so that no renderer can draw it. In any
   other state the field is as it was. The list does not decide that there is a conflict: it would be a
   second rule for the same thing.
3. **All claims are drawn alike**, in the order they came in. A place with one line has how many there
   are.
4. **What the reader may not read is counted.** The host returns `:withheld` for it, since only the host
   can know of a record that a policy filtered away. A claim whose value a field policy hides is
   withheld too. Nothing else is said of either: not the source, not the time.
5. **What cannot be read is not left out.** An entry that is no claim is counted as one that could not be
   read. A list that was not read, or that is computed from a field the reader may not see, is "not
   known". Neither falls back to the value of the record.
6. **A step of a receipt takes the same list** as its value, and is then `conflicting` whatever mark the
   source gave it. A gap still wins: what is not known is not in conflict.
7. **A field with claims is not edited in its place.** An input starts from a value, and there is none
   to start from. An action settles it.

## Consequences

- A renderer that does not know `claims` draws an empty value with its mark.
- How far the sources disagree is still `disagreement` (ADR 0033), beside the mark.
- A form edits the stored value, and an export has it, since both are of what is stored.
- A composed surface cannot ask for claims yet. It is told so.
