# 0014. An editable document's submit: a confirmation the action hears, host words for its states, its result to the host

- Status: proposed
- Date: 2026-12-11
- Builds on: [0012](0012-editable-documents.md) (editable documents),
  [0013](0013-values-pending-review-reach-the-action.md) (the values still waiting reach the
  action, and the action is the rule), [0006](0006-the-js-elixir-boundary.md) (the server
  decides meaning, the browser draws) and [0001](0001-custom-component-catalogs.md) section 8
  (an additive minor, admin catalog 3.30.0).

## Context

ADR 0013 gave a host two choices while values wait for review: the submit goes ahead (and the
action may refuse each waiting value), or the submit is disabled until none waits. Some flows
want a third: the person may go ahead with values unreviewed, but only after saying so, and
the action must know they said so. A host cannot put a step between the submit button and the
submit without replacing the component, since the component owns both.

The rest of the submit is the component's too: while it runs the person sees the button's
busy state, when it fails the library's feedback, and when it succeeds only the browser
learns what was made, so a host that opens the new record has to guess which one it is.

## Decision

1. **`confirm_pending` asks before a submit while any value waits.** Its words are the host's
   (`title`, `body`, with `%{count}`, the values waiting, and `_one` forms; `confirm_label`,
   `cancel_label`). Cancel returns to the document with nothing sent. Nothing waiting, the
   submit goes at once. The count is the element's, the one the pending tag shows.
2. **The confirmation reaches the action as an argument the host names.** The submit sent from
   the dialog carries `confirmed: true` in its context, and the server sets the declared
   boolean argument to `true` on that submit only. Every other submit leaves it unset, so an
   action that refuses waiting values unless the argument is true keeps refusing a plain
   submit. The argument is put last, after the parsed values and the source's `inputs`.
3. **It is the client's word, like the pending list.** A client can always send
   `confirmed: true`. The action decides what a confirmed submit may do; the package refuses
   nothing on its own.
4. **The submit stays pressable.** `confirm_pending` with `submit_while_pending false` does not
   compile: the dialog could never open. The argument must be a boolean argument of the action
   that is not a field, a rows entity or the `pending_argument`.
5. **The renderer draws it with the catalog's confirm dialog.** The element mounts the admin
   catalog's `confirmDialog` element (its focus trap, Escape and backdrop, focus restored on
   close), as the data grid does. A swap can draw its own from `dialogTexts()` and call
   `confirmSubmit()` or `closeDialog()`.

6. **The host words the submit's states; the element only follows the outcome.** While the
   submit runs, `submit_working` holds a blocking dialog with no close (its body may name the
   document: `%{title}`, the title block as it stands). When the outcome is an error that is
   not the values' (its code is not `VALIDATION_FAILED`), `submit_failed` opens a dialog with
   a retry (the same submit, confirmed as it was) and a way back; every value is kept. The
   server already codes each outcome, so no new state crosses the wire. (Catalog 3.99: when
   every field-less message of the failure was written for the person to read, the server
   adds them to the check, `failedMessage`, and the dialog shows them in place of its body,
   which stays the text for every other failure.)
7. **The generic feedback for the values' errors is the host's to word or leave out.**
   `validation_message` replaces "Validation failed. Please review the field errors." where
   the library would write it, which is only when every error lands on a value. `false`
   writes the idle feedback, still coded `VALIDATION_FAILED`, so the outcome settles the
   submit and the banner shows nothing; the messages at the values say it.
8. **The host LiveView receives the submit's result.** `AshA2ui.LiveRenderer` takes
   `:on_document_submit`, `(result, document_name, socket) -> socket`, called after a
   successful submit's outcome is pushed, with the result that outcome carries (`%{"id" =>
   id}` for a create, a generic action's map). It follows `:on_function_response`, the
   LiveRenderer's existing host callback, rather than a declared `then: {:navigate, fun}` on
   the DSL: where to go is the page's decision, and a non-LiveView transport already reads
   the same result from `/ui/feedback`. The action handler is unchanged and stays
   transport-agnostic.

## Consequences

- Admin catalog 3.30.0, additive: one optional object, `editableDocument.confirmPending`, sent
  only when declared, and one optional context key on the existing `document_submit`. No new
  action name. A renderer without it submits at once, unconfirmed, and the action refuses as
  in 3.25.
- `submitWorking` and `submitFailed` are optional objects sent only when declared; the
  confirm dialog element gains `blocking`. A renderer without them shows its busy button
  and the feedback, as before.
- A host stops guessing what a submit made (re-reading "the newest record since the
  submit"): the result is the action's own.
- A value an Ash input requires, left blank, is not counted: confirming could not make the
  action accept it, so asking would only lead to a refusal at the value.
