# 0052. A chosen record is said by a name, never by its id

- Status: proposed
- Date: 2026-12-14
- Amends: 0051 (point 6, and that each card announces its record)

## Context

A card with `no_record_text` (ADR 0051) says which record was chosen: "Moving house is shown." It took the name from the
label of the context's selection. That label is for a list of options, and falls back to the option's value, since an
option has to show something. So for a resource without a name a screen reader read a UUID aloud, 36 characters of it.

What people call a record is often a calculation: a person and a day, a number with its supplier. `option_label` takes
stored attributes only. It sorts the options when no `option_sort` is given, and is read for up to `option_limit`
of them.

## Decision

1. **The context has an option of its own, `record_name`**: a public attribute, calculation or aggregate. It belongs to
   the context and not to the card, since two cards of one context show the same record.
2. **`option_label` stays what it was.** To let it be a calculation would make every list of options work it out for all
   of its rows, and would need rules for those that cannot be sorted by or searched.
3. **It is read with the record of the card**: in the same read, as the same viewer and in the same world, under the
   field policies. Nothing else reads it. It is refused where no card says it.
4. **The server decides whether there is a name.** An empty one, one that the viewer may not see, and one that is the
   record's id are not names, and the card says "What is chosen is shown.". The record carries the name at `_record_name`.
   This takes the place of point 6 of ADR 0051 for the name: the client cannot tell a label from the id that stands in
   for one. Which state the card is in is still the client's to see.
5. **Without `record_name` the name is the `option_label`**, where the context has one that is not its `option_value`.
6. **A choice is said once.** Where several cards of a page are of one record, only the line of the first that is in view
   is a live region. The others show their words while there is no record, and say nothing with one. The client decides
   this, since it knows which card is in a column that is not shown.

## Consequences

- A context whose `option_label` is its `option_value` on purpose, as a resource with a readable key, is not named until
  the host writes `record_name` for that key. A UUID is refused there.
- The name is as fresh as the card's fields. The label of the selection is the one of the moment of choosing.
- A calculation has a field policy of its own. One that puts a hidden field into words shows it, as on any card.
- Options, and links to a record without a label, still show an id. They are drawn for an eye that picks one of many,
  and leaving out the id would leave nothing to tell them apart.
