// The preview settings shared by every Storybook over these catalogs. A package with its own theme calls this with
// its own list and imports its own style sheets.

/**
 * @param {{themes: {value: string, title: string, attributes: Record<string, string>}[]}} options
 *   `attributes` are set on <html>, where hosts switch themes: token sheets resolve at `:root`.
 */
export function createPreview({themes}) {
  const names = [...new Set(themes.flatMap((theme) => Object.keys(theme.attributes)))];
  return {
    tags: ["autodocs"],
    globalTypes: {
      theme: {
        description: "Theme",
        toolbar: {title: "Theme", icon: "paintbrush", items: themes.map(({value, title}) => ({value, title})), dynamicTitle: true},
      },
    },
    // The test run sets the theme it is for (see support/vitest.js).
    initialGlobals: {theme: import.meta.env.STORYBOOK_THEME ?? themes[0].value},
    parameters: {
      controls: {expanded: true, sort: "requiredFirst"},
      // A violation fails the story's test. A known one is marked on its story, with the issue that tracks it.
      a11y: {
        test: "error",
        // A component cannot know the heading level around it, so this rule can only judge a host's whole page.
        config: {rules: [{id: "heading-order", enabled: false}]},
      },
      options: {storySort: {order: ["Start here", "Foundations", "Catalog", "Surfaces"]}},
    },
    decorators: [
      (story, {globals}) => {
        const theme = themes.find(({value}) => value === globals.theme) ?? themes[0];
        for (const name of names) {
          if (theme.attributes[name]) document.documentElement.setAttribute(name, theme.attributes[name]);
          else document.documentElement.removeAttribute(name);
        }
        return story();
      },
    ],
  };
}
