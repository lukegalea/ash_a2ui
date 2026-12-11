# 0015. Leaving an editable document with unsaved edits asks first

- Status: proposed
- Date: 2026-12-11
- Builds on: [0012](0012-editable-documents.md) (drafts on the client, nothing stored until the
  submit), [0014](0014-the-submit-lifecycle-of-an-editable-document.md) (the element draws its
  dialogs with the catalog's confirm dialog), [0006](0006-the-js-elixir-boundary.md) (the
  server decides meaning, the browser draws) and [0001](0001-custom-component-catalogs.md)
  section 8 (an additive minor, admin catalog 3.31.0).

## Context

An editable document keeps the person's edits in the browser until they submit (ADR 0012).
Leaving the page (a breadcrumb, a back link, closing the tab) drops them without a word. Only
the element knows whether it holds edits, and the clicks that leave are drawn by other
components and handled by LiveView or the hook, so a host cannot ask in between without
replacing the component and wrapping every link on the page.

## Decision

1. **`leave_guard` is opt-in, in the host's words.** `title`, `body`, and two choices: keep
   editing (also Escape and the backdrop) and discard and leave, with library defaults for
   the choices. The element draws it with the catalog's confirm dialog, as ADR 0014's
   dialogs, the discard as the destructive choice.
2. **"Unsaved" is a difference from what was loaded.** The server writes the drafts as the
   source loaded them to `/document/<name>/loaded`, only when the guard is declared, and the
   element compares its drafts with them: a value's text, state or chosen record, a row
   added, removed or moved. A review counts: it is the person's work and leaving loses it. A
   comparison with the element's first sight of the drafts was not chosen: an element drawn
   again mid-edit would take the edits as the baseline and stop asking.
3. **A link's click is stopped before anything follows it.** A capture-phase click listener
   on the window finds the first `<a href>` in the click's composed path (so a link inside a
   shadow root counts) and, while the drafts differ, stops the click before LiveView's link
   handler or the hook's live links see it. Discard clicks the same link again with the
   guard stood down, so LiveView, the hook or the browser follow it as they would have. A
   modified or middle click, a `target` or `download`, a fragment of this page and an
   address that is not http(s) are not leaving.
4. **Back and forward use LiveView's own cancellable event.** LiveView 1.2.8 and later
   dispatch `phx:before-navigate`; the element cancels it while the drafts differ and, on
   discard, goes back or forward again. Older LiveView versions go back without asking.
5. **The browser's unload is the browser's.** `beforeunload` asks with the browser's own
   prompt, whose words no page can set.
6. **A successful submit stands it down** until the next edit: the host's
   `on_document_submit` (ADR 0014) may navigate away at once. So does a discard.

## Consequences

- Admin catalog 3.31.0, additive: `editableDocument.leaveGuard` and
  `/document/<name>/loaded`, both only when declared. A renderer without it never asks.
- A navigation the server starts (`push_navigate` from an event) is not a click and is not
  asked about; a host does not start one while the document may hold edits.
- The drafts travel twice on a guarded document's render (as loaded and as drafts).
