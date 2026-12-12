// The test projects for a Storybook over these catalogs: every story in Chromium, once per theme, plus the checks that
// need no browser. Each story must draw, pass its `play`, and have no accessibility violation in that theme.

import {storybookTest} from "@storybook/addon-vitest/vitest-plugin";
import {playwright} from "@vitest/browser-playwright";

// Playwright's own browser download does not run on every system (NixOS, for one), so a path may name another.
const executablePath = process.env.STORYBOOK_CHROMIUM || undefined;

/** @param {{themes: string[], configDir?: string}} options */
export function storybookProjects({themes, configDir = ".storybook"}) {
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
