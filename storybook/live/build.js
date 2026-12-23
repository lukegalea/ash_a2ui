// Builds page.js into dist-live, which the endpoint of test/live/page.exs serves.

import {fileURLToPath} from "node:url";
import {build} from "vite";

import {shippedSources} from "../support/vite.js";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));

await build(
  shippedSources({
    root: here(".."),
    configFile: false,
    base: "/assets/",
    logLevel: "warn",
    build: {
      outDir: here("../dist-live"),
      emptyOutDir: true,
      chunkSizeWarningLimit: 10_000,
      rolldownOptions: {
        input: here("page.js"),
        output: {entryFileNames: "page.js", assetFileNames: "[name][extname]"},
      },
    },
  }),
);
