# 0030. A button that is words alone is underlined

- Status: proposed
- Date: 2026-12-13
- Builds on: [0029](0029-a-tone-is-drawn-and-asks-nothing.md) (what a button looks like says what it
  is, and colour alone does not)

## Context

A `borderless` Button of the basic catalog, and a quiet button of the admin catalog, have no edge and
no ground. The first also has the colour of the text beside it. Catalog 3.60 gave a theme the tokens
to underline them, and left the default as it was: a reader could not see which words to press until
the pointer was on them, and on a touch screen there is no pointer.

## Decision

1. **The line is there by default.** A theme that does not want it sets
   `--a2ui-button-borderless-decoration: none` and `--ash-admin-button-quiet-decoration: none`.
   The default is in the components, so a host that does not import `ash_a2ui_theme.css` has it too.
2. **Only words alone get it.** A button with an edge or a ground has said what it is. A theme that
   sets `--ash-admin-button-quiet-border` or `--ash-admin-button-quiet-background` to anything but
   `transparent` gives the quiet button one, and the line goes. The items of an open menu have the
   menu around them, and have no line. A sign in a button (a chevron, the × of a row, the picture of
   a receipt) is no word, and the line does not run under it.
3. **The pointer still shows**: the line is `1px` at rest and `2px` under it. A theme that sets one
   thickness gets it for both, as before.
4. **A line no longer means "this one is on".** The calendar underlined the size it shows, among
   others that had no line. That one now has an edge and no line.

## Consequences

- Every page with such a button looks different after the upgrade.
- Whether a theme gave the button an edge is read with a style query (`@container style()`). A browser
  without style queries draws the line beside the edge, which is one sign too many and not a wrong one.
- A host that draws the buttons itself (`renderActionButton`) decides for itself.
