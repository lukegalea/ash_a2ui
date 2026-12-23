# 0045. A key presses the button of its act

- Status: proposed
- Date: 2026-12-13
- Amends: [0034](0034-a-cell-without-one-record-is-unknown.md) (a matrix is a grid also without receipts)

## Context

A person who decides on one record after another moves between the rows with the arrows and then has to go to a button
with Tab, or with the mouse. A host could listen for keys itself. It would then have to know which acts are offered on
which record, which of them are refused, which ask first, and what is open on the page, which is what the surface knows.

A single letter as a shortcut is also a hazard. A person who speaks to their computer says words, and each letter of them
is a key. WCAG 2.1.4 asks for a way to turn such keys off.

A matrix without receipts was one scrolling region. Its cells could be seen with the keyboard, and not be read one by one.

## Decision

1. **`key` is declared on the act**: on an `action` that a table offers on its rows, and on an `act` of `pinned_acts`. It
   is not declared on `header_action`, which nobody needs yet.
2. **A key presses the button.** It calls that button's click and nothing else, so that a confirmation, a preview, a
   refusal, a running act and the checks on the server are the same, and a button that is not there has no key. An act in
   the row's menu is pressed in that menu.
3. **A row's key needs the focus in that row.** It is never run on a row that was chosen some time ago. The key of a
   pinned act works on the whole page, since the bar names the record it acts on.
4. **No key while the person types, or while a dialog is open.** A field, a select, a menu and a tree take letters
   themselves. Any open dialog counts, also one that leaves the page reachable and one that is the host's.
5. **A key is one letter from a to z.** With a modifier it would be the browser's, the shell's (ctrl+k and ctrl+p) or a
   screen reader's. Digits and signs are in other places on other keyboards, and `/`, `'` and `?` are taken. `a` opens a
   row's menu already. Each of these does not compile, with the reason. On a keyboard of another script the letter is
   read by the place of its key.
6. **Two acts of a surface cannot have one key**, also where one is a row's and one is the page's. Two surfaces of one
   page cannot be seen by the compiler. There, a key that two acts claim runs neither.
7. **The list of keys is made from the buttons that are sent**, at the end of the encoding, and not from the
   declarations a second time. A surface that is read and not acted on lists only what it still has. The list opens with
   a button and with `?`.
8. **The switch is in the list, and the browser keeps it.** It turns off `?` with the letters, and the buttons stop
   saying their keys. The button that opens the list stays. It is a person's setting and not a surface's, so it holds
   for every surface of that origin.
9. **The bar draws its keys, the rows do not.** The same letter on every row would be what a reader sees first. A row's
   button has its key in `aria-keyshortcuts` and in the list.
10. **Every `matrixGrid` is a grid**: one tab stop, with the arrows, Home and End between the cells. A matrix that is
    drawn with basic components, which has text alone in its cells, is not.

## Consequences

- A screen reader in its reading mode takes letters for itself, and the page does not see them. Its user presses the
  buttons, or turns to the mode in which keys go to the page.
- Nothing is stored on the server, and a person's setting does not follow them to another browser.
- What scrolls in a matrix is no longer a tab stop itself. The arrows scroll it, by moving to a cell.
- A host that draws a button itself gets its key as `shortcut`, with `showShortcut` where it is to be seen.
