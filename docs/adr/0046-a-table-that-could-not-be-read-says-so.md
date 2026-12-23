# 0046. A table that could not be read says so

- Status: proposed
- Date: 2026-12-14

## Context

A page with five tables was lost when the read of one of them failed: building the surface raised, and the four others,
which had been read, were not shown.

A host can depend on that. One that offers its surfaces as a list leaves out those which raise, and one that looks for
the third row of a table takes a table without rows to mean that there is none.

The danger in drawing such a page is that a table without rows is also what a table looks like that has none. "No open
incidents" and "the incidents could not be read" ask a reader for opposite things.

## Decision

1. **The caller asks for it**: `read_errors: :show`, on `AshA2ui.LiveRenderer` or on the three functions that read.
   It is not declared on the surface, because what depends on the raise is the code that calls. The default is as it was.
2. **It is a state of the table and not a message beside it.** Its words are where the words for no records would be, on
   every catalog. The admin catalog is told `failed`, draws it as a failure and announces it, and then draws none of
   what is declared for no records: no title, no icon, no button that clears a search.
3. **No records, not the old ones.** Rows that were read a minute ago look like rows that were read now.
4. **Nothing is counted.** A total is "Not known" or absent, never 0.
5. **An act that was done is reported as done.** Where the table cannot be read again after it, the act succeeded and the
   table says that it could not be read. An action that only reads (a query, selecting every row) is answered with a
   failure.
6. **What says something about the reader or the request still fails whole**: an error that is or contains a refusal, and
   an invalid request. Drawn as a state, a refusal would look like a fault that passes. A timeout is an invalid request
   to Ash, and is taken here for what it is.
7. **The table names no reason.** The error goes to the log.

## Consequences

- An export and a bulk action read the records on the server when they are asked for, so they fail with the table and
  need no state of their own.
- There is no button to try again. A search, a filter, an act, a broadcast or opening the page anew reads the table.
- A context, a report and the options of a field are not tables, and still fail the page.
- A host of its own transport that asks for this has to look at `/_read_failed` before it takes `[]` to mean none.
