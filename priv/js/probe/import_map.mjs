/**
 * The import map a probe page loads its modules with, made from the node_modules tree it is served with.
 *
 * A page's own map names the packages it loads (lit, zod, ...). A package says where its modules are in its
 * package.json `exports`, including wildcard subpaths (`./data/*`) that an import map cannot write as a prefix,
 * since the browser adds no `.js`. `withImportMap` adds every one of those, read from the tree the page is served
 * with, for each package the page names; for the @a2ui packages they replace the page's own entries, so the page
 * follows the installed version instead of a list written for an older one.
 */

import {existsSync, readFileSync, readdirSync, writeFileSync} from "node:fs";
import {join} from "node:path";

// Always mapped from their exports, whether the page names them or not.
const PACKAGES = ["@a2ui/web_core", "@a2ui/lit", "@a2ui/markdown-it"];

/** Where an `exports` entry points for a browser's import, through nested conditions. */
const target = (value) => {
  if (typeof value === "string" || value == null) return value;
  for (const condition of ["browser", "import", "module", "default"]) {
    if (condition in value) return target(value[condition]);
  }
  return undefined;
};

/** The package a specifier names: `@scope/name` or `name`. */
const packageOf = (specifier) => {
  const parts = specifier.split("/");
  return specifier.startsWith("@") ? parts.slice(0, 2).join("/") : parts[0];
};

/** The import map entries of one package's `exports`, served under `prefix`. */
function packageEntries(nodeModules, name, prefix) {
  const file = join(nodeModules, name, "package.json");
  if (!existsSync(file)) return {};
  const manifest = JSON.parse(readFileSync(file, "utf8"));
  // A package without `exports` names its one entry by `module` or `main`.
  const main = manifest.module ?? manifest.main;
  const exports = manifest.exports ?? (main ? {".": main.startsWith("./") ? main : `./${main}`} : {});
  const entries = {};

  for (const [subpath, value] of Object.entries(exports)) {
    const to = target(value);
    if (!to) continue;
    const specifier = subpath === "." ? name : `${name}/${subpath.slice(2)}`;

    if (subpath.includes("*")) {
      const [toDir, toExt] = to.slice(2).split("*");
      const dir = join(nodeModules, name, toDir);
      if (!existsSync(dir)) continue;
      for (const entry of readdirSync(dir)) {
        if (!entry.endsWith(toExt)) continue;
        const stem = entry.slice(0, entry.length - toExt.length);
        entries[specifier.replace("*", stem)] = `${prefix}${name}/${toDir}${entry}`;
      }
    } else {
      entries[specifier] = `${prefix}${name}/${to.slice(2)}`;
    }
  }

  return entries;
}

/** `names` and every package they depend on that the tree has. */
function withDependencies(nodeModules, names) {
  const found = new Set();
  const visit = (name) => {
    const file = join(nodeModules, name, "package.json");
    if (found.has(name) || !existsSync(file)) return;
    found.add(name);
    const manifest = JSON.parse(readFileSync(file, "utf8"));
    for (const dependency of Object.keys({...manifest.dependencies, ...manifest.peerDependencies})) visit(dependency);
  };
  names.forEach(visit);
  return found;
}

/** `html` with the @a2ui packages' exports added to its import map. */
export function withImportMap(html, nodeModules, prefix = "./nm/") {
  return html.replace(/(<script type="importmap">)([\s\S]*?)(<\/script>)/, (_all, open, body, close) => {
    const map = JSON.parse(body);
    const named = Object.keys(map.imports).filter((key) => !key.startsWith(".")).map(packageOf);
    for (const name of withDependencies(nodeModules, [...named, ...PACKAGES])) {
      // What the page writes itself wins: it may name a file the exports do not.
      map.imports = {...packageEntries(nodeModules, name, prefix), ...map.imports};
    }
    for (const name of PACKAGES) Object.assign(map.imports, packageEntries(nodeModules, name, prefix));
    return `${open}\n${JSON.stringify(map, null, 2)}\n${close}`;
  });
}

/** Copies the probe page `name` from `probeDir` into the web root `root`, with its import map made whole. */
export function copyPage(probeDir, root, name, nodeModules) {
  const html = readFileSync(join(probeDir, name), "utf8");
  writeFileSync(join(root, name), withImportMap(html, nodeModules));
}
