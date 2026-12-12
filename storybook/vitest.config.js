import {defineConfig} from "vitest/config";
import {storybookProjects} from "./support/vitest.js";

export default defineConfig({test: {projects: storybookProjects({themes: ["light", "dark"]})}});
