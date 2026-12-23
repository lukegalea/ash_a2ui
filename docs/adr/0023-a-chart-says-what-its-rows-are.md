# 0023. A chart says what its rows are, and an empty calibration is not a good one

- Status: proposed
- Date: 2026-12-12
- Builds on: [0001](0001-custom-component-catalogs.md) (the admin catalog, and the rules for adding
  to its wire), [0006](0006-the-js-elixir-boundary.md) (what the server sends and what the
  renderer decides)

## Context

A chart is believed faster than a table. Two kinds of chart can be believed wrongly:

- **Rows that are not records.** A forecast's samples, a replay, a set made up for a
  demonstration. Until now a host wrote "(simulated)" into a label by hand, or forgot.
- **A calibration.** It compares predictions with what happened, over a diagonal that means "as
  right as it said". With no data, the diagonal alone looks like a perfect result. A bucket with
  nothing in it, drawn at 0 or on the diagonal, does too.

## Decision

1. **`simulated` and `synthetic` are declared on the component**, not read from a row. What the
   rows are is a fact about the action, known when the surface is written.
2. **Neither can be hidden once declared.** There is no option for it. The element draws both
   labels in every state: empty, loading, failed and drawn. An empty translation is read in
   English.
3. **The words are also in the data.** The encoder writes them into the series labels and the
   title. A legend, the data table and a renderer older than the keys then say it too.
4. **They are words.** Neither has a pattern, a dash or a colour of its own to learn.
5. **A calibration states whether its set is synthetic.** `synthetic true` or `synthetic false`;
   without one it does not compile. Leaving out the option drew no banner, so forgetting it was the
   same as claiming a real result. `false` draws nothing and is a claim a reviewer can read in the
   source. Other types may leave it out: they show rows and do not grade anything. (Added
   2026-12-12, before any host used the type, so nothing accepts the old form.)
6. **A calibration bucket is drawn only with a count above 0** and two values from 0 to 1. A count
   of 0 is written as "No data" at its place and named below the plot. Any other bucket that
   cannot be drawn is counted below it.
7. **Without one bucket to draw there is no plot**, so no diagonal.
8. **Thresholds carry their source and age.** A missing one is written as "not recorded", a
   forbidden one as "Hidden".
9. **Which rows are on the plot is decided in one module**, `priv/js/ash_a2ui_chart_data.js`. The
   element's words and the engine's marks both ask it.

## Consequences

- A chart of real rows and one of simulated rows are two components. One chart cannot switch
  between them, and cannot mark one series of several: every series of a `simulated` chart is.
- A host that replaces the `chart` element has to draw the labels itself. The words in the
  labels and the title still reach it.
- The package cannot check `synthetic false`. It is as true as the person who wrote it.
- `count`, `band_source` and `band_age` are fixed row keys. A host maps its own names in the
  action. An option for each can be added when a host needs it.

## Reversal

The wire keys are optional. Removing the options from the DSL removes them from the wire.
