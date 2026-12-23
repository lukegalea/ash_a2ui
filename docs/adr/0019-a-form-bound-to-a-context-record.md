# 0019. A form bound to a context's record: open on it, its submit re-reads it, the client names no record

- Status: proposed
- Date: 2026-12-11
- Builds on: [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md)
  (client input names things, the server resolves them), [0010](0010-editing-a-record-in-place.md)
  (drafts on the client until one write), [0017](0017-form-fields-that-take-files.md)
  (form fields that take files) and [0001](0001-custom-component-catalogs.md) section 8 (an
  additive minor, admin catalog 3.47.0).

## Context

A page about one record is a pickerless context with `:detail` cards and related tables
(`usage-rules/contexts.md`). Its writes are row actions and editable cards. A page whose job is
a form over that record (attach a file to it, set two of its values through an update action
that does more than save) has no way to say so: a `:form` with an `update_action` is filled
only by a table row's Edit (`start_edit` writes `/form` and `/form/id`), and its submit runs on
the `recordId` the client sends back. Without a table there is no Edit to press, and the page is
a hand-written LiveView (#234).

Two shapes were weighed:

- **Open the form with a synthetic `start_edit`** sent by the renderer on load. Nothing new on
  the server, but the record would still be named by the client, the form would flash closed
  before the call returns, and Cancel would close a form the page cannot open again.
- **Bind the form to the context.** The context already holds the page's record: selected from
  the address (`?ctx[<context>]=<id>`) or a `select_context`, re-read through an authorized
  read whenever it changes. The form follows it.

## Decision

1. **`component :form` takes `context`**, a declared context over the surface's resource. Such a
   form declares an `update_action`, no `create_action` (none is inferred) and no steps; the
   verifier refuses anything else. Its `label` is the form's heading. Any form may declare
   `submit_label`, the words of its submit.
2. **The form is open whenever its context has a record.** The build reads the record through
   `AshA2ui.ContextForm.fetch/3` (the context's read, as the actor, the dependency filter
   included, with the form's loads) and writes `/form` from it and `/ui/panel` in edit mode. A
   `context_select` or `context_clear` that changes the context writes both again: filled from
   the new record, or closed and empty. A record the actor cannot read leaves it closed.
3. **The client names no record.** `submit_form` on such a surface ignores `recordId` and
   updates the record the carried context selects, read again as the actor through the
   context's read. The values are cast as any form's are (the action's accepted inputs only,
   by known names); upload fields take their files as ADR 0017 says. A record the read does
   not find refuses the submit, and nothing is written.
4. **A success keeps the form open.** `/form` is filled again from the record as the action
   left it (closed if the actor can no longer read it) and the context's `:detail` components
   read the record again, so the page shows what the action did. Tables refresh as after any
   submit.
5. **No record task.** The form has no Cancel, and the surface's tables draw no View or Edit
   and no Create. `start_create`, `view_record`, `start_edit` and `cancel_record_task` are
   refused.
6. **Admin catalog: recordPanel `inline`.** The admin panel of such a form carries `inline:
   true`: it is part of the page, so the renderer does not move focus into it when it opens, or
   back when it closes. Its actionBar has no secondary children.

## Consequences

- Admin catalog 3.47.0, additive: one optional recordPanel property. A renderer that ignores it
  moves focus into the panel when the page opens.
- The record a context form writes is exactly the one the context's read returns for the actor;
  the carried context value is still scoping input, and the read, as for `:detail` cards,
  decides whether the actor sees it.
- One form per surface still: a page with a context form has no create or edit task on its own
  resource. A page that needs both is two surfaces.
- A form whose fields take files composes unchanged: the files go with the submit and reach the
  update action as `Plug.Upload`s.
