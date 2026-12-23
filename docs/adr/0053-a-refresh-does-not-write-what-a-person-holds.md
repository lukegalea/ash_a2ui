# 0053. A refresh does not write what a person holds

- Status: proposed
- Date: 2026-12-14

## Context

A page that shows records reads them again when one changes (`AshA2ui.LiveRenderer`'s PubSub refresh). It sent the
whole data model at `/`, as built for a new page: an empty `/form`, closed panels, the query's controls as they were
last applied. The hook kept the rows that a person was editing in place and the drafts of documents, and nothing else.
So whatever a person was doing ended when anybody else wrote anything: the form they were filling in closed, and the
text was gone. A dialog on a row stayed open, but over whichever record a refresh put in that place of the list, and
its Confirm was sent for that record.

A list of exceptions in the client would have to grow with every part of the data model that a person can hold, in
each client. Every client would have to have it.

## Decision

1. **A refresh writes what the server owns. What a person holds is written by the answer to what they did, and by
   nothing else.** What a person holds is `/form`, `/errors`, `/select`, `/prompt`, `/report`, `/chart`, `/export`,
   `/bulk`, `/ui`, the controls of a `/query` and the `search` of a `/context/<name>`. A refresh leaves them out, and
   sends one `updateDataModel` for each path that is left, never `/`. A client keeps them without knowing the rule.
2. **The server still has its say over the record that is open.** It reads it again, as the actor:
   - it is gone, or may no longer be read or changed: the panel closes and empties, and `/ui/feedback` says why; for
     the dialog of a row action, `/prompt/gone/<action>` names the record and says why, and the dialog closes;
   - a field may no longer be read: it is emptied, also where the person wrote in it;
   - it has changed: the values are at `/ui/panel/latest`, beside the form and not in it.
3. **Untouched fields take the new value.** The client gives the values at `/ui/panel/latest` to the fields that are as
   they were when the form opened. A field the person changed or cleared stays theirs, and a nested list counts as one
   field. The field that has the focus takes it when the person leaves it. The version that an action compares is
   never in `latest`: the save still meets the server's own check, as it did.
4. **What is kept is of one record and one form.** The server remembers the form that is open from the answer that
   opened it, and forgets it when the form closes or opens on another record.
5. **A dialog is of the record it was opened on.** It remembers its id, Confirm is sent for that id, and it stays open
   when the row leaves the list, until the server says the record is gone.
6. **The focus, the caret and what is typed into a cell go with their record**, not with its place in the list.
7. **`AshA2ui.Refresh` is the rule**, for a transport of a host's own. A host that still pushes the whole data model
   starts the surface again, as before.

## Consequences

- An older client works with a newer server: it keeps the form, the errors and what is chosen, as the paths are no
  longer written. It does not take the new values of untouched fields, close a dialog whose record is gone, or keep
  the focus on its record.
- A newer client with an older server keeps the rows and drafts it kept before, and nothing more.
- A refresh is several messages where it was one. Each is smaller than the whole data model was.
- When the LiveView joins again (`createSurface`), the page starts again, as it did.
