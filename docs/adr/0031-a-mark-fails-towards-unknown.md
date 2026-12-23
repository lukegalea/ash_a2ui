# 0031. A mark fails towards unknown

- Status: proposed
- Date: 2026-12-13
- Builds on: [0024](0024-a-receipt-says-what-it-does-not-know.md) (what is not known is said),
  [0027](0027-a-spec-names-its-sources.md) (a composed surface says nothing the host decides),
  [0029](0029-a-tone-is-drawn-and-asks-nothing.md) (colour alone says nothing)

## Context

A page shows values that a person accepted beside values that a model suggested, that a feed recorded,
or that were right until something changed. Drawn alike, they read as equally true. A `review`
(catalog 3.1) says whether a person checked a value that was filled in, and `receipt` (3.53) where a
value came from. Neither says, at a glance and for every value, how far to trust it.

A mark that is sometimes missing is worse than none: the reader takes the bare value for a good one.
So the question that decides the design is what is drawn when the mark cannot be had.

## Decision

1. **Six marks, and the library owns them**: `:proposed`, `:observed`, `:admitted`, `:authorized`,
   `:unknown`, `:stale`. A host picks one, and adds none. `mark` is an option of a `field` (its value)
   and of a `row_layout` (its title), a mark or `{:calc, name}`.
2. **Observed is not admitted.** That a source recorded a value does not make it a fact, so the two
   have names, words and shapes of their own, and nothing in the library sorts, groups or counts by a
   mark. The shape of `:observed` is open: corner brackets, no side, no ground.
3. **Everything that is not a mark is `:unknown`.** A field that declares a mark always has one. A
   record's mark that is `nil`, another word, was not read, failed, or is hidden by a field policy is
   `:unknown`, decided on the server and again by the element that draws it. A field that declares no
   mark has none, which says nothing about its value.
4. **A value the reader may not see is `:unknown`**, whatever its record says of it, and so is a value
   that is not there under a mark declared for every record. A mark read from a record may say
   `:admitted` of an empty value: "read, and there is none".
5. **A mark does not tell what it was computed from.** The library reads which fields an expression,
   an aggregate or a module calculation's `load/3` uses. Where the reader may not see one of them, the
   mark is `:unknown`. A field of another record cannot be checked with the row, so a mark computed
   from one that a field policy may hide does not compile, unless the mark has a field policy of its
   own: then the host has said who may see it.
6. **`:authorized` is for a grant or an effect.** It does not compile on a resource that declares no
   `effects`, and a record of one that says it is `:unknown`. The library looks for the section by its
   name and depends on no package that has it.
7. **No place draws the value without its mark.** A marked field in a matrix, an alert, a cell edited
   in its row, a value folded into another column, or the header of a group does not compile. A marked
   field with no value is not hidden by `hide_empty`.
8. **The shape is the meaning, and a theme does not set it.** Dashed, corner brackets, solid, solid
   with a notch, hatched, dotted. Each has its word too. A theme sets the ink, the ground and the
   width of the line. Hatching means unknown and nothing else. A mark is flat and square and has no
   pointer, so it is not taken for a button.
9. **A composed surface shows the mark a record gives, and no other.** In a spec, `mark` is only
   `{"calc": "<field>_mark"}`. It can neither choose a mark nor show a value under another's.
10. **An unsaved change is `:unknown`.** The mark is of the value the record holds.

## Consequences

- `AshA2ui.Field` and `AshA2ui.RowLayout` have a new key, `mark`, `nil` by default.
- The basic catalog has no component for an outline. It says the mark in words, beside the value.
- A renderer of an earlier catalog ignores `mark` and shows the value bare. A host that renders with
  its own copy of the elements upgrades them before it declares a mark.
- A CSV export, the inputs of a form, a page header and a table's notes show no marks.
- A composed surface can leave a mark out. The value is then drawn without one.
- A mark computed outside the data layer, by a module calculation that does not say in `load/3` what
  it reads, is not caught by decision 5.
