# 0069. A field's button and a save bar's then choice run the action their record chooses

- Status: proposed
- Date: 2026-12-24
- Builds on: [0001](0001-custom-component-catalogs.md) section 8 (additive props); an editable card's `update_action_when` (#182)

## Context

A field's button (`field_action`, 3.2; in a table's rows, 3.9) runs one update action, and a save bar's confirm
(3.11) runs one `then_action`. An editable card already saves some records through another action
(`update_action_when`), because one card can show records that different writes own.

The same holds for reviewing: one page can show a value an AI read from an uploaded document, reviewed by recording a
verdict on what it read, and the same value filled by a template into a generated draft, reviewed by confirming the
draft's own record of what was left to check. The button and the "Save and mark reviewed" choice look the same on
both; the write is not. Without a choice per record a host either draws two fields for one value, or makes one action
dispatch to the other, which hides a second write behind the first's name, policies and validations.

## Decision

1. **The record chooses, as an editable card's record does.** `field_action_when` on `field` and `then_action_when`
   on a confirm are `field: action` pairs. On a record where a pair's field (a public boolean attribute, calculation or
   aggregate) is `true`, the first such pair's action runs, and the button or choice is offered whatever
   `field_action_visible` or `then_visible` says. Elsewhere the declared action runs, gated as before.
2. **The chosen action is the rule.** It runs as the actor, under its own validations and policies; the server re-reads
   the record and chooses again on every call, so a stale screen cannot run the other action.
3. **The button stays one button.** Its label and icon are `field_action`'s `action` entity's. The chosen action's
   own `action` entity, when declared, says what it refreshes and words its outcome.
4. **No new prop.** A card's or row's `_action_<field>` already carries whether the record offers the button. A confirm
   that chooses per record names the bar's record's computed `_then_offered` as its `thenVisible`, so a renderer reads
   it as it reads any declared `then_visible`.

## Consequences

- A `:switch` keeps one action: turning it is the action, and its disabled state asks `Ash.can?/3` for that action.
- Dynamic specs carry neither option, as they carry no `update_action_when`.
- A host still writes one action per write; the surface only says which record takes which.
