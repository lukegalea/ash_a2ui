# Layout

By default AshA2ui renders the simplest protocol-honest structure: each table
record is a `Card` over one flat `Row` of caption-labeled cells, and forms
are one vertical `Column` of labeled inputs. Two declarative layout entities
upgrade that structure without touching the wire contract: `group` (labeled
N-column form sections) and `row_layout` (card-style table rows with a
title/badge header and a metadata grid). Surfaces that declare neither emit
exactly the same payload as before — both features are purely additive.

The A2UI basic catalog has no grid component; grids are expressed the
way the spec suggests — `Row`s of equal-`weight` `Column`s (the catalog's
`weight` property is flex-grow-like and only valid on direct children of a
`Row`/`Column`). AshA2ui chunks fields into rows of N and pads the last row
with empty spacer `Column`s so cells stay aligned. Renderers own all actual
styling; the encoder only ships structure and variants.

## Form groups

A `group` declares a labeled section of form fields laid out in an N-column
grid:

```elixir
component :form do
  fields [:name, :slug, :trial_days, :expires_at, :is_active]
  create_action :create
  update_action :update

  group :details do
    label "Details"
    columns 2
    fields [:name, :slug]
  end

  group :scheduling do
    columns 2
    fields [:trial_days, :expires_at]
  end
end
```

- `fields` (required) — the form fields the group renders, in the group's
  declaration order. Every entry must be one of the form component's
  (declared or inferred) fields, and no field may belong to more than one
  group — both verified at compile time.
- `label` — the section heading; defaults to the humanized group name.
- `columns` (default `1`) — grid columns. Fields are chunked into rows of
  this many equal-weight columns.

### What the encoder emits

Each group renders as a `Card` (`form_group_<name>`) whose child `Column`
(`form_group_<name>_body`) holds a heading `Text` (variant `h3`) above the
grid: one `Row` per chunk (`form_group_<name>_row_<i>`), each cell a
`weight: 1` `Column` (`form_group_<name>_cell_<field>`) containing the
field's **unchanged** input and error components (`form_input_<field>` /
`form_select_<field>` + `form_error_<field>`). Uneven last rows are padded
with empty `form_group_<name>_spacer_<i>_<j>` columns. Single-column groups
skip the grid wrappers and hold the input/error pairs directly.

Groups only re-arrange containers — inputs, error bindings, `/form` paths,
validation, and the submit contract are all identical to ungrouped forms.

### Ordering contract

The form's children follow the form's effective field order (after `order` /
`hidden` normalization):

- an **ungrouped** field renders its input/error pair in place,
- a **group** renders — whole, in the group's own field order — at the
  position of its first member in the form's field order; its later members
  are skipped where they would otherwise appear.

Nested forms and the submit button follow all fields, as before. Hidden
fields drop out of groups exactly as they drop out of the form.

## Wizard steps

A form can also be split into pages with `step` entities (Back/Next over the
one form, with server-side validation per step and an optional review
step). Steps are not mixed with groups on one form. See
[Wizard Steps](wizard-steps.md).

## Card-style table rows (`row_layout`)

A `row_layout` upgrades a table's records from flat cell rows to cards with
a title/badge header and a labeled metadata grid — the shape of a typical
admin "record card":

```elixir
component :table do
  fields [:name, :slug, :referral_type, :trial_days, :is_active]
  read_action :read
  row_actions [:generate_webhook_secret]

  row_layout do
    title :name
    badge :is_active
    badge_text true: "Active", false: "Inactive"
    meta [:slug, :referral_type, :trial_days]
    columns 3
  end
end
```

- `title` (required) — the field rendered as the card heading. Honors the
  field's `format`.
- `badge` — a field rendered as a status badge in the header. See "Badge
  text" below.
- `badge_text` — display text per badge value (keyword list, so it matches
  atom and boolean values). Unmatched values fall back to the humanized
  value.
- `meta` — the fields in the labeled metadata grid, in order. Defaults to
  the table's fields minus `title` and `badge`.
- `columns` (default `2`) — metadata grid columns.

`title`, `badge`, and every `meta` entry must be among the table's fields,
and no field may be referenced twice — verified at compile time.

### What the encoder emits

The `List` template still points at `record_row<suffix>` (multi-table
surfaces infix the table name as everywhere else), but the row becomes:

