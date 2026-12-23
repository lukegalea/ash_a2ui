# 0040. Acts that stay in view name their record

- Status: proposed
- Date: 2026-12-13

## Context

On a page that scrolls, the buttons of its header are out of view when the reader has read enough to decide. A
bar at the bottom keeps them in view, and brings two mistakes with it. The record was chosen some time ago, in a
list that is out of view as well, so a reader can decide on another one than they think. And a bar that is over the
page covers what is under it: the last row, or the control that the keyboard just reached.

## Decision

1. **`pinned_acts` is a surface entity** with a `context`, the `label` that names its record, and `act`s.
2. **An act is a page header's button in another place.** It has the options of a `header_action`, is offered by the
   same rule, and is sent as the same call, which the server checks in the same way. There is no second kind of
   button to learn, and none whose checks can differ.
3. **The bar always says which record it is about.** It names it, or says that nothing is chosen, that the name is
   not known, that no act is offered, or that what is chosen could not be read. `label` is required for that.
4. **It has no buttons for a record that it does not have.** When the record on the page is not the one that is
   chosen, there is nothing to press, so that no act is run on something else.
5. **It stands after the last row**, and sticks to the bottom of the window from there. Nothing at the end of the page
   is under it, and no page needs room kept free.
6. **It gives way to the focus.** A control that gets the focus under the bar is brought out above it. A bar that
   would take more than a third of the window is not pinned: at a zoom of 200 % on a phone it would leave a few lines
   of the page.
7. **The other bars of a page stand on it.** Those are the `save_bar` and the `step_bar`.

## Consequences

- A surface can have the same act in its header and in the bar. They are two declarations, with their own names.
- The bar is in the admin catalog only. A host that draws with the basic one has the actions of its tables and its
  details.
- A host that has a bar of its own at the bottom of the window puts it outside what the page scrolls in.
