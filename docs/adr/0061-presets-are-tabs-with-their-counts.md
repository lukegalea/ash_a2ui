# 0061. A query's presets are tabs, each with its count

- Status: proposed
- Date: 2026-12-14

## Context

A list beside the record it shows (a split view) is read by its presets: open tickets, mine, closed. Readers expect them
as tabs over the list, with how many each holds, and the count to follow what they search for. A query's presets are a
"View" picker in the controls, which says neither. `preset_picker false` lets a host draw tabs of its own that link to
`?q[preset]=...`, but such a page cannot count them as the surface reads, under the reader's policies and with the search
and filters that are applied.

`facet_counts` counts a filter's options as the read does. A preset is not a filter: it may read through an action of
its own.

## Decision

1. **Counting is an option of the query**: `preset_counts true`, at `/query/presetCounts/<preset>`, beside the facets.
   A query that does not ask sends what it did.
2. **Each preset is counted under its own preset, not the chosen one**, with everything else the read applies: search,
   ranges, every filter, the context scope and a calendar's window. A filter's facets leave its own selection out for
   the same reason. It is one count for each preset, through the preset's read, as the reader: a read action preset is
   counted through its action, and nothing the reader may not read is counted. A preset that moves a calendar's window
   when it is chosen (`calendar_anchor`) is counted in the window it would show: a count says what choosing gives. The
   chosen preset's count is the read's own total, which is counted already.
3. **A count that cannot be had is left out**, as a failing facet is, and the read goes on. "All" (no `default_preset`)
   is not a preset and has no count.
4. **Tabs are a way to draw the picker**: `preset_display :tabs`. Their options are the picker's, and a chosen tab sends
   the query event that Apply sends, at page 1, with its preset. The server knows no tab: it validates the preset as it
   always does. `preset_display :tabs` with `preset_picker false` asks for the picker and for none, and does not compile.
   On a query that applies on change, whose hidden Apply button sends the query when the preset changes, the tabs only
   write the preset: one choice is one query.
5. **Tabs with manual activation.** The arrow keys, Home and End move the focus and Enter or Space chooses. Choosing reads
   the records again; moving the focus must not.

## Consequences

- The admin catalog has a component of its own, `presetTabs` (3.90), over the controls of a table it draws as a
  `dataGrid`. A renderer of an older catalog does not know it and draws nothing in its place, so a host serves the
  scripts of the version that it runs.
- The basic catalog has no tabs and no counts on a picker, and no function that leaves out a count that is missing. It
  keeps the picker, whose labels bind `presetLabels`, which the server writes beside the counts: the label with its
  count, or the plain label where there is none. Under the admin catalog a picker with counts is a `filterPicker`,
  which draws them.
- Every read pays one count for each preset. A host with many presets over a large table may leave counts out.
- A composed spec has no word for either option, and says so when a declared surface is taken over into one.
