# 0041. The rule that refuses an act says why

- Status: proposed
- Date: 2026-12-13

## Context

An act that cannot be done yet was either hidden or refused after it was pressed. A reader who does not find a button
does not learn that it exists, nor what is missing; one who presses it learns that after the fact. Telling them
beforehand needs the reasons on the page, and the obvious way, a second condition that only the page reads, drifts
from the one that the server has. Then a page offers what is refused, or refuses what is allowed, in words that are not
true.

## Decision

1. **There is one rule, and it is the action's own.** `AshA2ui.Refusal` is an Ash validation of the action. It refuses
   while the calculation that it names returns a reason, whoever runs the action. A surface that offers the action
   reads the same calculation. The surface declares nothing, so it cannot say something else.
2. **`visible_when` and `visible` keep their meaning.** They leave out an act that is none of the reader's business, and
   so does a policy that forbids it. A refusal is for an act that is theirs, and not yet possible.
3. **Only an empty list is a yes.** A calculation that returns nothing, something else or an entry that is no text, and
   one that fails, refuses the act on the server. The page does the same with a key that is not there.
4. **What is hidden from the reader is not told by a reason.** A calculation gets fields that a field policy hides from
   the reader. Where one of them is in its `load`, the page says only that the act depends on something the reader may not
   see, and the action refuses them too. Were the act offered, that alone would tell what the field holds. Reasons from a
   field of another record that a policy can hide do not compile without a field policy on the calculation.
5. **The button stays a button.** It is `aria-disabled`, not `disabled`, so that the keyboard reaches it and a screen
   reader reads its reasons. Pressing it shows and says them, and sends nothing.
6. **A button whose action is a host's function has no reasons.** With `via` the library does not know that the rule
   is the one that decides.

## Consequences

- Every read of a table or a record that has such a button reads the calculation as well.
- The action reads it again when it runs. It does not lock the record, so a rule that must hold under concurrent writes
  still needs a constraint in the data layer.
- What speaks against an act can become true while the page is read. The press is then refused, and the answer has the
  rows and the chosen record as they are now beside its words, so that the button says the same. Without it the button
  would go on to look available. An action without a rule is answered as before.
- The rule reads a record. A bulk update of a query, where there is none yet, needs the strategy `:stream`.
- The basic catalog draws the button as before. The server refuses the act there with the same words.
- A host that draws its own buttons with `renderActionButton` gets `unavailable` and `describedBy`. One that ignores
  them draws a button that looks available, and still shows the reasons when it is pressed.
