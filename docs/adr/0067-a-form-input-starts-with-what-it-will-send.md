# 0067. A form's input starts with what it will send, and a form may mark a field required

- Status: proposed
- Date: 2026-12-24
- Builds on: [0001](0001-custom-component-catalogs.md) section 8 (additive props), [0064](0064-a-form-submits-as-a-document-does.md), [0065](0065-a-switch-acts-when-it-is-turned.md)

## Context

A host form over an update action's plain arguments (who signs, a message, whether reminders go out) met three gaps:

1. The verifier refused a `:form` field that is an argument of its action unless it was a file, though the form drew it
   and the action took it.
2. Every input started empty. The form sends each of its fields, so a switch drawn off over
   `argument :reminders, :boolean, default: true` sent `false` once turned and nothing the person saw otherwise, and
   there was no way to suggest a value worked out from the record (the creator's email as their own signer's).
3. `submit_while_empty false` held the submit only for what the action refuses empty. An action may keep an argument
   optional for one path (asking again needs no signer) while the form must not be sent without it.

## Decision

1. **A form names any argument of its actions.** The verifier lets every argument of the form's create and update
   actions through, as `verify_form_fields_accepted` and the form already did.
2. **The input starts with a value, in `/form`.** `AshA2ui.StartValue` works it out: `default_from` (a public field of
   the record an edit form edits, loaded with it as the actor), then a declared `default`, then the action argument's
   (or, on a create form, the attribute's) default when it is a value. A function or MFA default is the action's to
   work out when it runs; the input starts empty. On an edit form a field whose attribute holds a value always keeps
   it: a start never replaces data, so an untouched save writes nothing new.
   The value goes out in the shape a record's value does, so the renderer shows exactly what an untouched submit
   sends. There is no new wire prop: `/form` already carried the start.
3. **Required is the form's hold, not a rule.** `required true` on a `field` or `argument` adds the field to the
   actionBar's `required` paths when `submit_while_empty false`, and sends `required: true` on the admin `TextField`
   (3.103; the only input that declares it), which marks the label (an asterisk hidden from a screen reader) and sets `aria-required`. The action
   stays the rule: the server takes or refuses an empty value as the action says.
4. **Catalog 3.103.0.** 3.102.0 is claimed by an unmerged change (#431); this one takes the next number so both can
   land in either order.

## Consequences

- A host never writes `/form` itself to prefill a field; it declares the start.
- `default_from` is checked at compile time against the resource's public fields; it is read only on an edit form.
- A create action now gets a default as an explicit value: a change that fills an attribute only while it is nil
  sees it set.
- Start values and `required` are a form's: prompts, reports and editable documents ignore them.
- The manifest's form field reports a marked field as `required`.
- A declared `default` string is sent as written, not translated; a start value that is copy belongs in a calculation
  read with `default_from`, which can translate.
