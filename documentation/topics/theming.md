# Theming

AshA2ui emits A2UI **basic catalog** components; how they look is the
renderer's business. This guide covers making `@a2ui/lit`-rendered surfaces
match your app's design system — what the styling contract actually is,
what the extension ships to help, and where the protocol's limits are.

## The styling contract: CSS custom properties

`@a2ui/lit`'s basic catalog components render inside **shadow DOM**. Page
CSS — Tailwind utilities, element selectors, class selectors — cannot reach
their internals, and the components expose no `::part()`s. The one
supported seam (and the [official upstream theming
story](https://a2ui.org/guides/theming/)) is **CSS custom properties**:
every component reads `--a2ui-*` variables, which inherit through shadow
boundaries. The catalog injects its defaults at zero specificity
(`:where(:root)`), so any `:root { --a2ui-...: ...; }` in your stylesheet
wins.

Two tiers of variables:

- **Global tokens** — `--a2ui-color-background`, `--a2ui-color-surface`,
  `--a2ui-color-primary`, `--a2ui-color-secondary`, `--a2ui-color-input`,
  `--a2ui-color-border` (each with an `-on-` foreground pair), plus
  `--a2ui-border-radius`, the `--a2ui-spacing-*` scale (driven by
  `--a2ui-grid-base`) and the `--a2ui-font-size-*` scale.
- **Per-component overrides** — e.g. `--a2ui-card-background`,
  `--a2ui-card-box-shadow`, `--a2ui-button-padding`,
  `--a2ui-tabs-header-background-active`,
  `--a2ui-textfield-border-radius`. See the JSDoc on each component in
  the `@a2ui/lit` basic catalog components for the full list.

Colors in the default theme use `light-dark()` and follow the user's
`prefers-color-scheme`; add the `a2ui-dark` or `a2ui-light` class to your
root element to force a scheme.

The catalog's own `Button` reads two more:

- `--a2ui-button-font-family` (default `inherit`, so a button uses the page's font).
- `--a2ui-button-press-transform` (default `translate(4px, 4px)`), the move a button makes on hover as it
  covers its own shadow. A theme without that shadow sets it to `none`.

See [Buttons](#buttons) for the tokens that make every button look like one, in both catalogs.

## What the extension ships

### `priv/js/ash_a2ui_theme.css` — a neutral starter theme

A dependency-free stylesheet that sets the `--a2ui-*` variables to neutral,
admin-friendly values (cards with subtle borders and shadows, tighter
button/card margins so `Row`/`List`/`Column` gaps own the layout rhythm,
0.5rem radii, indigo primary). Import it into your bundled CSS, then map
your own tokens after it — later declarations at the same `:root`
specificity win:

```css
/* assets/css/app.css */
@import "../../deps/ash_a2ui/priv/js/ash_a2ui_theme.css";

:root {
  /* Map your design system's tokens onto the surface. */
  --a2ui-color-surface: hsl(var(--card));
  --a2ui-color-on-surface: hsl(var(--card-foreground));
  --a2ui-color-primary: hsl(var(--primary));
  --a2ui-border-radius: var(--radius);
}
```

### `priv/js/ash_a2ui_catalog.js` — a merged catalog with structural fixes

Two basic-catalog structures are wrong for admin surfaces, and both are
structural (no CSS variable can fix them):

1. **ChoicePicker** renders single-choice pickers as **radio lists** (its
   only display styles are `checkbox` and `chips` — the spec has no
   dropdown, through v1.0).
2. **Search pickers** (surface-context pickers and searchable relationship
   selects) are emitted as a label + selected text + search field + Search
   button + flat option `List` composite — the basic catalog has no
   combobox, so a stock renderer shows every option before the user
   searches, with no overlay and no keyboard navigation.

`createAshA2uiCatalog(deps)` builds a catalog registered under the **same
catalog id the encoder emits**, reusing every basic-catalog component and
function except:

- **ChoicePicker** → a native, token-themed `<select>` for
  `mutuallyExclusive` pickers (checkbox list for `multipleSelection`).
- **Column** (only when `ColumnApi` is passed) → identical to the basic
  Column, except when the component is one of AshA2ui's picker composites,
  recognized through the extension's frozen id contract
  (`context_<name>_body`, `form_select_<field>`) plus structural checks
  against the live component tree. Searchable composites render as a
  **typeahead combobox**: debounced search-as-you-type driving the same
  `context_search`/`option_search` wire actions, results in an anchored
  overlay with arrow-key/Enter/Escape navigation, a "Type to search…"
  hint instead of a pre-search option dump, and the selection collapsed to
  a chip with Clear. Non-searchable context pickers render their options
  as a horizontal **chip group** with the selection highlighted.
  Composites the detector cannot fully verify — and every other Column —
  render exactly like the basic catalog, so the wire format stays plain
  basic catalog (progressive enhancement; stock renderers show the flat
  composite). The same detection covers searchable relationship **prompt**
  fields (`row_action_<action>_prompt_select_<field>`).
  A **board** container (`board_<template>`) renders its lanes `Row` inside
  a horizontal scroll frame: the weighted lanes share the board's width
  down to `--a2ui-board-lane-min-width` (default 18rem), then scroll
  inside the board rather than widening the page
  (`--a2ui-board-lane-max-width` caps a lane; default none). An edge with
  more lanes past it is shaded (`--a2ui-board-scroll-shadow` is the
  shade's colour).
- **Button** (the reference-link tier) → a `<value id>_link` borderless
  Button wrapping its value Text (what `link_buttons: true` emits, see
  [Relationships](relationships.md)) renders as a link: the surrounding
  text's font instead of the browser's button font, no padding, border or
  shadow, the ink colour on the Text inside, a primary-coloured underline
  (thicker on hover) and a focus ring on keyboard focus. Every other Button keeps the
  button styles. The payload is unchanged; stock renderers show the
  upstream borderless Button.

Like the hook, the file has no bundled dependencies — the host bundle
passes the renderer classes in:

```javascript
import {html, css, nothing} from "lit";
import {A2uiLitElement, A2uiController} from "@a2ui/lit";
import {Catalog, MessageProcessor} from "@a2ui/web_core";
import {basicCatalog, ChoicePickerApi, ColumnApi} from "@a2ui/web_core/catalogs/basic/v1";
import {createAshA2uiCatalog} from "../../deps/ash_a2ui/priv/js/ash_a2ui_catalog.js";

const catalog = createAshA2uiCatalog({
  basicCatalog,
  ChoicePickerApi,
  ColumnApi, // optional: omit to keep the stock Column (no combobox)
  A2uiLitElement,
  A2uiController,
  lit: {html, css, nothing},
});

configureAshA2ui({MessageProcessor, Catalog, catalogs: [catalog]});
```

Pass **only** the merged catalog — it answers for the basic catalog id, so
also passing `basicCatalog` would shadow it (the processor takes the first
id match).

Combobox/chip styling rides the same token system, with a few extra knobs:
`--a2ui-combobox-max-height`, `--a2ui-combobox-z-index`,
`--a2ui-combobox-box-shadow`, `--a2ui-combobox-option-padding`,
`--a2ui-chip-background`/`--a2ui-chip-color`,
`--a2ui-chip-selected-background`/`--a2ui-chip-selected-color`, and
`--a2ui-chip-border-radius` (see the JSDoc in the file). Board lanes:
`--a2ui-board-lane-min-width` and `--a2ui-board-lane-max-width`.
Reference links: `--a2ui-link-color` (default `--a2ui-color-on-surface`),
`--a2ui-link-hover-color` (default the link colour),
`--a2ui-link-decoration` / `--a2ui-link-hover-decoration` (resting and
hover; both default `underline`), `--a2ui-link-decoration-color` (default
`--a2ui-color-primary`),
`--a2ui-link-decoration-thickness` / `--a2ui-link-hover-decoration-thickness`
(`1px` / `2px`), `--a2ui-link-underline-offset` (`2px`), and
`--a2ui-focus-ring-color` / `--a2ui-focus-ring-width` (default
`--a2ui-color-border`, `2px`).

The link text defaults to the ink colour rather than primary because many
themes use primary as a fill: as text it can measure under the WCAG AA
4.5:1 minimum on a light surface (a mid blue such as
`hsl(217 100% 66%)` is about 3:1 on white). If you set `--a2ui-link-color`,
check its contrast against the surfaces it sits on, in every theme.

### Markdown rendering (fixes literal `##` headings)

The 1.0 basic catalog has no heading variants (`Text.variant` is `caption`
or `body`), so AshA2ui writes headings as markdown strings (`## Title`) and
the Text component needs a markdown renderer injected via Lit context —
without one it prints the raw string. Install the official renderer and hand
it to the hook:

```bash
npm install @a2ui/markdown-it --prefix assets
```

```javascript
import {ContextProvider} from "@lit/context";
import {Context} from "@a2ui/web_core/catalogs/basic/v1";
import {renderMarkdown} from "@a2ui/markdown-it";

configureAshA2ui({
  MessageProcessor,
  Catalog,
  catalogs: [catalog],
  markdown: {ContextProvider, context: Context.markdown, render: renderMarkdown},
});
```

The hook attaches a `ContextProvider` to its container element, an ancestor
of every rendered component, so all Text components pick the renderer up.

### Admin catalog 1.1 tokens (grid, links, badges)

The admin catalog's DataGrid, Pagination and FieldDisplay read every line,
header and tone from tokens (each falls back to the existing
`--ash-admin-*`/`--a2ui-*` palette):

| Token | Default | Drives |
| --- | --- | --- |
| `--ash-admin-border-width` | `--a2ui-border-width`, else `1px` | grid frame/cell lines, badge and pager-chip borders |
| `--ash-admin-grid-max-height` | `none` | the grid's scroll frame (the header is sticky inside it) |
| `--ash-admin-grid-radius` / `-grid-shadow` | `radius-m` / `shadow-1` | the frame |
| `--ash-admin-grid-header-background` / `-text` | `surface-sunken` / `text` | header cells |
| `--ash-admin-grid-header-font-size` / `-font-weight` | `font-size-s` / bold | header type |
| `--ash-admin-grid-header-transform` / `-tracking` | `none` / `normal` | e.g. `uppercase` + `0.05em` |
| `--ash-admin-grid-row-active` | hover tint mixed with primary | row press feedback (clickable rows) |
| `--ash-admin-row-open-edge-width` (3.77) | `0px` | a line along the start of the open row (`display :rows`). It moves nothing |
| `--ash-admin-row-open-edge-ink` (3.77) | primary | its colour |
| `--ash-admin-font-mono` | system mono stack | identifier cells (`mono`) |
| `--ash-admin-font-label` | `inherit` | column headers, FieldDisplay labels and badges |
| `--ash-admin-link` / `-link-hover` | `primary` / `primary-hover` | reference links |
| `--ash-admin-badge-radius` / `-badge-border` | pill / `transparent` | badge pills |
| `--ash-admin-badge-<tone>-background` / `-text` | subtle/strong feedback pairs | tones `neutral info success warning danger accent pending gray` |
| `--ash-admin-pager-chip-background` / `-border` / `-radius` / `-shadow` | surface / border / radius-s / none | windowed page chips |
| `--ash-admin-field-label-transform` / `-tracking` / `-text` | `uppercase` / wide / muted | FieldDisplay labels |

A neobrutalist host, for instance, sets `--ash-admin-border-width: 2px`,
`--ash-admin-badge-border: var(--border)` and
`--ash-admin-grid-shadow: var(--shadow)`.

### Marks

The mark of a value (`AshA2ui.Mark`, 3.62) is told by its outline and its word. A theme sets its
colours, its words and its size. The outline is what the mark means, so it has no token.

| Token | Default | Drives |
| --- | --- | --- |
| `--ash-admin-mark-ink` | `text-muted` | the outline, the hatching, the sign and the word |
| `--ash-admin-mark-ground` | `surface` | the ground of the value, and of the words over the hatching |
| `--ash-admin-mark-width` | `1.5px` | how thick the outline is; a mark is told from the others from `1px` to `2px` |
| `--ash-admin-mark-span` (3.66) | `auto` | how wide a mark is: `auto`, as its value; `100%`, as its place, where the hatching of an unknown value has the room its words leave |
| `--ash-admin-mark-transform` (3.66) | `none` | `text-transform` of the word |
| `--ash-admin-mark-tracking` (3.66) | `normal` | `letter-spacing` of the word |
| `--ash-admin-mark-glyph-size` (3.66) | `0.875rem` | how big the sign is |
| `--ash-admin-mark-padding-block` (3.69) | `space-2xs` | the room over and under what is in a mark; a dense row has none |
| `--ash-admin-mark-padding-inline` (3.69) | `space-s` | the room before and after it; before the words of an unknown value is a strip of hatching of one width |
| `--ash-admin-mark-gap` (3.69) | `space-2xs` | from the sign to the word, or to the value in a dense row |
| `--ash-admin-mark-no-ink` (3.76) | the mark's ink | the mark of a value that is a no (`sign`, `cell_sign`), or the sign alone; its words are read, so keep 4.5:1 |
| `--ash-admin-mark-no-ground` (3.76) | the mark's ground | the ground of the same mark. Its outline goes on saying how the no is known |
| `--ash-admin-mark-<mark>-ink` (3.80) | `mark-ink` | one mark: `proposed`, `observed`, `admitted`, `authorized`, `unknown`, `conflicting` or `stale`. It is also that of the evidence which decides this mark and has no ink of its own; its words are read, so keep 4.5:1 |
| `--ash-admin-mark-<mark>-ground` (3.80) | `mark-ground` | its ground; `observed` has none |
| `--ash-admin-evidence-<state>-ink` (3.63) | the mark's ink | the same, where the value has evidence (`AshA2ui.Evidence`) |
| `--ash-admin-evidence-<state>-ground` (3.63) | the mark's ground | its ground; `observed` has none |
| `--ash-admin-assurance-ink` (3.64) | the mark's ink | the ticks of an `assurance`, and its words |
| `--ash-admin-disagreement-ink` (3.64) | the mark's ink | the bar of a `disagreement`, and its words |
| `--ash-admin-gauge-transform` (3.66) | the mark's | `text-transform` of the words of both |
| `--ash-admin-gauge-tracking` (3.66) | the mark's | `letter-spacing` of the words of both |
| `--ash-admin-gauge-weight` (3.69) | the weight around | `font-weight` of the words of both, and of a meter's |
| `--ash-admin-gauge-height` (3.69) | `0.625rem` | how high the drawings of both are |
| `--ash-admin-assurance-width` (3.69) | `3rem` | how wide the five ticks of an `assurance` are together |
| `--ash-admin-disagreement-width` (3.69) | `3rem` | how wide the bar of a `disagreement` is: `100%`, as its place, with its words under it |

In a dense row and in a matrix both are `3rem` wide.

The states are `observed`, `inferred`, `submitted`, `accepted`, `established`, `unverified`,
`conflicting` and `stale`. Two states of the same mark have the same outline, another sign and other
words, so a colour only repeats what they say.

A matrix with marks or receipts in its cells (`display :matrix`, 3.65) scrolls under its headers when
it is higher than `--ash-admin-matrix-height` (`40rem`). A theme sets its headings and its cells (3.69):

| Token (3.69) | Default | Drives |
| --- | --- | --- |
| `--ash-admin-matrix-header-font` | the font around | `font-family` |
| `--ash-admin-matrix-header-font-size` | the table's | `font-size` |
| `--ash-admin-matrix-header-font-weight` | `font-weight-medium` | `font-weight` |
| `--ash-admin-matrix-header-transform` | the one around | `text-transform` |
| `--ash-admin-matrix-header-tracking` | the one around | `letter-spacing` |
| `--ash-admin-matrix-header-align` (3.76) | `start` | where the headings of the columns are: `start`, `center` or `end` |
| `--ash-admin-matrix-cell-align` (3.76) | `start` | where what is in a cell is: the same |
| `--ash-admin-matrix-row-font-weight` (3.76) | `font-weight-medium` | `font-weight` of the headings of the rows |
| `--ash-admin-matrix-line-width` (3.80) | `border-width` | every line of the matrix, its edge included; `0px` draws none |
| `--ash-admin-matrix-line-color` (3.80) | `border` | the colour of those lines |
| `--ash-admin-matrix-cell-height` (3.80) | `0px` | the least height of what is in a cell, its mark included |
| `--ash-admin-matrix-row-width` (3.80) | `auto`, with lines of `12rem` | how wide the headings of the rows are; a narrow matrix keeps them narrow |
| `--ash-admin-matrix-column-width` (3.80) | `auto` | how wide every other column is, whatever the sign in it; the headings of the rows take the rest. `4rem` holds every mark with its sign at the default sizes. What does not fit makes its column wider |
| `--ash-admin-matrix-header-width` (3.86) | `12rem` | how wide a heading of a column gets before its words wrap; a narrower one lets a matrix with long headings fit its place |

Where a theme sets a no apart (`--ash-admin-mark-no-ink` or `-no-ground`), what is under the matrix has the mark of a
no as well as that of a yes (3.80).

They are not those of a grid (`--ash-admin-grid-header-*`), so a theme that sets one leaves the other as it is.

The word is small text in the ink on the ground, so keep 4.5:1 between them. In forced colours and on
paper the shapes are drawn as they are on a page.

### The shape of a page

| Token (3.72) | Default | Drives |
| --- | --- | --- |
| `--ash-admin-pane-<purpose>-ground` | `transparent` | the background of a `layout` column whose `purpose` is `act`, `evidence` or `watch` |
| `--ash-admin-pane-<purpose>-padding` | `0px` | the room inside it: one length |
| `--ash-admin-pane-<purpose>-edge` / `-edge-color` | `0px` / `border` | the line round it: its width and its colour |
| `--ash-admin-fit-min-width` / `-min-height` | `48rem` / `24rem` | the least window that a page with `page_flow :fit` fills: in a smaller one it scrolls. In `rem` or `px` |
| `--ash-admin-log-height` | `24rem` | how high a log gets before it scrolls |
| `--ash-admin-graph-height` | `30rem` | how high a graph's drawing is, and how high its two lists, the table and the outline, get before they scroll |
| `--ash-admin-graph-scroll-height` | `--ash-admin-graph-height` | that cap for the two lists alone, leaving the drawing's height. The box round the outline is `2rem` higher |
| `--ash-admin-pinned-ground` / `-ink` (3.73) | `surface` / `text` | the background and the words of the acts pinned to a page |
| `--ash-admin-pinned-edge` / `-edge-color` (3.73) | `border-width` / `border` | the line over them |
| `--ash-admin-refused-ink` / `-ground` / `-edge` (3.74) | `text-muted` / `transparent` / `border-strong` | the words, the background and the dashed line of a button whose act is refused now |
| `--ash-admin-refused-tip-ground` / `-tip-ink` / `-tip-edge` / `-tip-shadow` (3.102) | `surface` / `text` / `border` / `shadow-2` | the reasons such a button shows on hover and focus, so that they can look like the theme's tooltips. Keep the ink's contrast at 4.5:1 on the ground |
| `--ash-admin-refused-tip-label` (3.102) | `block` | `none` leaves out the "Not available now:" line over the reasons, for a theme whose tooltips say the reason alone |
| `--ash-admin-effects-edge` (3.75) | `border-strong` | the line beside what an act will do, in the dialog that asks first |
| `--ash-admin-effects-unknown-edge` (3.75) | `warning` | the same line where what it will do is not known |

A page with a `page_flow` sets `--ash-admin-grid-max-height`, `-matrix-height`, `-graph-scroll-height` and
`-log-height` to `none` in itself. A graph's drawing keeps `--ash-admin-graph-height`.

### Meters

| Token (3.67) | Default | Drives |
| --- | --- | --- |
| `--ash-admin-meter-ink` | `text-muted` | the bar of a `neutral` meter, the hatching of one that is not known, and the words |
| `--ash-admin-meter-width` | `6rem` | how long the bar is; a dense row has at most `3rem` |

A bar of another tone has the colour of a badge icon of that tone: `success`, `warning`, `error`,
`primary`, `pending` and `gray`. Its words are set as those of a mark's measures are
(`--ash-admin-gauge-transform`, `-tracking` and `-weight`). What it says is in its shape, which has no token.

### Fields

`--ash-admin-field-label-width` (3.66, `minmax(8rem, 33%)`) is the column of a field's label, as a
`grid-template-columns` size: `10rem` where the labels are short. Where a field has less than 30rem its
label is over its value.

`--ash-admin-field-label-align` (3.69) is where a label is beside a value that is higher than it, as an
`align-self`: `start` is its top. The default is the line of text that the two share.

### Buttons

The two catalogs draw their own buttons, so a theme sets two groups of tokens. No default changes what
was drawn before the token existed, but two: since 3.61 a button that is words alone is underlined, and
since 3.66 the chosen one of a set has a ground and a double edge.

| Admin catalog (3.59) | Default | Drives |
| --- | --- | --- |
| `--ash-admin-button-background` / `-hover-background` | `surface` / `hover-tint` | the face of an outlined button |
| `--ash-admin-button-border` / `-border-width` | `border-strong` / `1px` | its edge; the width is every button's |
| `--ash-admin-button-radius` / `-radius-sm` | `radius-m` / the first, else `radius-s` | the corner, and that of a small button |
| `--ash-admin-button-shadow` | `none` | the raise (a `box-shadow`) |
| `--ash-admin-button-press-shadow` / `-press-transform` | the raise / `none` | while it is pressed |
| `--ash-admin-button-disabled-shadow` | the raise | a disabled button; `none` lays it flat |
| `--ash-admin-button-primary-border` / `-destructive-border` | the face's colour | the edge of a filled button |
| `--ash-admin-button-danger-border` | `destructive-text` | the edge of an outlined red button |
| `--ash-admin-button-quiet-background` / `-quiet-border` | `transparent` | the quiet button, which is words alone |
| `--ash-admin-button-quiet-shadow` | `none` | its raise |
| `--ash-admin-button-quiet-press-shadow` / `-quiet-press-transform` | its raise / `none` | while it is pressed |
| `--ash-admin-button-quiet-decoration` (3.60) | `underline` since 3.61; `none` once the theme sets `-quiet-background` or `-quiet-border` | the line of its words (a `text-decoration-line`) |
| `--ash-admin-button-quiet-decoration-thickness` / `-quiet-underline-offset` (3.60) | `1px` / `0.2em` | how thick that line is, and how far below the words |
| `--ash-admin-button-quiet-hover-decoration-thickness` (3.60) | the thickness at rest when that is set, else `2px` | under the pointer |
| `--ash-admin-button-chosen-background` / `-chosen-border` (3.66) | `primary-subtle` / the colour of its words | the chosen one of a set (`aria-pressed`), unless it is filled |
| `--ash-admin-button-icon-background` / `-icon-border` / `-icon-shadow` / `-icon-press-transform` (3.80) | those of the other buttons | a button that is an icon alone (`icon_position :only`), unless it is filled: `transparent`, `transparent`, `none`, `none` lay it flat beside raised ones. It stays at least 28px high and wide and keeps its ring of focus |
| `--ash-admin-destructive` / `-on-destructive` / `-destructive-hover` | `error` / `#ffffff` / `error-strong` | a red face, the words on it, and the face under the pointer |
| `--ash-admin-destructive-text` | `destructive` | red words on the page |

| Merged catalog | Default | Drives |
| --- | --- | --- |
| `--a2ui-button-quiet-box-shadow` | `none` | the raise of a row action or a pager button |
| `--a2ui-button-quiet-press-box-shadow` / `-quiet-press-transform` | its raise / `none` | under the pointer and pressed |
| `--a2ui-button-disabled-box-shadow` | the raise | a disabled button; `none` lays it flat |
| `--a2ui-button-borderless-decoration` | `underline` since 3.61 | the line of a `borderless` button's words (a `text-decoration-line`); under the pointer they are always underlined |
| `--a2ui-button-borderless-decoration-thickness` / `-borderless-underline-offset` | `1px` / `2px` | how thick that line is, and how far below the words |
| `--a2ui-button-borderless-hover-decoration-thickness` | the thickness at rest when that is set, else `2px` | under the pointer |
| `--a2ui-button-danger-background` / `-danger-color` | `#b91c1c` / `#ffffff` | the face of a primary red button, and its words |
| `--a2ui-button-danger-text` | the red face | the words of any other red button |

A button is red when its action declares `tone :danger` (and, in the admin catalog, when it asks first).
Set the words and the face apart on a dark page: a red that is readable under white is too dark to read
on the page itself.

```css
:root {
  --ash-admin-destructive: #b91c1c;
  --ash-admin-destructive-hover: #991b1b;
  --ash-admin-destructive-text: light-dark(#b91c1c, #fca5a5);
  --a2ui-button-danger-text: light-dark(#b91c1c, #fca5a5);
}
```

A `borderless` Button, and the admin catalog's quiet one, are words alone. They are underlined, so that a
reader knows them from the text beside them before the pointer is on them. A button with an edge or a ground has
no line, and neither has a quiet button that the theme gave one, nor an item of an open menu. A theme that says
it another way turns the line off:

```css
:root {
  --a2ui-button-borderless-decoration: none;
  --ash-admin-button-quiet-decoration: none;
}
```

A reference link (`link_buttons: true`) has its own line and its own tokens
(`--a2ui-link-decoration`, `-decoration-thickness`, `-underline-offset` and their `-hover` forms).

A host that draws the admin catalog's buttons itself (`renderActionButton(opts)`, a dependency of
`createAshAdminCatalog`) gets `opts.destructive` for both. It goes with each `opts.tone`: draw a filled
red button for `"primary"`, an outlined one for `"default"` and red words for `"quiet"`. It only says
how to draw. `opts.onClick` opens the dialog of an action that asks, so do not ask again.

## What the encoder does for you

Each record in a table renders as a `Card`
(`record_row`) wrapping a `Row` of labeled cells — every cell is a caption
`Text` with the humanized field name next to the bound value `Text` — so
themed surfaces get card chrome and readable "Label: value" rows without
any DSL changes.

Section chrome is Card-wrapped the same way: context picker sections
(`context_<name>` > `context_<name>_body`), detail panels (`detail_<name>`
> `detail_<name>_body`), query controls (`query<sfx>_controls` >
`query<sfx>_controls_body`), and form groups (`form_group_<name>`) all
emit as a basic-catalog `Card` over a body container, themed via the
`--a2ui-card-*` variables on every renderer.

## Protocol limits (what theming cannot do)

- The `createSurface.theme` block standardizes only
  `primaryColor`/`iconUrl`/`agentDisplayName`, and the Lit renderer applies
  only `primaryColor`. Page CSS variables are strictly more powerful — the
  encoder does not emit a theme block.
- No `::part()`s and no light-DOM classes: if a component's variables can't
  express what you need, the answer is a catalog override (like the
  shipped ChoicePicker), not CSS.
- Field-level iconography and status badges are not in the basic catalog;
  richer per-field decoration needs custom catalog components plus encoder
  support (roadmap).
