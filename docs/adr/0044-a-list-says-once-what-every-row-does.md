# 0044. A list says once what every row does, and a row says that it has no mark

- Status: proposed
- Date: 2026-12-13
- Amends: [0031](0031-a-mark-fails-towards-unknown.md) (a mark fails towards unknown)

## Context

In a list whose rows open something, every row has the same button with the same word. A press anywhere on the row does
the same. The button is there for who cannot press a row: the keyboard, and assistive technology. Eight rows of "Open"
are what a reader sees first, and the words that differ come after.

The gauge of a title stands between the title and the rest of the text, and is as wide as a token says. A reader who
compares one row with the next compares bars of one length that begin in different places.

A list also marks exceptions: two rows of twenty are stale. A mark that is not there is unknown (ADR 0031), so the other
eighteen were hatched, or the list had no marks.

## Decision

1. **The button stays, and what is seen of it can be less.** `icon_position :only` draws its icon in place of its
   label. `shown :on_focus` keeps it out of sight until it has the focus. In both it is a button in the tab order with
   the host's label as its name. There is no option that takes it away: a row that can only be pressed cannot be opened
   with a keyboard.
2. **Nothing moves when it is shown.** It is drawn over the end of its row.
3. **A quiet list says which row is open.** The button of such a row is no row action, and the grid reads the open
   record from it. A theme may give that row an edge (`row-open-edge-width`), which is a border, since forced colours
   leave out a ground.
4. **`gauges :foot` puts the gauges of the title at the foot of the row, as wide as the row.** It is one option and not
   a place and a width: a bar that is under the text and not as wide as it compares with nothing. Its words stay.
   It is for `display :rows` and `:cards`. A row of a table has no foot, and the compiler says so.
5. **A record can say that its value has no mark: `:none`.** It is said by the calculation that gives the mark, for a
   title and for a field. `nil`, a word that is no mark, a value that the reader may not see and a `:none` that is
   computed from a field they may not see are all unknown, as they were. What is absent is not read as "none needed".
6. **`:none` is no mark.** It cannot be declared for every value, since a field without a mark declares none, and
   evidence has no such state: a value has evidence, or nothing establishes it.

## Consequences

- `AshA2ui.PrimaryAction` has `shown` (`:always`) and a third `icon_position`; `AshA2ui.RowLayout` has `gauges`
  (`:title`). A surface that declares none of them is sent and drawn as before.
- The words of the button were the host's already (`label` in `primary_action`), also where the row selects a context.
- A person who speaks to their computer reads no name to say where the button is an icon or is not seen. Its name is the
  label, so a host that hides it should use the word that the page uses.
- An earlier renderer draws the label beside the icon, the button at all times, the gauges under the title, and a value
  that has no mark as unknown. Each of those says more or is more careful, and none says less.
- A composed surface cannot declare them, and an import reports it.
