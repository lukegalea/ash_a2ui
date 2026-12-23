# 0018. A carried document's page that takes files: its upload fields go with the document's submit

- Status: proposed
- Date: 2026-12-11
- Builds on: [0016](0016-an-editable-document-as-a-step-of-a-flow.md) (an editable
  document's action run from a later page), [0017](0017-form-fields-that-take-files.md)
  (form fields that take files, carried by LiveView's uploads with the submit) and
  [0001](0001-custom-component-catalogs.md) section 8 (an additive minor, admin catalog
  3.43.0).

## Context

A flow that reviews a document on one page and creates the record from a later one (ADR
0016) often uses that later page to attach files: the record's supporting documents, say,
attached after the values are checked and before the record is made. The files are
arguments of the document's action. ADR 0017 gave a `:form` field over an `Ash.Type.File`
argument, but its files go with that form's `submit_form`, through that form's action. The
later page's submit is the carried document's `document_submit`, which takes no files: a
form on that page would be a second submit with a second action, and the document's values
would not reach it.

## Decision

1. **`carried_document` takes `fields`.** Each is a file argument (`:file` or `{:array,
   :file}`) of the document's action, on the resource of `from`. The verifier refuses any
   other name when it can load `from`. The limits are the page's `argument` entity of that
   name, as a form field's are (ADR 0017, decision 1); the argument verifier reads `from`'s
   actions for these names, since the page's own resource may not have them.
2. **The page draws each as the admin `fileUpload`**, before the document's bar, bound to
   `/form/<field>` as a form's upload field is. The browser keeps the files by surface and
   field (ADR 0017, decision 2), so they are kept while the person goes back to the
   document's step and returns, within one `live_session`.
3. **The document's submit carries the files.** The hook sends a `document_submit` after
   the surface's files, with `_uploads`, as it does a `submit_form`. `AshA2ui.LiveRenderer`
   allows the page's upload fields and holds the submit until they arrive, unchanged; the
   handler adds the files to the action's params beside the parsed values, the source's
   `inputs`, the pending values and the confirmation. A field with no files is left out,
   so the action's default stands. The descriptions in `/form` never reach the action.
4. **A refused file refuses the submit at its field.** A file the transport refused
   (ADR 0017, decision 6) answers with `/errors/<field>`, naming the file, and nothing runs.
   An action error on a file field, or on one of its items (`path: [:attachments, 2]`),
   is written to `/errors/<field>` (the messages joined), not to the general message, and
   every outcome of such a page rewrites `/errors`, so a fixed file loses its message on
   the next submit.
5. **A success forgets the files**, as a form's does (ADR 0017, decision 7).

## Consequences

- Admin catalog 3.43.0, additive: no component or property changes. A renderer older than
  3.43 sends the document's submit without the files, and the action runs with its
  default.
- The page's `/form` holds only the upload fields' descriptions; the page has no `:form`.
- One carried document per page takes files; the page's other surfaces take none (ADR
  0017, decision 9).
