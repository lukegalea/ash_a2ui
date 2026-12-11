# 0012. Editable documents: a template's values edited in place, parsed and submitted on the server

- Status: proposed
- Date: 2026-12-03
- Builds on: [0001](0001-custom-component-catalogs.md) sections 8 and 9 (an additive minor
  version, 3.22.0, of the admin catalog), [0006](0006-the-js-elixir-boundary.md) (the server
  decides meaning, the browser draws), [0007](0007-authorization-has-no-side-channel.md) (the
  submit runs the declared action as the actor), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md)
  (the client names a document and sends texts; the declaration is the allowlist) and
  [0010](0010-editing-a-record-in-place.md) (drafts in the data model, kept across a refresh).

## Context

A host generates a record from a template: a contract, an agreement, a letter. Before it
generates, a person checks the values the template needs where they sit in the template's
text, not in a form beside it. Some values were filled in by the system and wait for a
review; some the person types; some are empty. A table of rows (a pricing schedule) sits in
the same document: rows the person can remove, and sometimes add, with a total worked out
before anything is saved. Nothing exists yet: the values become a record only when the person
submits.

Nothing in ash_a2ui expressed it. `document_pane` draws a context's record's PDF, read-only,
beside the sections, and its rules forbid editing in the browser. `editable` covers a
`:detail` card's fields and a table's cells, values of records that already exist, saved
through an update action. A `:form` is a create form, but its fields are inputs in a grid,
its rows (`nested_form`) need a `manage_relationship`, it is bound to the record task panel,
and it starts empty.

## Decision

### 1. A section entity of its own, beside `document_pane`

`editable_document` is a section-level entity, as `document_pane` and `diagram` are, not an
option of `document_pane` or a layout of `:form`:

- `document_pane` is a viewer of a stored file whose boxes come from review citations; an
  editable template is neither stored nor a file. Adding editing to it would change what the
  pane promises every host that uses it.
- A `:form` is the record task's buffer (`/form`, `submit_form`, the panel's modes). The
  document's values are typed as text and parsed, have a review state each, and start from
  values the host fills in, none of which a form has. Drawing a form's fields inside a text
  would leave both half-used.

The admin catalog gains one component, `editableDocument`. The basic catalog leaves it out,
as it leaves out the document pane.

### 2. The template is the host's, called like a diagram's source

A template belongs to the host's data (an organisation's library, a template a person chose a step
earlier). The DSL names the action and its inputs; a `source` (a module or an MFA, called as
the actor with the surface's selections, as a diagram's is) returns the blocks (title,
heading, paragraph runs of text and `{field}` placeholders, a rows table, a page break), the
values to start from, which of them the system filled (and from where), and the action's
other inputs. The source is called again on submit for those inputs, so a value the client
never saw is never taken from the client.

### 3. Drafts on the client, meaning on the server

Each value is drafted as text with a state (`filled`, `missing`, `reviewed`, `typed`,
`empty`) at
`/ui/document/<name>`, written whole by the element and kept across a whole-model refresh (as
`/ui/edits`); a surface created again starts over, since its template may be another.
A `missing` value is one the source was to fill and could not find: it waits like a filled
one, drawn as its label. Confirming a waiting value reviews it (a missing one stays blank)
and moves focus to the next one; typing a value makes it
`typed`. The review states never reach the server: they are the person's progress, not data.

The browser never parses. When a value is kept, the element sends `document_check` (quiet),
and the server parses every text by its kind, taken from the action input's Ash type (date,
number, money, choice, list, text, or a declared `kinds` entry), casts it with that type, and
writes each value's message and each rows table's total to `/ui/document_check/<name>`.
`document_submit` parses every text again, adds the source's inputs, and runs the action; its
errors land on their values (a rows field's at its row). A rows total is the server's sum of
the parsed column, so a total never disagrees with the values the action will receive.

### 4. Rows are part of the document

The rows table is a `rows` entity inside the `editable_document`, filling an `{:array, _}`
input of the same action; each cell is a value like any other, with the same states. Its
column kinds come from the item type (a map's `fields` constraint, or an embedded resource).
A row whose every cell is empty is dropped on submit. A standalone table of unsaved rows on a
`:form` is not part of this decision.

### 5. A value can be a choice of records (3.24)

Added 2026-12-06. A document started without the record it is usually filled from has
values that are records: a site, a service on each row. A `record_choice` entity (on a field,
or on a rows column) makes such a value one record the person picks.

- The options are a read of a named resource through a named read action (the primary read
  by default), run as the actor with the surface's tenant, through the same reads a
  searchable select and a scoped prompt field use (`AshA2ui.OptionReads`), not a second
  copy of them. A record the actor cannot read is never offered.
- The draft keeps the picked option's value beside its label (`{text, state, value}`); the
  browser still works nothing out. `document_check` and `document_submit` read every
  chosen value again as the actor, one read per choice: a value the actor cannot read, or a
  text with no value, is refused at the value. So a check now reads, for record choices only.
- Searching is the existing `option_search` action with `"document"` in its context; the
  options land at `/document/<name>/choices/<key>`, server state like the rest of
  `/document/<name>`.
- One record per value. Several records, or creating one from the picker, is not part of
  this decision: no host asked for either.

## Consequences

- Admin catalog 3.22.0, additive: `editableDocument`. A renderer without it draws nothing
  for the document; the wire of every other component is unchanged.
- Admin catalog 3.24.0, additive: record choices (`kind: "record"`, `choice`,
  `searchable`, `/document/<name>/choices`, a draft's `value`, `searchAction`,
  `noOptionsLabel`). A renderer that ignores them draws the value's label as text and its
  edits are refused by the check; a document without record choices carries none of them.
- Two action names, `document_check` (quiet) and `document_submit` (a write: refused on a
  surface pinned to an instant).
- A check is one round trip per kept value; nothing is checked per keystroke.
- Human parsing is narrow on purpose: an ambiguous numeric date (`04/05/2027`) is refused,
  and a comma is a decimal mark only in French. A host whose values read otherwise declares
  a custom Ash type, which the cast uses.

## Not decided here

- Submitting while values still wait for review: the element counts them and the host words
  the count; whether a submit is refused while any wait is not the package's to say yet.
  Since decided in [0013](0013-values-pending-review-reach-the-action.md): the action
  receives them and decides.
- Navigating after a successful submit: the created record's id is the outcome's `result`.
  Since decided in [0014](0014-the-submit-lifecycle-of-an-editable-document.md): the
  LiveRenderer hands it to the host's `:on_document_submit`.
- A form-row table on a `:form`, outside a document.
