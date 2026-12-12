import {storybookTest} from "@storybook/addon-vitest/vitest-plugin";
import {playwright} from "@vitest/browser-playwright";
import {defineConfig} from "vitest/config";
import {storybookProjects} from "./support/vitest.js";

export default defineConfig({
  test: {projects: storybookProjects({themes: ["light", "dark"], storybookTest, playwright})},
});
