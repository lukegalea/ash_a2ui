# 0034. A cell without one record to show is unknown

- Status: proposed
- Date: 2026-12-13
- Builds on: [0031](0031-a-mark-fails-towards-unknown.md) (a mark fails towards unknown),
  [0033](0033-an-unmeasured-value-is-not-zero.md) (a number that is not known is not 0),
  [0024](0024-a-receipt-says-what-it-does-not-know.md) (a receipt is read as its reader)

## Context

A matrix has a cell for every row and every column, and a record for only some of them. A list shows
what there is. A matrix also shows what there is not, and has to say something there.

It says "Not recorded". That is not always true. The record may be one that this reader may not see,
one that a search left out or one on the next page. The matrix also shows the first record it reads
where a row and a column have two.

A matrix is drawn with basic components, a text for each cell. Nothing there can draw the outline of a
mark or put a button beside a value, so marks and receipts were refused in one.

## Decision

1. **The options of a cell are those of a field**: `cell_mark`, `cell_evidence`, `cell_assurance`,
   `cell_disagreement` and `cell_receipt`, each `{:calc, name}`, read from the cell's own record, with
   the refusals they have on a field. A matrix that declares one of them is a marked matrix. One that
   declares none sends what it sent before.
2. **A cell of a marked matrix shows one record, or is unknown.** It is unknown where there is no
   record, and it says "Not known" whether there is none, or one that is hidden, left out or on another
   page. What says the same cannot tell one of them from another.
3. **Two records are none.** The first one read is not more true than the second. The cell says "More
   than one record", of those that its reader may see. While the query has more records than it read, a
   cell with one may have a second that was not read, so its value is shown and its mark is unknown.
4. **A place that its reader may not see is no place.** A record whose row or column is masked has its
   value in no cell, since the cell would say where it belongs. The same holds for one whose row or
   column was not read. A place is a value of the record and not its words: two people of one name have a
   row each, and a person whom the reader may not see is "Not known", and not "No value".
5. **An empty value needs a mark that vouches for it.** Under one it is "No value", and without one it
   is not known.
6. **The grid is one element**, `matrixGrid`, and not one for each cell. The headers, the keys and the
   scrolling are the table's, and 2,400 elements with a binding each are slow to make. It is a real
   `<table>` with row and column headers. With receipts it is a WAI-ARIA grid, because a tab stop for
   each of 2,400 buttons is no way through a page.
7. **The address of a receipt is the server's to judge.** A cell sends the address that its record
   carried, and the browser may send another. The source reads either as this reader, as everywhere.
8. **What a field declares is not dropped in a cell.** A field with a mark compiles in a matrix only
   where the cells have the same one.

## Consequences

- `AshA2ui.Component` has five new keys, `nil` by default.
- The wording of a matrix without marks is unchanged, "Not recorded" included, and so is which record
  it shows. A host that wants it to say what it does not know declares a mark.
- The basic catalog says under each cell, in words, what is beside it.
- A composed surface shows a cell's own, from `<cell_field>_mark` and the others.
- A marked matrix is for a query that reads all of its records. Over pages every mark is unknown. Give the
  query a `page_size` that holds them, and a `max_page_size` that allows it.
- `row_actions` stay refused: an action on a row of a matrix would be one on many records.
