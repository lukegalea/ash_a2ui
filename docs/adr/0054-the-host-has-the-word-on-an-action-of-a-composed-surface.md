# 0054. The host has the word on an action of a composed surface

- Status: proposed
- Date: 2026-12-14

## Context

A spec of `AshA2ui.Dynamic` may be written by a model. It has no key for `confirm`, `tone`, `effects` or
`prompt_options`, and `via` needs an allowlist: that an action asks first, or removes something, is the host's
statement. But the host had no place to make it. A composed surface drew such an action as a harmless one, or the host
left it out.

A spec also had no heading of its own for a page over one record, which a declared surface has in `page_header`.

## Decision

1. **The host names a declared surface**: `resolve(spec, actions_from: MyApp.CustomerUI)`, or a list of them. Its
   `action` entities say everything that the buttons of those actions say and do. There is no second language for it, and
   the same action looks the same on both pages.
2. **All of the word is the host's, not only the five options.** A spec that may say `"label": "Refresh"` for an action
   that closes an account has taken the host's word away without naming `confirm`. So `label`, `icon`, `prompt_title`,
   `prompt_fields`, `visible_when`, `via`, the label of a header's button and the words of a prompt's inputs are refused
   where they are not what the host says. A spec may repeat them, since one that was imported does.
3. **An action that no named surface offers is refused.** To draw it as before would be the friendlier reading. But its
   button would look like one the host has called harmless, and the host has said nothing of it. The error lists what is
   offered, so a model can correct itself. The named surfaces become the list of the actions that a spec may offer.
4. **A place that cannot carry the word is refused.** A button in a page header does not ask before it acts, so an action
   with `confirm` cannot be offered there. It would otherwise run at the first press. `row_actions` carries all of it.
5. **A page header's buttons need the host's word.** Without `actions_from:` a spec's `page_header` with `actions` is
   refused: a button there is a way to run an action that a check of a spec's `row_actions` does not see. A header's
   button says when it is shown with its own `visible`, as in the DSL, so an action's `visible_when` does not keep it
   out of a header.
6. **`refreshes` is the spec's and `key` is nobody's.** The first names tables of the page, and the second is one of the
   keys of the host's page. Neither is taken over.
7. **Without the option nothing changes**, but for the buttons of a page header (point 5), which are new.
8. **A spec has a `page_header`**, resolved into the entity the DSL has: context, title, tags, meta and buttons that run
   an action. A breadcrumb and a button that is a link have addresses of the host's pages, so a spec has no key for them.
9. **`page_header` has an `eyebrow`**, in the DSL and in a spec: the small word over the title, for what kind of record
   the page is of. It is sent as the property that the step of a flow already has, so the catalog does not change. A
   surface has one of the two.

## Consequences

- The named surface is also kept on the resolved `AshA2ui.Dynamic.Surface`, so its promoted source has the host's word.
  It is in no serialized spec: whoever loads one names it again.
- An action name is one action on a surface. Two resources with an action of the same name cannot both offer it on a
  surface that uses the option.
- A spec still writes its headings, and chooses which of the offered actions are there. What must not happen belongs in
  the policies and validations of the action.
- The drawing of a header without a breadcrumb no longer has the title a second time above itself, as a trail of one
  step.
