# 0039. A page scrolls, or it fits its window

- Status: proposed
- Date: 2026-12-13

## Context

A page with several panels can put a scrollbar in each of them. A reader who has to decide something then
reads through three small windows, and what they need to compare is never in view together. A page that is
left open on a wall wants the opposite: everything in view, and each list scrolling by itself.

Until now each component decided for itself. A matrix stops growing at 40rem, a log at 24rem, a table where a
theme says so, and a `layout` never. No page could say which of the two it is.

## Decision

1. **`page_flow` on the surface says how the page uses its window.** `:page` scrolls, and nothing in it has a
   scrollbar of its own from top to bottom. `:fit` fills the window, and the columns of its `layout` scroll.
2. **Saying nothing changes nothing.** There is no default value: a surface without `page_flow` sends and draws
   what it did.
3. **`:fit` gives way.** In a window that is too narrow or too low to be divided, the page scrolls. A browser's
   zoom makes a window small in the same way, so a reader who enlarges a page is not left with three lines of
   it. The two limits are theme tokens.
4. **The window is the box that the page scrolls in.** A host that has the page in a frame of its own needs to
   declare nothing.
5. **It extends `layout`.** There are no new containers. What scrolls in a page that fits is the column, or the
   body of a page without columns, and either can be reached with the keyboard.
6. **A column may say its `purpose`**: `:act`, `:evidence` or `:watch`. It sets tokens and nothing else, and
   their defaults draw a column that does not say. A theme decides whether where one decides stands out from what
   one decides it by.
7. **What has its own way with the window is refused**: a `document_pane` follows the window by itself, and a
   `section_nav` goes through a page that scrolls.

## Consequences

- `:page` overrides the heights that a theme gives a matrix, a graph's table, a log and a table, in that page.
- What is wider than the page still scrolls from side to side in its own frame. The other choice is a page that
  does, which is worse on a phone.
- A log in a page that scrolls no longer follows its own end. It grows, as the page does.
- The basic catalog has no page element, and does not read either option.
