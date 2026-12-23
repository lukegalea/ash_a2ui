# 0020. A form's submit result reaches the host, and its success words can follow it

- Status: proposed
- Date: 2026-12-11
- Builds on: [0005](0005-the-surface-protocol-is-a2ui-1-0-only-with-one-call-and-one-outcome-path.md)
  (one call path, one outcome map), [0014](0014-the-submit-lifecycle-of-an-editable-document.md)
  (an editable document's result to the host) and [0001](0001-custom-component-catalogs.md)
  section 8 (an additive minor, admin catalog 3.48.0).

## Context

After a form's `submit_form` succeeds, the surface says "Created successfully." or "Updated
successfully." and nothing else learns what the action did. An action often decides more than
"done": a registration finds the person already registered, an attached copy is applied or only
kept for the record. The record the action returns can say so in its `__metadata__`, but that
record never leaves `AshA2ui.ActionHandler`: the outcome is JSON for the renderer, and a record
(structs, atoms, metadata the host may not want on the wire) does not belong in it. An editable
document already hands its result to the host (`on_document_submit`, ADR 0014), from the JSON
result its feedback carries (#235).

Two needs, two answers were weighed for each:

- **The host gets the record.** Put it in the outcome (the wire carries host data it was never
  meant to), or change `handle/3`'s return (every transport and every custom `:action_fn`
  breaks). Or have the handler call a function the transport passes, with the record, while the
  call runs.
- **The surface says how it went.** A host callback that writes its own feedback (the host
  rebuilds what the handler already writes), or declared words picked by a value of the result.

## Decision

1. **`AshA2ui.ActionHandler.handle/3` takes `:on_form_submit`**, a `(record, action) -> any`
   function called once a form's submit succeeded, before `handle/3` returns, with the record
   the action returned (`__metadata__` included) and the action's name. A refused or failed
   submit, or one whose refresh failed, never calls it. The handler stays transport-agnostic:
   it does not know what the function does.
2. **`AshA2ui.LiveRenderer` takes `:on_form_submit`**, a `(record, action, socket) -> socket`
   function. It passes the handler a function that sends the record to the LiveView's own
   process, and once the call returns and its outcome is pushed, reads that message back (with
   no wait: it is already in the mailbox) and calls the host's function with the socket. The
   forms of the `:surfaces` do the same. The record never crosses the wire.
3. **A form declares its success words from its result.** `success_from :key` names a key of
   the returned record's `__metadata__`; `success_messages value: "words"` gives the words for
   each value, matched by name, translated in the metadata domain. A value with no entry, or
   none, keeps the stock words. The verifier requires both together, on a `:form`.

## Consequences

- Admin catalog 3.48.0, additive and server-only: no component or property changes. A form's
  feedback message is still `/ui/feedback/message`.
- A host that needs only different words declares them; one that needs more (its own outcome
  drawn beside the surface, a navigation) gets the record. Both can be used together.
- A custom `:action_fn` that wraps `ActionHandler.handle/3` passes the option through; one that
  does not never calls the host's function.
- Errors are unchanged: a refused submit's words still come from the action's error
  (`AshA2ui.L10n`'s errors domain).
