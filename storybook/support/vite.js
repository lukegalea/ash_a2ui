// The Vite settings a Storybook over the shipped catalogs needs, for this one and for a package that adds its own
// theme or stories on top.
//
// `priv/js` ships source and has no node_modules, so its bare imports (`lit`, `@a2ui/lit`, ...) must resolve from the
// Storybook that runs them. The same rule keeps one copy of Lit in the page: with two, components register against
// the other copy and draw nothing, with no error.

import {createReadStream, existsSync, realpathSync} from "node:fs";
import {dirname, join, sep} from "node:path";
import {fileURLToPath} from "node:url";

/** The root of this package's checkout (or of `deps/ash_a2ui` in a host). */
export const PACKAGE_ROOT = realpathSync(join(dirname(fileURLToPath(import.meta.url)), "..", ".."));

const bare = (id) => !/^(\.|\/|\0|[a-z][a-z0-9+-]*:)/i.test(id);

/** Resolves the bare imports of any file outside `root` (the running Storybook) from `root`. */
export function resolveFromStorybook(root) {
  const here = realpathSync(root);
  return {
    name: "ash-a2ui:resolve-from-storybook",
    enforce: "pre",
    async resolveId(id, importer, options) {
      if (!importer || !bare(id)) return null;
      const file = importer.split("?")[0];
      if (file.startsWith(here + sep) || file.includes(`${sep}node_modules${sep}`)) return null;
      if (!existsSync(file)) return null;
      return this.resolve(id, join(here, "package.json"), {...options, skipSelf: true});
    },
  };
}

/**
 * Serves the worker of pdf.js as the file it is. Vite would rewrite its 2 MB as a module of the app, with a source map
 * of 5 MB. That takes seconds on a busy machine, once for each theme, and the server answers nothing else meanwhile.
 */
function pdfWorkerAsItIs(root) {
  const file = join(realpathSync(root), "node_modules/pdfjs-dist/build/pdf.worker.mjs");
  return {
    name: "ash-a2ui:pdf-worker-as-it-is",
    configureServer(server) {
      server.middlewares.use((request, response, next) => {
        if (!request.url.endsWith("/pdfjs-dist/build/pdf.worker.mjs") || !existsSync(file)) return next();
        response.setHeader("content-type", "text/javascript");
        createReadStream(file).pipe(response);
      });
    },
  };
}

/** Adds what stories over `priv/js` need to a Vite config. `root` is the running Storybook's directory. */
export function shippedSources(config, root = join(PACKAGE_ROOT, "storybook")) {
  config.plugins = [resolveFromStorybook(root), pdfWorkerAsItIs(root), ...(config.plugins ?? [])];
  config.resolve = {...config.resolve, dedupe: ["lit", "@a2ui/lit", "@a2ui/web_core", "@lit/context", "zod"]};
  config.server = {...config.server, fs: {...config.server?.fs, allow: [PACKAGE_ROOT, root]}};
  // Vite's minifier rewrites `light-dark()` for older browsers. Inside a custom property, which is where a theme uses
  // it, the result is not a colour, and the built Storybook would draw with no theme at all.
  config.build = {...config.build, cssMinify: false, cssTarget: "esnext"};
  config.optimizeDeps = {
    ...config.optimizeDeps,
    // Found only through lazy imports; listed so the first chart, diagram or document does not reload the page
    // half way through a test.
    include: [
      ...(config.optimizeDeps?.include ?? []),
      "lit", "@a2ui/lit", "@a2ui/web_core", "@a2ui/web_core/catalogs/basic/v1", "@a2ui/markdown-it", "@lit/context",
      "@observablehq/plot", "cytoscape", "@dagrejs/dagre", "mermaid", "pdfjs-dist/build/pdf.mjs", "ajv/dist/2020.js",
    ],
  };
  return config;
}
