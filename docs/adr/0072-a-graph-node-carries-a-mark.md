# 0072. A graph node carries a mark

- Status: proposed
- Date: 2026-12-31
- Builds on: [0026](0026-a-graph-is-drawn-and-written.md) (a graph is drawn and written from one state);
  [0031](0031-a-mark-fails-towards-unknown.md) (a mark fails towards unknown)

## Context

A graph node says what it is (`kind`), how it stands (`tone`) and how far it is assured (`assurance`). It cannot say how
far it is settled: whether what the node stands for was admitted, is only proposed, is in conflict, or is not known.
Fields, rows and receipt steps say that with a mark, drawn as an outline and always in words. A graph of records whose
settledness differs draws them all alike.

The graph already has one kind of node that is not known: the unresolved one, drawn in a group of its own.

## Decision

1. **A source may give a node a `mark`**, one of `AshA2ui.Mark.marks/0`. Any other value is no mark.
2. **An unresolved node is `unknown`, whatever it says.** The server decides it, as it decides the group the node is
   drawn in (0031: a mark fails towards unknown).
3. **The mark is written as well as drawn.** Its word leads the outline entry's badge and the node's `said`, which the
   drawing takes from the entry, so the two cannot differ (0026).
4. **The admin catalog draws it with the mark's outline**: hatching with a dashed muted line for unknown (words on a
   solid chip), dashed for proposed, solid for admitted, double for conflicting, dotted for stale. `authorized` and
   `observed` change no outline; their word says them.

On the wire: graphView's node and outline entry carry an optional `mark` (admin catalog 3.109). The catalogId is
unchanged.

## Consequences

- A graph without marks is the same state, byte for byte, except that an unresolved node now says `Unknown`.
- A renderer that ignores `mark` draws the node as before; the word is still in what the node says.

## Reversal

The key is optional. Removing it leaves the unresolved group and the words as they were before 3.109.
