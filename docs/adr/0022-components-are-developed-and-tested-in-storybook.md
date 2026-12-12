# 0022. Components are developed and tested in Storybook, from the messages the server sends

- Status: proposed
- Date: 2026-12-12
- Builds on: [0001](0001-custom-component-catalogs.md) (the admin catalog and its factories),
  [0006](0006-the-js-elixir-boundary.md) (the shipped JS imports nothing from the host, and the
  gap it records: nothing here proves a browser rendering the output)

## Context

The admin catalog has 29 components. Until now the ways to see one were a running host with a
resource that needs it, or `priv/js/nb_demo.html`, which draws the element library and not the
catalog. `mix js.test` drives the elements in a small DOM stand-in, which has no layout, no
colour and no accessibility tree. So a component could pass every test and be unreadable.

That was not a theory. The first run of real payloads in a browser found, in the stock theme:
muted text at 1.3:1 in dark, the primary colour at 3.3:1 as link text, badges at 2.9:1 in light,
and `a2ui-dark` doing nothing on a surface made of admin components alone.

Three tools were weighed:

- **Phoenix Storybook** draws HEEx function components. The catalog is Lit elements fed by A2UI
  messages, so each story would need a page of glue.
- **Our own gallery page** means writing and keeping controls, docs, theme switching, a test
  runner and an accessibility check.
- **Storybook for web components** has those, and runs each story as a browser test.

## Decision

1. **`storybook/` at the root of this repository** holds a Storybook for web components. It is
   not in the Hex package (`files` in `mix.exs`) and no shipped file depends on it.
2. **A story is A2UI 1.0 messages.** Its args are a component's props as they travel on the wire,
   and the surface is drawn by the catalogs the package ships, through the same factories a host
   calls. There is no second way to draw a component for a story.
3. **A story cannot show what the server could not send.** Every component in a story is checked
   against the catalog's JSON Schema, and its parent against `allowedParents`. A problem fails
   the story.
4. **Every component has a story file**, with at least a narrow one. A test reads the catalog and
   fails on a missing file.
5. **Every story is a browser test, in light and in dark.** It must draw, pass its own checks and
   have no accessibility violation. A known violation is marked on its one story, with an issue.
   `heading-order` is off: a component cannot know the heading level around it.
6. **Nothing leaves the machine.** Telemetry is off, the dev server listens on 127.0.0.1, and no
   image-comparison service is used.
7. **`support/` can be used by another package** that has its own theme, so it can draw these
   stories under that theme.

## Consequences

- ADR 0006's gap is closed for the renderer the package is written against. It stays open for a
  published renderer release: `storybook/package.json` pins the same build that hosts vendor.
- A new component, prop shape or tone arrives with a story, and CI has one more job.
- The Storybook brings about 250 npm packages, used only in `storybook/` and pinned exactly.
- Pictures are looked at by people. A wrong layout that is still readable passes.

## Reversal

Delete `storybook/` and its CI job. Nothing else refers to them.

## Follow-ups

- Move the pin to a published renderer release when hosts do.
