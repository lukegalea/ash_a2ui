# 0028. A recipe writes a spec, and a judge is the host's

- Status: proposed
- Date: 2026-12-13
- Builds on: [0027](0027-a-spec-names-its-sources.md) (what a spec may say),
  [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md) (input names things,
  the server resolves them)

## Context

With a layout and sources in the vocabulary, a model that composes a page writes the same
arrangements again and again: a queue beside a record, two records side by side. Each is a page of
JSON that can go wrong. A person can write the arrangement once, and the model can say what goes in
it.

A composed surface was also evaluated on one thing: whether it resolves. That says nothing about
whether it answers what was asked.

## Decision

1. **A recipe is a named function from bindings to a spec**, in a module the host configures
   (`config :ash_a2ui, :recipes`, none by default). A spec names it with `recipe` and gives
   `bindings`, and holds nothing else.
2. **What a recipe makes is as untrusted as its bindings.** It goes through the bounds, the
   allowlist, the sources and the verifiers like any spec. A recipe adds no right.
3. **An expansion cannot name a recipe.** There is one level, so there is no depth to bound.
4. **An `expand` that raises, exits or answers with something else is refused in words.** The answer
   and the log say which recipe failed, and not on what: the bindings may hold what a person asked.
5. **A composed surface holds the spec that was made.** Serialized, it is what its reader saw, and
   a later change of the recipe does not change it. A request that is stored unresolved is expanded
   when it is opened. Promoted source is the whole declaration, under the comment
   `# recipe: <name>@<fingerprint of the request>`.
6. **Three recipes are shipped**: `review`, `directory` and `compare`. Each composes parts that a
   spec could write by hand, and a host chooses whether to offer them.
7. **A surface is evaluated on a ladder**: the schema, then `resolve/2`, then a judge. The judge is a
   behaviour (`AshA2ui.Dynamic.Judge`), and this package ships none and calls no model. One that is
   missing, that fails or that answers something else is `:not_judged`, which is not a pass.

## Consequences

- With recipes offered, the JSON Schema of a spec no longer requires `resource` and `components`,
  since a spec that names a recipe has neither. Saying "one or the other" takes an `anyOf` at the
  top, which some tool interfaces refuse. `resolve/2` still requires them.
- `expand` runs in the caller's process and nothing limits its time. It is the host's code.
- `compare` places two records of one world. A spec cannot name a world (ADR 0027), so it cannot
  place a plan beside what is live.
- The errors about what a recipe made have paths in that spec, which its author did not write. Each
  says which recipe made it.
