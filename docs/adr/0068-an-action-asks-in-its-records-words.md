# 0068. A row's action asks first in its record's words; a card, a section and its nav entry follow their record

- Status: proposed
- Date: 2026-12-24
- Builds on: [0001](0001-custom-component-catalogs.md) section 8 (additive props),
  [0004](0004-catalog-version-copies-are-pinned-by-tests.md), [0064](0064-a-form-submits-as-a-document-does.md)

## Context

A host's related table lists the people a record waits on, each with a "Send reminder now" link. Pressing it asks
"Send a reminder to Tom Becker now?" with a line about what happens, and on success the surface says "Reminder
successfully sent to Tom Becker". The row's status badge has a tooltip saying who signed and when. A card for a request
that may not exist yet should not be drawn at all while it does not, and nor should its section or its entry in the
section nav.

The library had a part of each: `confirm :destructive` asks first, in red, with the library's words; a form's
`confirm_submit` (3.100) asks in the host's words, with `%{field}` from the form's values; `badge_help` is a static
text per value; `hide_when_empty` leaves out a table with no rows. A row's or a card's action could not name its
record, could not be drawn as a link, and a card could not be left out.

## Decision

1. **The words are the action's, filled per record by the server.** `action` gains a `confirmation` entity (title,
   body, confirm_label, cancel_label: the shape of `confirm_submit`) and `success_message`. Their `%{field}`s are the
   record's public attributes, calculations and aggregates, loaded with the rows. Each row carries its question at
   `_ask_<action>` (a card's at `/detail/<context>/_ask_<action>`), so the dialog can name a field the table does not
   draw, and the renderer fills nothing. The success message is filled from the record as it was read before the action
   ran.
2. **Where an action is a button for one record.** The options apply to a `row_actions` entry and to a column's or a
   card's `field_action` (a related table has no row actions; its column's field action is its row's action). The
   verifier refuses them on an action no such button runs, and a confirmation together with `prompt_fields`, `effects`
   or `optimistic`, which already have their own step.
3. **The dialog is the one the grid already has.** The admin `ConfirmDialog`, not destructive, with the host's choices.
   Confirm sends the envelope for the record it asked about; cancel, Escape and the backdrop send nothing. A renderer
   that ignores `ask` runs at once, as the basic catalog does.
4. **A link is a style of the button.** `style :link` draws it as a text link, a field action's on its own line under
   the value. A host's `renderActionButton` gets `tone: "link"` and maps it to its own link variant.
5. **A badge's help takes the row's values the way a detail value does.** `badge_help_values who: :signed_by` fills
   `{who}` in the help server-side. A help with a value missing is left out rather than shown with a hole.
6. **A card follows its record with a zero-or-one gate.** `hide_when_empty` on a `:detail` card puts it in a basic
   `List` over `/detail/<context>/_record_shown`, written only while the context has a record, as a table's
   `_rows_visible` gate does. It is refused with `lead` (the page's lead has its own `leadVisible`), `no_record_text`
   (which says the opposite) and `world :live`.
7. **A section follows its components, and its nav entry follows its section.** When every component of a section is
   gated and one of them is a card (so a section of tables alone keeps its heading, as before), the admin `entityPage` gets `sectionGates` (per section wrapper, its gates) and the section's nav item gets
   `gates`. The page leaves out the section, heading included, and the entry, while no gate is open. The basic catalog
   keeps the heading over nothing.

## Consequences

- The question costs a map per row for each action that asks, and the loads its words need.
- Only the admin data grid asks; a table drawn as a board, calendar, timeline, matrix, with sections or editable
  draws plain buttons, so the verifier refuses an action that asks or is a link there.
- `sectionGates` filters the page's own body children. A gated section that a `layout` places in a `splitView`
  keeps its heading.
- Hosts with their own nav override read `gates` (or call `navItemShown`) to follow the section.
- A row action's words cannot say what the person typed; one that asks for input keeps `prompt_fields`.
