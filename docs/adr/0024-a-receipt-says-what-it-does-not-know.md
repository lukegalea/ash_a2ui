# 0024. A receipt is data the drawer draws, gaps included

- Status: proposed
- Date: 2026-12-12
- Builds on: [0001](0001-custom-component-catalogs.md) (the admin catalog, and the rules for adding
  to its wire), [0006](0006-the-js-elixir-boundary.md) (what the server sends and what the
  renderer decides), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md) (a message from the browser names things
  and proves nothing)

## Context

A reader of a value asks where it came from. The answer is a chain of steps, and it is rarely
whole: a step was never recorded, has been erased, cannot be read by this person, or lies past the
limit of the walk. An explanation that leaves those out looks finished. One that shows a blank
where a value is hidden says that the value is empty.

Hosts have explained values with a `:report` so far: rows of text, where each host decides alone
how to write a gap, and where an empty answer and a failed one look the same.

## Decision

1. **A receipt is a list of steps, as plain data** (`t:AshA2ui.Receipt.t/0`). An
   `AshA2ui.Receipt.Source` in the host answers an address with one. The package has no opinion on
   how the host records provenance and depends on nothing that does.
2. **The server decides what is known**, when it builds the state. No option turns these off:
   - A step with a `gap` has the mark `unknown` and says which gap. The mark the source gave it is
     not used, and a value given beside the gap is not drawn.
   - `:masked`, an empty value and no value are three states with three texts.
   - `cut?: true` draws a last row with the bounds. A `cut?` that is not a boolean is drawn as not
     known.
   - `{:error, receipt}`, an exception, another shape of answer and a malformed step give the status
     `failed`, in words. A step that is malformed stays in its place as a failed step.
   - A receipt for another address says so. A receipt with no steps is not complete.
3. **The element holds the same line.** It draws a step with a gap as unknown whatever its mark is,
   draws a mark it does not know as unknown, and draws a state it cannot read as a failure.
4. **A mark is a word, with an outline that repeats it**: solid for admitted, dashed for proposed,
   hatching for unknown. Hatching means unknown and nothing else. Text over it sits on a solid
   ground.
5. **The address is the selection of a context.** Opening a receipt is `context_select`, closing it
   `context_clear`, and the URL of an open one is the context's. No new action, no second
   navigation state. `AshA2ui.Receipt.Address` is a resource with no storage for hosts that have no
   record of their own to select. The address gives no right: the source reads as the actor.
6. **The button is declared on the value, not computed by the renderer.** `receipt` on a `field` or
   a `row_layout` names the field that holds the address. A record without an address has no button,
   so a button never opens nothing.
7. **Where it is drawn follows the layout.** In a `layout` column it is a pane. Otherwise it is a
   drawer. There is no option for it.

`AshA2ui.Field` and `AshA2ui.RowLayout` each have one more optional key. The keys on the wire are
optional too, so a surface without a receipt is the same bytes as before.

## Consequences

- A host turns its own provenance into steps in one module, and every surface shows it the same way.
- The address is in the URL and in the page. It must not be a secret, and it should hold an id, not
  the value.
- The chain is read again for each selection. A slow walk is a slow click; the source limits it and
  says so with `cut?`.
- A matrix cell has no room for a button, so `receipt` on a field of a `matrix` table does not
  compile.
- A `row_layout`'s receipt is the one of its title. Other values of the row use `field`.
- The package cannot check that a source is honest. A source that leaves a step out without a gap
  shows a shorter chain that looks whole.

## Reversal

The wire keys are optional. Removing the options from the DSL removes them from the wire.
