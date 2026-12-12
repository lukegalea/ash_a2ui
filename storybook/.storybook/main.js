import {shippedSources} from "../support/vite.js";

/** @type {import("@storybook/web-components-vite").StorybookConfig} */
export default {
  stories: ["../stories/**/*.mdx", "../stories/**/*.stories.js"],
  addons: [
    "@storybook/addon-docs",
    "@storybook/addon-a11y",
    "@storybook/addon-vitest",
    "@storybook/addon-mcp",
  ],
  framework: "@storybook/web-components-vite",
  // The scripts also need STORYBOOK_DISABLE_TELEMETRY=1: this flag is read after a first event is sent.
  core: {disableTelemetry: true},
  viteFinal: (config) => shippedSources(config),
};
