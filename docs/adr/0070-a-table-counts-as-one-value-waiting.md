# 0070. An editable document may count a table as one value waiting

- Status: proposed
- Date: 2026-12-24
- Builds on: [0001](0001-custom-component-catalogs.md) section 8 (additive props); the editable document's
  pending status (3.22) and `confirm_pending` (3.30)

## Context

An editable document counts the values waiting for review in the browser, one per value filled or missing, and every
rows cell is a value. Its pending status ("3 to review") and its confirmation ("Submit with 3 values not reviewed?")
read that count.

A host can review a table as one value: every line of a price reviewed as "the total", say, with one ✓ on the record
page after the submit. The document then says "8 values not reviewed" for what the next page calls 2 fields, and the
person sees two numbers for one question. A host has no way to say so: the count is the element's, and patching it from
outside would put a second rule in the browser.

## Decision

1. **The surface says which tables count as one.** `pending_as_one` on `editable_document` names `rows` entities. Each
   counts as one value waiting while any of its cells waits, and as none when none does.
2. **Only the count changes.** The pending status and `confirm_pending`'s `%{count}` read it. Each cell still waits, is
   drawn and is confirmed on its own; `pending_argument` still names each cell, so the action's errors land on the cell;
   `submit_while_pending false` still waits for every cell; `first_pending_label` still goes to the first cell waiting.
3. **On the wire only when declared.** The element's optional `pendingAsOne` lists the rows fields by name (admin
   catalog 3.107). A document without the option sends nothing new, and a renderer that ignores the prop counts every
   cell, as before.
4. **Refused at compile time** when an entry names a field of the document (its value already counts once) or no rows
   entity at all.

## Consequences

- Other ways to count (leaving a field out of the count, weighting) are not declared here. A field the host does not
  want counted is one its source does not list in `filled`.
- A carried page (3.40) counts as its document declares, since it resolves to that document.
