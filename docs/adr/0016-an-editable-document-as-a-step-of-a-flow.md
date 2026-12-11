# 0016. An editable document as a step of a flow: its drafts carried in the browser, its action run from a later page

- Status: proposed
- Date: 2026-12-11
- Builds on: [0012](0012-editable-documents.md) (drafts on the client, parsed again on the
  submit), [0013](0013-values-pending-review-reach-the-action.md) and
  [0014](0014-the-submit-lifecycle-of-an-editable-document.md) (the values waiting and the
  confirmation reach the action), [0015](0015-leaving-an-editable-document-with-unsaved-edits.md)
  (the leave guard), and [0001](0001-custom-component-catalogs.md) section 8 (an additive
  minor, admin catalog 3.38.0).

## Context

A flow of pages (`flow_progress`, each page its own surface) often reviews a document on one
page and creates the record from a later one, after an optional step (attachments, say). An
editable document's submit runs its action at once, and its drafts live in the surface's data
model, which a navigation to the next page drops. The later page cannot run the action: it does
not declare the document, and it has nothing to run it with.

## Decision

1. **`next_step` makes the document a step.** The bar's primary button is a link to the next
   page (addressed as `secondary_action` is: `href`, a page value, `live`), drawn in place of
   the submit. It runs nothing on the server.
2. **The drafts are carried in the browser, for the tab.** Next writes the document as drawn,
   the drafts (values, their states, rows, chosen records) and the check to the tab's session
   storage under a key the server names (the declaring surface's id and the document's name),
   then follows the link. Drafts already live on the client until the submit (ADR 0012), so the
   flow keeps them where they are; the server stores nothing between pages and the client's
   word is still never taken for a value: the final submit parses every text again. Where the
   page may not use session storage, a map that lives as long as the page does (enough across
   LiveView navigation).
3. **A later page declares `carried_document :name, from: Module`.** It resolves to the
   document of `from` (its action, fields, rows, source, confirmation, dialogs, leave guard and
   words) with the page's own `secondary_action`, and draws the document's bar only. Its submit
   is the document's `document_submit`, the drafts read from the carried state: the values
   parsed again, the source called again (`phase: :submit`, with this page's selections) for
   its `inputs`, the values still waiting under `pending_argument`, and `confirm_pending` asked
   and sent as on the document itself. The values are read and the action run on `from`'s
   resource. Nothing carried (the page opened directly), the submit is disabled.
4. **Going back shows the document as it was left.** A step drawn again restores the carried
   drafts and check when they were carried over the same drafts as loaded (the source loads
   the same document); otherwise it starts from the source, as before. A refused submit on the
   later page puts its messages on the values into the carried check, so going back shows them
   where they belong.
5. **Carried values are unsaved until the final submit.** Next and the later page's way back
   are not leaving: the leave guard does not ask for them. On the later page the guard asks as
   on the document, against the carried drafts as loaded. A successful submit clears the
   carried state; so does a discard.

## Consequences

- Admin catalog 3.38.0, additive: `editableDocument`'s optional `nextStep`, `carried` and
  `carryKey`. A renderer without them draws the submit on the step (the action runs there, as
  before) and an empty document on the later page.
- A step declares `/document/<name>/loaded` (as a leave guard does) so the element can tell
  whether carried drafts still fit.
- The carried state is the tab's: a second tab starts its own flow, and closing the tab drops
  it, as closing the page drops drafts today.
- The host's source must be able to load the document's `inputs` on the later page (from its
  own selections or the actor), since the later page runs the submit.
