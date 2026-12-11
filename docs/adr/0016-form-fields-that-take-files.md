# 0016. Form fields that take files: the browser keeps them, LiveView's uploads carry them with the submit

- Status: proposed
- Date: 2026-12-11
- Builds on: [0005](0005-the-surface-protocol-is-a2ui-1-0-only-with-one-call-and-one-outcome-path.md)
  (one call path, one outcome map), [0006](0006-the-js-elixir-boundary.md) (the server decides
  meaning, the browser draws), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md)
  (client input names things, the server resolves them), [0010](0010-editing-a-record-in-place.md)
  (drafts live on the client until one write) and [0001](0001-custom-component-catalogs.md)
  section 8 (an additive minor, admin catalog 3.32.0).

## Context

A form surface binds text, choices, dates and numbers to an action's arguments, but not a
file, so a page that takes one is a hand-written LiveView beside its surfaces (#149). Some
flows need more than one file: a step where the person attaches several supporting files
before the final submit, each with its own limits, listed so they can be previewed and
removed, and kept while the person goes back to an earlier step and returns (#206).

Files are not values. They do not fit in the data model or in an `ashAction` call's context,
which are JSON. LiveView already has a transport for them, `allow_upload/3`: a
`live_file_input`, a channel per file, `accept`, `max_file_size` and `max_entries` checked on
the server, and `consume_uploaded_entries/3` to take them. A hook can hand files to that input
with `this.upload(name, files)`. The open questions are when the files cross, where they are
kept until then, and how the submit and the files meet on the server.

Three places to keep them were weighed:

- **Upload on choose, keep them in the LiveView** (entries consumed as they finish, held in
  assigns). Every choice crosses the wire at once, and a Remove has to reach the server. The
  LiveView process dies on a navigation to another LiveView, so a flow whose pages are
  separate LiveViews loses the files, which is the case #206 names.
- **Upload on choose, keep them in a server store** keyed by a token the client carries. It
  survives navigation, but it needs a store behaviour, a signed token so a client cannot name
  another person's files, and a sweeper for files a person abandoned. That is a storage
  product, not a form field.
- **Keep them in the browser, send them with the submit.** The browser already has the files.
  A store held on `globalThis` outlives a surface and a live navigation (the JS runtime stays),
  Preview reads the file locally (an object URL), Remove forgets it, and nothing is left on
  the server when a person walks away. The cost: a full page load forgets them, and the
  transfer waits for the submit.

## Decision

1. **A form field over an `Ash.Type.File` argument takes files.** `:file` takes one, `{:array,
   :file}` several. The field's widget defaults to `:file_upload`. Its limits are declared on
   the `argument` entity, beside its `label`, `help` (the line under the drop zone) and
   `placeholder` (the call to choose): `accept` (extensions and MIME types, as `allow_upload/3`
   takes them), `max_file_size` (bytes, default LiveView's 8 MB) and `max_files` (a list
   only, default 10). The verifier refuses the limits on an argument that is not a file on
   every action that takes it, `max_files` on a single file, and an `accept` entry that is
   neither an extension nor a MIME type.
2. **The browser keeps the files until the submit.** The admin `fileUpload` element adds the
   chosen files to an upload store keyed by surface id and field, and mirrors it into the
   field's value, `/form/<field>`, as descriptions (`[{id, name, type, size}]`) for drawing.
   The store is the source: a data-model refresh, or the page drawn again after a live
   navigation, finds the descriptions written back from it. A single-file field's new choice
   replaces its file.
3. **Each file is checked as it is chosen, on its own.** Type (its extension, its type, or a
   listed `image/*`-style family), size, then how many the field already holds. A refused file
   is listed with its own error and left out; the files already chosen stay. The words are the
   server's, with the limits already in them ("This file is larger than 100 MB.").
4. **The files cross with the submit, through LiveView's own uploads.** For each upload field
   of the main surface, `AshA2ui.LiveRenderer` calls `allow_upload/3` under the field's name
   with the field's limits and `auto_upload: true`, and draws a hidden form of
   `live_file_input`s. When a `submit_form` call goes out, the hook hands each field's files
   to its input (`this.upload`) and sends the call with `_uploads: {<field>: count}`, a
   transport key (ADR 0005's `_` keys are the transport's). The LiveView holds the call until
   that many entries of each field have arrived, rechecking on each upload change and progress
   event, so the order in which the channel delivers the files and the call does not matter.
5. **The server hands the action the files that arrived, never the descriptions.** The
   LiveRenderer consumes the entries into `Plug.Upload` structs (copies in the LiveView's own
   temporary files, removed once the action has run), which `Ash.Type.File` casts, and passes
   them to `AshA2ui.ActionHandler.handle/3` as `:uploads`. The handler replaces whatever the
   client's values hold under each upload field (ADR 0009: the client describes, the server
   resolves). A field with no files sent is left out, so the action's default stands. The
   action handler stays transport-agnostic: another transport passes `:uploads` its own way.
6. **A file LiveView refuses refuses the submit at its field.** LiveView checks `accept`,
   `max_file_size` and `max_entries` again. An entry it refuses, or one that failed in
   transit, makes the handler answer the call as a validation failure at `/errors/<field>`,
   naming each file and its problem, and nothing runs. Every entry is settled with the
   answer, and the browser still holds the files, so the next submit sends them again.
7. **A success forgets the files.** The hook remembers which calls carried files. When a
   batch answers one with a success, it forgets the surface's files before the batch's
   `/form` reset is applied, so the field comes back empty. Any other answer keeps them.
8. **Next on a stepped form never judges the files.** `wizard_next` carries no files, so an
   upload field's error is left out of its report; the files are checked with the submit.
9. **Admin catalog only.** The basic catalog has no upload input and draws nothing for the
   field. The `:surfaces` of a LiveRenderer take no files: one form per page takes them, the
   main surface's.

## Consequences

- Admin catalog 3.32.0, additive: one new component, `fileUpload`. No existing component or
  action changes; `submit_form` gains an optional transport key and the handler an optional
  `:uploads` option.
- A flow whose pages are separate LiveViews in one `live_session` keeps the files across a
  live navigation away and back. A full page load, or a navigation across `live_session`s,
  forgets them; a page that must survive a reload stores the files through its own action.
- A large file crosses when the person submits, not when they choose it. The submit's pending
  state covers the transfer; there is no per-file progress bar.
- The action gets the files as `Plug.Upload` structs whose files are removed after it runs.
  An action that keeps a file (an evidence store, an object bucket) copies or streams it
  inside the action.
- A transfer that fails on the client without telling the server leaves the held submit
  waiting until the page reconnects. LiveView reports writer failures to the server, which
  this design answers (decision 6); a broken socket rebuilds the page anyway.
- #149's single file is the same field with `:file`. Per-file progress, which #149 also
  mentions, is not drawn.
