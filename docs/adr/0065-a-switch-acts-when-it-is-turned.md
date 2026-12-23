# 0065. A switch on a card acts when it is turned; a form's text input may say its limit

- Status: proposed
- Date: 2026-12-23
- Builds on: [0001](0001-custom-component-catalogs.md) section 8 (additive props), [0004](0004-catalog-version-copies-are-pinned-by-tests.md)

## Context

Hosts need three inputs the catalogs did not have: a multiline message with a character limit and a visible counter
("0 / 500"), a boolean drawn as a switch on a form, and a switch on a record's card that turns a setting of the whole
record on or off ("Remind every 3 days"). The basic `TextField` already has a `longText` variant, the basic `CheckBox`
is bound like any input, and a `:detail` card's field already runs an update action through `field_action` (3.2), but
only from a button that sends no value.

An editable card (3.11) keeps a change until a `save_bar` saves it. A setting that is a single switch has nothing to
gather and no bar to save it: people expect it to take effect when they turn it.

## Decision

1. **Widgets, not components.** `widget :text_area` and `widget :switch` are values of the existing `widget` option of
   `field` (and, new, of `argument`). They draw the basic `TextField` (`longText`) and `CheckBox`, so the basic catalog
   draws them as it can and the payload of every other field is unchanged.
2. **The limit is the action's.** `max_length` is the counter's limit and the browser's hard stop. A `:text_area`
   without one takes the `max_length` constraint of the attribute or argument; a declared one may not be above it. The
   action stays the rule and its errors land on the field. The browser counts UTF-16 code units where Ash counts
   graphemes, so the stop can only come early.
3. **Admin props on basic kinds.** The admin catalog's copies of `TextField` and `CheckBox` gain optional props
   (`maxLength`, `counterLabel`, `help`; `variant: "switch"`, `help`), sent only under the admin catalog. The copies
   otherwise stay the basic definitions.
4. **A card's switch is its field action.** A boolean `:switch` with a `field_action` on a `:detail` card is drawn as a
   switch in place of the button. Turning it sends `field_action` with `value`; the server finds the action in the
   field's declaration as before, runs it on the record read again with the value as the field's input, and sends the
   record again. There is no draft and no save bar.
5. **The record is the truth.** The switch never writes the data model. It shows the value it was turned to while the
   call is in flight, then the stored value: the new one after a success, the old one after a failure, whose reason is
   the surface's feedback.
6. **Policies decide whether it can be turned.** `_switch_<field>` is `field_action_visible`, the surface not being
   pinned to another moment, and `Ash.can?/3` for the action with the other value. A switch the actor may not turn is
   drawn disabled, with its value, rather than hidden: the value is still worth reading.

## Consequences

- A table does not draw a switch's action (a row's action stays a button); the verifier refuses it.
- An argument's `help`, which a form drew only for files, is now the tooltip of its form input.
- Every turn is a write. A host that wants several settings saved together uses an editable card and its save bar.
