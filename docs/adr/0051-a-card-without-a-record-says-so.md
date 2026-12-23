# 0051. A card without a record says so, and one that opens says what it shows

- Status: proposed
- Date: 2026-12-14

## Context

A `:detail` component draws the record of its context. Until one is chosen, `/detail/<context>` is `{}`, and the card
draws all of its labels with a dash. Beside a list, a card of 18 fields is 18 dashes that nobody asked for, between the
list and whatever comes next on a phone. It also looks the same as a record whose fields are all empty.

`hide_empty` leaves out single fields of a record that has no value for them. `visible` takes a whole `lead` card away,
by a field of a record that was read. `hide_when_empty` is for tables.

## Decision

1. **It is an option of the card**: `no_record_text`, with the host's words or `:default`. Pages that are drawn today
   keep their cards, since readers may know a page by them.
2. **The heading stays, and one line stands in place of the fields.** A card that goes away says nothing about what a
   choice would bring, and moves the page when it comes back.
3. **What was chosen and could not be read is another state**, with the library's words. The host's words ask the reader
   to choose, which they have done. The acts that stay in view (ADR 0040) make the same difference.
4. **The line is a live region that stays in the page.** With a record it says "Moving house is shown." to a screen
   reader only. A region that came with the fields would not be announced by every screen reader, and the fields
   themselves in one would be read out as a whole.
5. **The focus stays on the button that chose.** The reader may go on to the next row of the list. The grid gives it back
   to the button, which a browser takes it from while the button is disabled.
6. **The client decides.** It holds the record and the id already, so nothing is added to what the server sends when a
   record is chosen.

## Consequences

- It is a component of its own, `chosenRecord`, around the fields of the card. A renderer of an older catalog does not
  know it and draws no fields, so a host serves the scripts of the version that it runs.
- The basic catalog draws the fields as before.
- Two cards of one context that both have the option both announce the record. A host gives it to the one that matters,
  or to both where they are far apart.
- A composed spec has no word for it, and says so when a declared surface is taken over into one.
