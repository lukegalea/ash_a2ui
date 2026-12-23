# 0043. A host names a mark, and a mark keeps its meaning

- Status: proposed
- Date: 2026-12-13
- Amends: [0031](0031-a-mark-fails-towards-unknown.md) (a mark fails towards unknown),
  [0036](0036-a-sign-says-what-a-value-is.md) (a sign says what a value is, and a mark how it is known)

## Context

ADR 0036 gave a matrix a tick and a cross, and left a field without one, since no caller had asked. The same
question is asked of a single value: did both sign, was it confirmed or rejected. There is more to say of it than in a
cell: the value is often who decided and when, and the yes or the no is another field of the same record.

The words of a mark are the library's, and they are general. A decision that was confirmed and one that was rejected
are both "Admitted", which is true of each and tells the reader nothing. A host that may write any word may also write
"Approved" over a suggestion.

## Decision

1. **A field has a `sign`.** `:yes_no` is for a boolean, and its sign has its word, since a single value has no list
   under it that explains the signs. `{:calc, name}` is for a value that tells of a yes or a no, and `name` is a boolean
   of the same record. The compiler asks for a boolean, so that a text that says "no" is never read.
2. **What is neither true nor false is never a no.** An answer that is not there, or that the reader may not see, is
   "Not known" with a question mark. A field that has no value has no sign.
3. **`mark_words` gives a mark, or a state of evidence, the host's own short word**, or a pair for a yes and a no.
   The server writes it, so that every renderer and the basic catalog have it.
4. **A word stands alone only over a value that is admitted or authorized.** There is nothing stronger for it to claim.
   Over every other mark it follows the mark's own: "Proposed: Rule". The library cannot judge a word, in any language,
   so it does not rely on one. The outline is the mark's, whatever the word is.
5. **What the library can see is wrong does not compile**: the word of another mark, a word for a mark that the field
   never has, and a pair where nothing says which of the two it is.
6. **Only a record names the unknown.** A mark that is unknown because nothing was said, or because the reader may not
   see it, keeps the library's word. "No decision yet" over a hidden value would be a claim.
7. **A theme may set a no apart from a yes**, in a matrix too, by its ink and its ground. The outline, the hatching and
   the sign of the mark are not the theme's: they say how it is known. Stock draws both alike, as it did.

## Consequences

- `AshA2ui.Field` has `sign` (`nil`) and `mark_words` (`[]`). A field that declares neither is sent and drawn as before.
- They are a field's. A title of a `row_layout` that needs one declares its mark on the `field`, which is drawn there too.
- A value that has a sign is not edited in its place, since the answer is of the value that is stored.
- A mark may carry `"sign"`, so that "Confirmed" has a tick and "Rejected" a cross. A renderer that does not know it
  draws the word.
- A host that names a mark twice in two languages answers for both. The compiler reads the words as they are written.
- A composed surface cannot declare them, and an import reports it.
