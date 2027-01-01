# 0071. A receipt fact may be a link

- Status: proposed
- Date: 2026-12-31
- Builds on: [0024](0024-a-receipt-says-what-it-does-not-know.md) (a receipt is data the drawer draws);
  [0006](0006-the-js-elixir-boundary.md) (the server decides, the element draws)

## Context

A receipt step says who did something, on whose behalf, under which activity and correlation, and each of those is
words today. Those words name things that have pages of their own in the host: the audit entry an activity was, the run a
correlation id belongs to. A reader who wants to see the run has to copy the id and find the page.

The host knows where those pages are; the library does not, and must not guess a route.

## Decision

1. **A source may name a page per fact.** A step carries `hrefs`, a map from a fact (`:by`, `:on_behalf_of`,
   `:summary`, `:context`, `:integrity`, `:activity`, `:correlation_id`) to an address.
2. **The server passes only a page it can draw.** A fact row carries `href` only when the source named a non-empty
   text for a fact the step gives. A blank or non-text address, an address for a fact the step does not give, and any
   address for `:at` (a moment, drawn in the reader's time) are dropped. A receipt whose steps link nothing is the
   same state as before, byte for byte.
3. **The element draws the fact's words as the link** and follows it inside the LiveView as a live link
   (`data-a2ui-live="navigate"`, the hook's existing path through shadow roots). No new action, no new event.
4. **A link is never authorization.** The page it opens asks for the thing again, as the reader, and refuses what the
   reader may not see. The receipt does not check the address.

On the wire: a fact row's optional `href` (admin catalog 3.108). The catalogId is unchanged.

## Consequences

- A renderer that ignores `href` draws the text as before. The basic catalog draws the words only.
- A host decides where each fact leads; the same receipt source can link to a different page in another host.

## Reversal

The key is optional on the wire and in the step. Removing it means a source's `hrefs` is ignored again; nothing else
reads it.