- `record_row` — a `Card` over `record_row_body` (a `Column`),
- `record_row_header` — a `Row` (`justify: spaceBetween`, `align: center`)
  of the title `Text` (variant `h4`, `weight: 1`) and `record_row_header_right`
  — a `Row` of the badge `Text` (variant `caption`, when declared), the
  row-action anchors, the `select_context` button, and the `view_button` /
  `edit_button` task controls (surfaces with a `:form` component only, and
  never on a related table),
- `record_row_meta_row_<i>` — the metadata grid: each cell a `weight: 1`
  `Column` (`record_row_meta_cell_<field>`) of a caption `Text` with the
  field's label over a `Text` bound to the value (honoring `format`).

Row actions, prompts, `visible_when` slots, and the row controls work
unchanged — only their placement moves into the card header.

### Badge text

Raw field values often make poor badges (`true`, `pending_review`). The
badge `Text` therefore binds a **computed row key** — `_badge_<field>` —
served alongside the record fields (like the `_actions` / `_visible_<action>`
visibility keys): the `badge_text` entry matching the value when declared,
else the humanized value (`:pending_review` → `"Pending review"`,
`true` → `"True"`), and `""` for `nil`. The field's own row key is not
changed by the badge mapping. Refreshes written by the action handler
serialize every row key identically to the initial render (one shared
serializer).

## Protocol constraints worth knowing

- **No wrap, no real grid** — the basic catalog's `Row` cannot wrap, so
  "N columns" means server-side chunking. Pick `columns` for the narrowest
  client you target. The catalogs shipped here draw a `Row` that does not fit
  on its line in as many as it needs, also when the place gets narrower
  later; another renderer may not. Boards (`display :board`) therefore lay their lanes
  out in a horizontal `List`, not a `Row` (see
  [Multi-Section Surfaces](multi-section-surfaces.md)).
- **`weight` placement** — only legal on direct children of a `Row`/`Column`;
  the encoder confines it to grid cells and the header title.
- **Badges are `Text`** — the catalog has no chip/badge component; the
  `caption` variant plus the renderer's theme is the protocol-honest
  expression.
- **Icons are not emitted** — the catalog `Icon` supports only a fixed name
  enum (or raw SVG paths); mapping arbitrary domain fields to icons is a
  renderer/theming concern, not something the encoder can do generically.

## Work surfaces: `layout`

A `layout` places two or three columns of the surface's existing components
side by side — a review work surface (queue | record | evidence) is one
declaration. The columns hold components the surface already declares, by
name; the entity introduces no second rendering path.

```elixir
layout :review do
  column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
  column :record, weight: 2, expanded: true, components: [:pair]
  column :evidence, weight: 1, min: 280, collapse: true, components: [:evidence]
end
```

Rules (compile-verified):

- One or two rows of two or three columns (see below); exactly one
  `expanded: true`; the expanded column cannot `collapse`; column names
  unique lowercase identifiers.
- Every `components` entry names a `:table`, `:detail`, `:report`, `:chart`,
  `:tape`, `:receipt`, `:log_tail`, `:tree`, `:diff` or `:graph` component of the surface; no component sits in two columns. Every
  `contexts` entry names a declared context, in at most one column.
- A surface declares either a `layout` or a `document_pane`, never both.

The admin catalog draws one `splitView` (catalog 3.13). Its breakpoints are
by container width, not viewport: one column below 48rem
(`--ash-admin-split-medium`), two from 48rem to 64rem — the active one and
the expanded one — and all columns at and above 64rem
(`--ash-admin-split-wide`), each track `minmax(min, weight fr)`, so columns
are never equal. Below the wide breakpoint the element draws a tab strip
(one tab per column, roving focus); `data-active` names the shown column
and defaults to the expanded one. `activateOn` binds the first named
context's value: when it turns from empty to a value below the wide
breakpoint, the active column becomes the expanded one and focus moves
into that panel.

A column with `row: 2` sits in a second row, below the first (catalog 3.50):

```elixir
layout :review do
  column :queue, weight: 1, min: 280, components: [:table], contexts: [:candidate]
  column :record, weight: 2, expanded: true, components: [:pair]
  column :history, row: 2, components: [:events]
end
```

Each row is divided by its own columns, so a row of three can sit under a row
of two. A layout has at most two rows, and with two rows a row may be one
column over the full width. Still exactly one column is `expanded` in the
whole layout. Below the wide breakpoint nothing is per row: there is one tab
strip over every column, in the order they are declared, and at the middle
width the active column and the expanded one are drawn, one above the other
when they are in different rows. A renderer older than 3.50 draws every column
in one row.

