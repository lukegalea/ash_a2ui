# Storybook

Every component of the admin catalog, drawn from real A2UI 1.0 messages by the catalogs this package ships. Use it to
build a component before any host has a screen for it, and to see what a change does to the others.

```bash
cd storybook
npm ci
npm run dev     # http://127.0.0.1:6006
npm test        # every story in Chromium, in each theme, with an accessibility check
npm run build   # static files in dist/
npm run shots -- --match datagrid --themes light,dark   # screenshots of the build
```

Playwright's own Chromium does not run on every system. `STORYBOOK_CHROMIUM` names another one to use. `devenv shell`
sets it.

## Writing a story

A component has one file, `stories/components/<name>.stories.js`:

```js
import {at, componentMeta} from "../../support/surface.js";

export default {title: "Catalog/fieldDisplay", ...componentMeta("fieldDisplay")};

export const Empty = {
  args: {label: "Closed on", value: at("/detail/case/closed_on"), emptyText: "Not closed yet"},
  parameters: {data: {detail: {case: {closed_on: null}}}},
};
```

- `args` are the component's props, as they travel on the wire. The controls and the API table come from
  `priv/a2ui/admin_v1/catalog.json`.
- `parameters.data` is the surface's data model, `children` the components the props name, `wrap` the parents, and
  `width` the width in pixels.
- A prop the schema does not allow fails the story, as does a parent the component may not sit in.
- Cover the states a reader meets: the plain one, empty, error, long text, masked where the component masks, and
  `Narrow` at 360 pixels, which every component must have.
- A `play` function checks behaviour. `find` and `textOf` see through shadow roots.

## Tests

Each story must draw, pass its `play` and have no accessibility violation, in every theme. A component without a story
file fails `test/coverage.test.js`.

A violation that cannot be fixed with the story is marked on that story alone, with its issue:

```js
export const Busy = {
  // https://github.com/lukegalea/ash_a2ui/issues/<n>
  parameters: {a11y: {test: "todo"}},
};
```

## Using it from another package

`support/` is written to be shared. A package with its own theme calls `createPreview`, `storybookProjects` and
`shippedSources` with its own settings, and lists these story files beside its own. `storybookProjects` takes the two
Vitest plugins as arguments, so they come from the other package's own `node_modules`.
