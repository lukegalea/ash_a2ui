// The test projects for a Storybook over these catalogs: every story in Chromium, once per theme, plus the checks that
// need no browser. Each story must draw, pass its `play`, and have no accessibility violation in that theme.

// Playwright's own browser download does not run on every system (NixOS, for one), so a path may name another.
const executablePath = process.env.STORYBOOK_CHROMIUM || undefined;

/**
 * `storybookTest` and `playwright` are passed in, so a Storybook in another package uses its own copies.
 *
 * @param {{themes: string[], storybookTest: Function, playwright: Function, configDir?: string}} options
 */
export function storybookProjects({themes, storybookTest, playwright, configDir = ".storybook"}) {
  return [
    ...themes.map((theme) => ({
      extends: true,
      plugins: [storybookTest({configDir})],
      test: {
        name: theme,
        env: {STORYBOOK_THEME: theme},
        browser: {
          enabled: true,
          headless: true,
          provider: playwright({launchOptions: {executablePath}}),
          instances: [{browser: "chromium"}],
        },
      },
    })),
    {test: {name: "node", include: ["test/**/*.test.js"], environment: "node"}},
  ];
}