Selection stays in the address (`?ctx[<context>]=<id>`); layout state is
never persisted — a reload keeps the selection and resets the active
column. A saved set saves the query and the selected context, never layout
state. The manifest marks each column as a tab anchor (`l.tab.<column>`),
so a journey step or a tour names a column as it names a table. The basic
catalog leaves the split view out. An `AshA2ui.Dynamic` spec takes a
`"layout"` with the same rules (see Agent-Composed Surfaces).

### The shape of a page: `page_flow` and `purpose`

```elixir
a2ui do
  page_flow :page

  layout :review do
    column :record, weight: 2, expanded: true, purpose: :evidence, components: [:pair]
    column :decision, weight: 1, purpose: :act, components: [:verdict]
  end
end
```

A page that is read and decided on scrolls (`page_flow :page`, catalog 3.72): nothing in it has a scrollbar of its
own from top to bottom, whatever height a theme gives a matrix, a log or a table. A page that is watched fills its
window (`page_flow :fit`), and each column scrolls by itself. In a window too small to be divided, which is also what
a browser's zoom makes of a larger one, it scrolls. Without `page_flow` the page scrolls, and each component keeps
its own height, as before.

A column's `purpose` is `:act`, `:evidence` or `:watch`, and is drawn only by a theme that sets its tokens (see
Theming). `AshA2ui.Layout` has the rules, and
[ADR 0039](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0039-a-page-scrolls-or-it-fits.md) the reasons.

### Acts that stay in view: `pinned_acts`

```elixir
pinned_acts do
  context :invoice
  label :number
  none "No invoice is chosen."

  act :approve do
    run :approve
    visible :awaiting_approval?
    variant :primary
  end
end
```

A bar at the bottom of the page (catalog 3.73) that names the record its buttons act on: "Acts on INV-2041". It says so
when nothing is chosen, and has no buttons then. An `act` is a `header_action` in another place, with the same options
and the same checks. The bar covers neither the last row nor the control that has the focus. `AshA2ui.PinnedActs` has the
rules, and
[ADR 0040](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0040-acts-that-stay-in-view-name-their-record.md)
the reasons.

An act whose action declares `prompt_fields` on its `action` entity asks for them first (catalog 3.91), in the dialog a
row action's prompt opens, filled from the chosen record: "Dismiss" asks for the reason, then dismisses that visit. See
"Acts that ask first" in the actions topic, and
[ADR 0062](https://github.com/lukegalea/ash_a2ui/blob/main/docs/adr/0062-an-act-asks-for-what-it-needs.md).

### Compact lists: `display :compact`

A column's list is narrow by construction — beside its record — and the
grid's card fallback is tuned for the whole window, not for a column.
`display :compact` is `:list` with that in mind:

- Judged against the *window*: the grid stays at every container width,
  and cards take over only when the window itself is narrower than 48rem
  (the usual table↔cards rule).
- Judged against its own container: below 48rem the grid draws compact —
  single-line rows (`white-space: nowrap`), the leading columns that fit
  (the trailing ones hide while the frame overflows; the first column
  truncates with an ellipsis), and the first row action alone beside More
  actions.
- The renderer carries `layout="compact"` on the dataGrid and
  `data-compact` while the band holds; a renderer that ignores it draws
  the grid, as with every layout.

A full-width list gains nothing from `:compact` — there it behaves exactly
like `:list`.

A `select_context` table marks the row whose record is open: the row
carries `aria-current="true"` and the row-active background while its
selection context holds it, in the grid and in the cards. Never mark a
row yourself; the renderer follows the selection.

## A column that keeps its pane (`preset`)

Catalog 3.86. A layout column may declare `preset :retained_inspector` — exactly one `context`, no
`collapse`, one per layout:

```elixir
layout :inspect do
  column :queue, weight: 1, expanded: true, components: [:table], contexts: [:ticket]
  column :inspector,
    weight: 2,
    preset: :retained_inspector,
    components: [:detail],
    contexts: [:ticket]
end
```

The wire carries `preset` and `context` on the column. The admin catalog draws the column as a
slot whose box is reserved and whose children stay mounted through three states — `empty`
(nothing selected), `loading` (a row opened its own record: the grid raises
`ash-a2ui:slot-open` with the row's title before the `context_select` dispatches, and the slot
heads the skeleton bars with it), and `ready` (the context value is in). Opening a record never
remounts the pane.

Verified at compile time: one context, no collapse, one retained inspector per layout.
