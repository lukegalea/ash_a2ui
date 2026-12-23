# 0013. Values still waiting for review reach the action; the action is the rule

- Status: proposed
- Date: 2026-12-06
- Builds on: [0012](0012-editable-documents.md) (editable documents; its first "Not decided
  here"), [0006](0006-the-js-elixir-boundary.md) (the server decides meaning, the browser
  draws), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md) (the
  declaration is the allowlist) and [0001](0001-custom-component-catalogs.md) section 8 (an
  additive minor, admin catalog 3.25.0).

## Context

An editable document counts the values still waiting for a person (`filled`, `missing`) and
shows the count beside the submit. ADR 0012 left open whether a submit is refused while any
wait. A host now needs exactly that: the person may leave the page with values waiting, but
the record must not be created until none does, and the server must refuse, not only the
button.

The review states are in the drafts the submit already sends (`/ui/document/<name>`), but
`document_submit` passed the action parsed values only. The action could not see what
waited, so it could not refuse it.

## Decision

1. **`pending_argument :name` hands the action the values still waiting.** On every submit
   the server works the list out from the submitted drafts with
   `AshA2ui.EditableDocument.pending/3` and puts it under that argument (after the parsed
   values and the source's `inputs`, so neither sets it). A field is keyed by its name
   (`"starts_on"`); a rows cell as `"<rows>.<position>.<column>"`, the row by its position
   among the rows submitted, which is the path the action's own errors use
   (`field: :price, path: [:lines, 1]`), so a refusal lands on the value. Nothing waiting
   is `[]`.
2. **It is read like every other input.** Only the declared fields and columns are read. A
   value the draft leaves out, or gives no known state, waits when the source says it
   filled it: a malformed draft never clears a value the system filled. A row with every
   cell blank is dropped from the values, so its cells are not listed either.
3. **The action is the authority.** The package does not refuse a submit on its own: the
   list is the client's word on the person's progress, and what a waiting value means
   (refuse it, record it, ignore it) is the host's. A client can always claim it reviewed
   everything; a host that needs proof of review keeps it elsewhere.
4. **`submit_while_pending false` disables the submit while anything waits.** Per document,
   since another page's submit may well go ahead with values waiting. It requires
   `pending_argument` (a verifier error otherwise): a disabled button is not a rule.
   On the wire, the optional `submitWhilePending: false` (admin catalog 3.25.0), sent only
   when declared; absent means true, as in 3.22. The element uses the same count as the
   tag, so a swap reads `documentView(...).submitDisabled` or `submitBlocked(props, pending)`.

## Consequences

- Admin catalog 3.25.0, additive: one optional boolean on `editableDocument`. No new action
  name, no new context key; a 3.22 renderer ignores the prop and leaves the submit enabled,
  and the action still refuses.
- The client counts a waiting cell of a blank row (the tag stays up until it is confirmed or
  the row removed); the server does not list it, since it sends nothing. The client is the
  stricter of the two.
