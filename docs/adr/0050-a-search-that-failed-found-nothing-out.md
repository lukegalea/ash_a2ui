# 0050. A search that could not be done has not found nothing

- Status: proposed
- Date: 2026-12-14

## Context

`AshA2ui.Shell.Search` looks a typed reference up in the surfaces that a person may search, and says apart what it found
and where it could not look. The shell did not draw it. A host that wanted records in the launcher had to copy the
component: its rows, its keys, the pause in typing, and the line for a search that could not be done.

A lookup is not like the filter of the launcher. It reads the database, so it can be slow and it can fail, and the person
goes on typing while it runs.

## Decision

1. **The host says as whom to read**, in `c:AshA2ui.Shell.Host.search_opts/1`. That callback is the option: with it and
   `searchable/1` the launcher lists records, and without it the launcher is as it was. Only the host knows the actor and
   the tenant, and a read without them would be wrong, so there is no default.
2. **The read is a task of the component, after a pause of 150 ms.** The next key ends a pause. It does not end a read,
   because a process that is killed in a query takes its database connection with it. An answer that is no longer asked for
   is dropped.
3. **Records come after the surfaces**, so that their coming never moves the row that Enter runs. Enter before the answer
   waits for it, and opens the record only if the answer is one record, no surface matched, and everything was searched.
4. **"No record found." is said only when everything was searched.** Otherwise the launcher names the surfaces that it
   could not search, beside whatever it found, with a button that looks again.
5. **What came of it stands under the list, in a `status` and an `alert`**, and not as rows: an arrow key never lands on a
   message, and a screen reader hears it without leaving the input.
6. **A record is named by the `label` of its entry**, read as the same actor. Two records with one reference are told apart
   by it. A label that the actor may not see is left out, and not the record.

## Consequences

- A reference is compared whole. This is not a search in the words of a record.
- At most 5 records of one surface and 8 in all are listed. The launcher says that there are more, and not how many.
- The words for records are translated with the options of `AshA2ui.L10n`. The other words of the shell are English still.
- A host's deep link is checked again when a record is opened, as for `/open`.
