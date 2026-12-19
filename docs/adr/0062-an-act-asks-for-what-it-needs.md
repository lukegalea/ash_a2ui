# 0062. An act asks for what it needs before it is run

- Status: proposed
- Date: 2026-12-14

## Context

A page that shows a list beside the chosen record puts the record's acts in its header or in a bar that stays in view
(ADR 0040). An act there ran its action with no input, so an action that needs a reason (dismissing a visit, sending
an invoice back) could only be a row action, whose prompt asks for it. The reader then had to find the row again in
the list to do what the page in front of them is about.

## Decision

1. **The fields are declared where a row action declares them**, as `prompt_fields` on the surface's `action` entity,
   which an act already reads for its label, its tone and its preview (ADR 0042). An act that runs the action asks for
   them. A second option on the act would let one action ask for two sets of fields on one surface, and would be a
   second place to look for what an action asks.
2. **It is the prompt of a row**, end to end: the same `prompt` call to fill it, the same inputs, options and
   pre-fill, the same filtering and casting of the values, and their errors under their fields. The call and the act's
   `page_action` name the button and its place, never the action, as an act does today.
3. **The act's own envelope is unchanged.** What Confirm sends is the prompt's `confirm`, the act's `page_action` with
   the values. A renderer that does not know the prompt sends the act as it did, without values, and the action runs
   with no input, as it did: it never writes blanks from a prompt it did not show.
4. **The record is any the reader can read through the act's context**, as for an act that asks for nothing: the
   server does not hold it to the context's current choice. The act must be offered on it (`visible` and
   `Ash.can?/3`) both when the prompt opens and when it is confirmed. What is confirmed is run on the record the prompt
   was filled from, as a preview's act is.
5. **The prompt is the act's confirmation.** An action that asks for fields has no `confirm` and no `effects`, as for a
   row action. The compiler says so.
6. **The prompt's inputs are those of the surface's resource.** Only an act on a context of that resource asks. One on
   a context of another resource runs with no input, as before, where a row or bulk action asks for the fields; where
   none does, the fields are asked for by no button and the surface does not compile, as it did not before.
7. **What the act sends of its record as it was shown (`inputs`) is read when its button is pressed**, as for an act
   that asks for nothing, and not when the prompt is confirmed. The prompt's call carries them, so the act is checked
   with them when the prompt opens, and the dialog keeps them for its Confirm. They are the act's own arguments: no
   value of the prompt replaces one, whether or not the client sent it.

## Consequences

- The grid's prompt dialog is a module of its own, which the grid, the page header and the bar of acts draw.
- A row action and an act that run one action share its prompt state at `/prompt/values/<action>`. Only one dialog is
  open at a time.
- An act that runs an action a row action already asked for now asks too, where it is on a context of the surface's
  resource.
- A button of a composed surface's page header (ADR 0054) asks for the host's `prompt_fields` by the same rule; one on
  a context of another resource than the spec's is refused, as `actions_from:` refuses what a place cannot carry.
- An act's open prompt is treated as a row's by a refresh (ADR 0053): left alone, emptied of a field that may no
  longer be read, and closed when its record is gone.
- The basic catalog draws neither the header nor the bar, so neither prompt. A renderer that does not know `prompt`
  runs the act without values, which the server refuses where a value is required.
