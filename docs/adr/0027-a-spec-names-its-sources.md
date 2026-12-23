# 0027. A composed surface names its sources, and says nothing the host decides

- Status: proposed
- Date: 2026-12-13
- Builds on: [0008](0008-the-dsl-compiles-to-one-resolved-view-and-the-verifiers-are-the-validator.md) (the same verifiers for a declared and a
  composed surface), [0009](0009-untrusted-input-names-things-and-the-server-resolves-them.md)
  (input names things, the server resolves them), [0023](0023-a-chart-says-what-its-rows-are.md)
  (a chart says what its rows are), [0025](0025-a-world-is-part-of-the-address.md) (the world is
  part of the address)

## Context

A spec of `AshA2ui.Dynamic` is written by a model and shown to a person over their real data. Its
vocabulary was tables, forms and details. A surface with a layout, a chart or a tree had to be
declared.

Those components read a module of the host (`AshA2ui.Tree.Source`, `AshA2ui.Graph.Source` and so
on) or run a generic action. They also carry words the library makes mandatory: that rows are
simulated, that a set was made up, that a table reads the live records beside another world. A
model that can name the module, or decide whether the words are drawn, can show a person
something false over data that is true.

The importer left out a part of a declared surface without a word when it had none for it, and the
parser ignored some keys that the component's kind does not draw. Both look like success to whoever
reads the result.

## Decision

1. **A source is offered by the host under a name** (`sources:` of `resolve/2`, none by default).
   A spec gives the name. It is compared as text; no module, action or atom is made from it. One
   that is not offered, or not for that kind of component, is refused with the names that are.
2. **For a chart or a report the host offers one action** and lists the keys of its rows that may be
   shown. Only its public arguments can be asked for. The action runs as the reader, under its
   policies.
3. **What the rows are is the host's statement, in the offer.** `simulated`, `synthetic`, `action` and
   `world` are not keys of a spec. Each is refused with who decides it. Rows that are simulated or
   made up are offered to charts only, because a report has no label for them.
4. **Every key is drawn or refused, by its path.** That holds for a misspelt key at any depth, and
   for one that another kind of component draws.
5. **The importer carries what is declared or reports it.** A test runs it over every surface of the
   suite and compares what comes back with what was declared.
6. **A spec is bounded before it is read**: its depth, its number of values and its bytes
   (`AshA2ui.Dynamic.Bounds`). Each number a spec may give has the range the schema states.
7. **The text of a spec is words.** A link or a picture in Markdown is refused, and a table's
   `footer_link` leads to a page of the same site.
8. **The schema, the parser and the promoter have one vocabulary.** Tests compare them key by key.

## Consequences

- A host that offers no source sees the vocabulary it had, with `layout` and `document_pane` added.
- A spec that carried a key nobody drew used to resolve and is now refused. Stored specs are
  re-validated when they are opened, so the person who opens one sees the error.
- The names a spec gives its own parts, and the fields it names, still become atoms, because the
  verifiers of ADR 0008 read atoms and their messages are what a model corrects itself by. Their
  number is bounded by the size of a spec, and new ones are refused once half of the node's atom table
  is in use.
- A surface cannot place the live records beside another world from a spec. That needs a
  declared surface.
- A source that is a module enforces its own access, as it does on a declared surface.
