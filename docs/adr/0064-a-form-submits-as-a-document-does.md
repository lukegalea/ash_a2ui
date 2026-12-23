# 0064. A form submits as a document does: it may ask first, show it working, and offer a retry

- Status: proposed
- Date: 2026-12-23
- Builds on: [0014](0014-the-submit-lifecycle-of-an-editable-document.md) (the submit lifecycle of an editable
  document) and [0001](0001-custom-component-catalogs.md) section 8 (an additive minor, admin catalog 3.100.0)

## Context

A host's send screen is a form: two signers' names and emails, a message, and one action that sends the contract. Its
design asks before sending ("Tom Becker and Marcus Chen will each get an email"), holds a blocking dialog while it
sends, offers "Try again" when it fails, keeps Cancel and the submit in a bar pinned to the foot of the page, and keeps
the submit disabled until the signers are named. ADR 0014 gave an editable document most of this. A `:form` had none
of it: its submit went at once, its failure read only in the feedback, and its only way out closed the task panel. A
host could not put a step between the action bar's button and the submit without replacing the component.

## Decision

1. **A form declares the same states a document does**, each optional: `confirm_submit`, `submit_working`,
   `submit_failed`. The dialogs take the document's wire shapes (`submitWorking`, `submitFailed`) on the admin
   `actionBar`, and the renderers share their helpers. The question is new (`confirm`): unlike the document's
   `confirm_pending` it asks on every press, and nothing in the envelope says the person confirmed, because nothing
   waits for review. A host that wants the action to know declares an argument and a field for it.
2. **The words may name the form's values.** `%{field}` in a dialog's title or body is a field of the form, filled in
   by the renderer from `/form` as it stands: the form's values are the client's until the submit, so no round trip
   is needed. The verifier refuses a name that is not a field of the form.
3. **The failure's own words**, as 3.99 gives a document: when every field-less message of the failure was written for
   the person to read, the server writes them to `/ui/panel/failed_message` before the outcome, and the dialog shows
   them in place of its body. Otherwise it writes `""` and the dialog keeps the declared body. A field's error lands on
   the field and opens no dialog.
4. **The submit is held while a required field is empty**, on request (`submit_while_empty false`). Required is the
   action's word: an argument with `allow_nil? false`, or an attribute the action requires, one rule shared with the
   prompt manifest (`AshA2ui.RequiredInput`). The server writes the mode's `/form` paths to `/ui/panel/required`; the
   renderer disables the button while any holds no value. The action still decides, and a malformed value is refused
   at its field on submit.
5. **A way out and a pinned bar.** `cancel_link` is addressed as a document's `secondary_action` (`href`, a host page
   value, `live`) and replaces the stock Cancel button. `pin_action_bar` keeps the bar at the foot of the window, above
   any pinned acts.
6. **Admin only, and not on a form drawn with the basic composition.** The basic catalog's form submits at once, as
   before; a form with nested forms or steps is drawn with the basic composition even on an admin surface, so the
   verifier refuses these declarations there.

## Consequences

- Admin catalog 3.100.0, additive: six optional `actionBar` props, sent only when declared, and two `/ui/panel` keys
  written only for a form that declares what reads them. A renderer that ignores them submits at once with its busy
  button; a held submit becomes pressable, and the action refuses the empty field as before.
- The working dialog blocks the page, so the submit cannot be sent twice; a retry sends the envelope the button would,
  bound to the form's values as they stand, which the dialogs kept untouched.
- A host draws these with its own look by swapping the confirm dialog, or by reading `dialogTexts()` on the bar.
