# 0029. An action's tone is drawn, and asks nothing

- Status: proposed
- Date: 2026-12-13
- Builds on: [0001](0001-custom-component-catalogs.md) (extended keys never ride on a
  basic component as if the basic catalog had them),
  [0027](0027-a-spec-names-its-sources.md) (what the host decides, a spec does not say)

## Context

A button is red in the admin catalog when its action is a destroy or declares
`confirm :destructive`, and both ask before they run. An action that refuses something and needs no
question ("Reject", "Withdraw") looked like the approval beside it. The basic `Button` has the
variants default, primary and borderless, in a schema that is not ours to change.

## Decision

1. **`tone :danger` is declared on the `action`**, where its label is, and every button that runs the
   action is drawn in it. A `header_action` or a `step_action` that runs the action takes the tone of
   its `action`. One that is a link has no action behind it and says its own.
2. **The tone and the question are apart.** `tone :danger` is drawn and asks nothing.
   `confirm :destructive` asks, and is red as before. A destroy keeps its confirmation. An action may
   declare both. In the payload, `destructive` goes on meaning "ask first", and a row action that only
   has the tone carries `tone`, so a client with an older catalog does not start asking.
3. **The tone is apart from the emphasis.** `variant` says how loud a button is, and the tone what it
   does, so a primary, a secondary and a quiet button each have a red form.
4. **There is one word.** The option is refused for any other until something needs a second.
5. **A basic `Button` carries the tone in its own metadata**:
   `@metadata: {extensions: {ash_a2ui: {tone: "danger"}}}`. A2UI 1.0 gives every component that place
   for what a vendor adds. Another client draws the button in its variant, with its label and its
   action. An own component in place of the basic one would leave such a client with no button.
6. **The tone is colour, so the label has to say it.** Nothing about the tone is announced, and the
   button's name is what a screen reader and a reader who does not see red go by.
7. **A tone that nothing would draw is refused** when the surface compiles. A form has one submit for
   the action that creates and the one that edits, so it is red only when both declare the tone.
8. **A composed surface cannot say it.** Whether an action refuses, removes or stops is the host's
   statement about the action. A model that could set it could also leave it out, or paint an approval
   red. The spec's key is refused with that reason.
9. **Red words and a red face are two tokens.** On a dark page no one red has a contrast of 4.5:1
   both as words on the page and as a face under white words. `--ash-admin-destructive-text` and
   `--a2ui-button-danger-text` are the words, and fall back to the face.

## Consequences

- A composed surface draws such an action in its ordinary variant, and the importer reports the tone
  it leaves out. An offer of actions by the host could carry the tone later, as an offer of sources
  carries `simulated`.
- The save bar, inline editing and a click on a row have no tone: the first two save what a person
  typed, and the last only opens or selects.
- `renderActionButton` already got `destructive`. It can now be true with `tone: "default"`, and for a
  button that asks nothing. A host that opens its own dialog on `destructive` has to stop: `onClick`
  opens the catalog's, for an action that asks.
- `@a2ui/web_core` 0.15.0 refuses a component with any key that starts with `@`, as it does for
  `@checks` and `@catalogId`. Only a surface that declares a tone on a basic Button has the key.
