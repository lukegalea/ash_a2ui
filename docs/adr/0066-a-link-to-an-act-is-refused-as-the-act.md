# 0066. A link to an act is offered and refused as the act; a detail line takes its value

- Status: proposed
- Date: 2026-12-24
- Builds on: [0041](0041-the-rule-that-refuses-an-act-says-why.md) (the rule that refuses an act says why),
  [0001](0001-custom-component-catalogs.md) section 8 (additive props)

## Context

A host wants a record page's main button, such as "Send for approval", drawn as not available with its reason as a
tooltip ("3 fields still need review.") while the record is not ready, and refused on the server too. ADR 0041 does that
for a button that `run`s an update action: the action's `AshA2ui.Refusal` rule refuses it, and the button reads the same
rule. But a button whose act needs a page of its own (people to name, a message to write) is a link to that page
(`href`), and a link had neither the rule's reasons nor the act's policy: it showed to everyone with an address.

The same host wants a table's status to say how far a record has got under the status ("1 of 2 approved"). A
column's caption takes its value (`{value}` in `caption_text`, 1.11); its detail line took only a date.

## Decision

1. **A link names the act it leads to.** `leads_to :send_for_approval` on a `header_action` or an `act` with `href`.
   The link runs nothing. Where the page at its address runs the action, the rule refuses it there as before; that
   page is the host's, so the library cannot check that it does.
2. **It is offered as the act is.** Its `visible`, the action's `visible_when` and `Ash.can?/3` for that action decide
   it, at `_header_action_<name>` (`_pinned_act_<name>`), as for a button that runs the action. An actor who may not run
   the act does not see the link.
3. **It is refused by the act's one rule.** The link carries the action's `refusal`, and the record its words. While
   they give a reason the link is drawn as the button ADR 0041 draws: in the tab order, `aria-disabled`, described by
   the reasons, which show on hover, focus and press, and nothing is followed. With an empty list it is the link. There
   is still no condition that only the page reads (ADR 0041 decision 1): the surface declares which act, not when.
4. **The reasons can look like the theme's tooltips.** Tokens for their ground, ink, edge and shadow, and one that
   leaves out the "Not available now:" line, so a theme whose tooltips say the reason alone can draw it so. The
   defaults are as before.
5. **A detail line takes its value as a caption does.** `detail_value` names the table field the renderer puts, as it
   is, in place of `{value}` in `detail_text`, through the same function that fills a caption. A line whose value is
   empty is not drawn, as a caption without its value is not. The column's detail carries `valuePath` (admin catalog
   3.102).

## Consequences

- Only an update or destroy action carries an `AshA2ui.Refusal` rule, so a link that leads to a generic action is
  offered by the action's conditions and policies and is never drawn as refused.
- A refused link is drawn without its address, so one whose address is empty while the record is not ready is still
  shown, with its reasons. It is one element with and without them, so it keeps the focus when they change.
- A link that leads to an act is left out of a surface pinned to an instant, as a button that runs one is.
- The words in a value and in a reason are the host's, in the reader's language: the library places them and does not
  translate them. `detail_text` itself is translated in the metadata domain, as before.
- A `{value}` in `detail_text` needs a `detail_value`, and a `detail_value` a `{value}`: neither compiles alone.
- A renderer that does not know 3.102 draws such a link as a link (its `refusal` ignored), and the act's page still
  refuses; it shows a detail line's `{value}` as written.
