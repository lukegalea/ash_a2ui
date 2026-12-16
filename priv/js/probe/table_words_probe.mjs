/**
 * Table words probe: a data grid beside its record, as a split view lays a page out, in a 1440 window and on a 390
 * phone, in light and dark. It reads the built Storybook (storybook/dist, from `npm run build`), the stories
 * Catalog/dataGrid "Beside its record" and "Beside its record on a phone":
 *
 *   - no word of a cell is drawn on two lines ("Certificati" / "on"); a token breaks only between its parts;
 *   - the buttons in a row stay on one line, and their column is no wider than they are.
 *
 * Run:
 *
 *     (cd storybook && npm run build) && node priv/js/probe/table_words_probe.mjs [--port N]
 *
 * Chrome comes from $CHROME, Playwright from $PLAYWRIGHT_NODE_MODULES. Screenshots land in $PROBE_SCREENSHOTS, or in
 * screenshots/. Exit code is the verdict.
 */

import {createReadStream, existsSync, mkdirSync, statSync} from "node:fs";
import {createServer} from "node:http";
import {dirname, extname, join, normalize, resolve} from "node:path";
import {fileURLToPath} from "node:url";

const probeDir = dirname(fileURLToPath(import.meta.url));
const shotDir = process.env.PROBE_SCREENSHOTS ?? join(probeDir, "screenshots");
const dist = resolve(probeDir, "../../../storybook/dist");

const args = process.argv.slice(2);
const arg = (name, fallback) => {
  const index = args.indexOf(`--${name}`);
  return index !== -1 ? args[index + 1] : fallback;
};
const port = Number(arg("port", "4194"));
const executablePath = process.env.CHROME || undefined;
const playwrightModule = `${process.env.PLAYWRIGHT_NODE_MODULES ?? `${process.cwd()}/node_modules`}/playwright/index.mjs`;
const {chromium} = await import(playwrightModule);

if (!existsSync(join(dist, "iframe.html"))) {
  console.log(`FAIL  no Storybook build at ${dist}: run npm run build in storybook/ first`);
  process.exit(1);
}

const TYPES = {
  ".html": "text/html",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".css": "text/css",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".woff2": "font/woff2",
};
const server = createServer((request, response) => {
  const path = join(dist, normalize(new URL(request.url, "http://x").pathname));
  if (!existsSync(path) || !statSync(path).isFile()) return response.writeHead(404).end();
  response.writeHead(200, {"content-type": TYPES[extname(path)] ?? "application/octet-stream"});
  createReadStream(path).pipe(response);
});
await new Promise((ready) => server.listen(port, "127.0.0.1", ready));
const base = `http://127.0.0.1:${port}`;

const results = [];
const failures = [];

const WINDOWS = [
  {story: "catalog-datagrid--beside-its-record", width: 1440, height: 900},
  {story: "catalog-datagrid--beside-its-record-on-a-phone", width: 390, height: 844},
];

// What the page shows: the words drawn on two lines, the cells looked at, and each row's buttons.
function measure() {
  const deep = (root, out = []) => {
    for (const element of root.querySelectorAll("*")) {
      out.push(element);
      if (element.shadowRoot) deep(element.shadowRoot, out);
    }
    return out;
  };
  const all = deep(document);
  const cells = all.filter(
    (element) => element.matches("td, th[scope='row'], .card-field dd") && element.getClientRects().length > 0,
  );
  const split = [];
  for (const cell of cells) {
    const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      for (const match of node.data.matchAll(/[^\s\-–—/]+/g)) {
        const range = document.createRange();
        range.setStart(node, match.index);
        range.setEnd(node, match.index + match[0].length);
        const rects = [...range.getClientRects()].filter((rect) => rect.width > 0);
        const lines = new Set(rects.map((rect) => Math.round(rect.top)));
        if (lines.size > 1) split.push(match[0]);
      }
    }
  }
  const rows = all
    .filter((element) => element.matches(".grid-table .row-buttons") && element.getClientRects().length > 0)
    .map((buttons) => ({
      lines: new Set([...buttons.querySelectorAll("button")].map((button) => Math.round(button.offsetTop))).size,
      cell: Math.round(buttons.closest("td").getBoundingClientRect().width),
      buttons: Math.round(buttons.getBoundingClientRect().width),
    }));
  return {cells: cells.length, split, rows};
}

const browser = await chromium.launch({executablePath});
mkdirSync(shotDir, {recursive: true});
try {
  for (const {story, width, height} of WINDOWS) {
    for (const theme of ["light", "dark"]) {
      const label = `${width} ${theme}`;
      const page = await browser.newPage({viewport: {width, height}});
      const errors = [];
      page.on("pageerror", (error) => errors.push(error.message.slice(0, 200)));
      try {
        await page.goto(`${base}/iframe.html?id=${story}&viewMode=story&globals=theme:${theme}`);
        await page.waitForSelector("#storybook-root > *", {timeout: 15_000});
        await page.waitForLoadState("networkidle");
        await page.waitForTimeout(300);
        const seen = await page.evaluate(measure);
        const shoot = () => page.screenshot({path: join(shotDir, `table_words-${width}-${theme}.png`), fullPage: true});
        await shoot().catch(shoot);
        const problems = [
          ...errors.map((error) => `page error: ${error}`),
          ...(seen.cells === 0 ? ["no cell drawn"] : []),
          ...seen.split.map((word) => `"${word}" drawn on two lines`),
          ...seen.rows.filter((row) => row.lines > 1).map((row) => `a row's buttons on ${row.lines} lines`),
          ...seen.rows
            .filter((row) => row.cell > row.buttons + 32)
            .map((row) => `actions column ${row.cell}px for ${row.buttons}px of buttons`),
        ];
        if (problems.length > 0) failures.push(`FAIL  ${label}: ${problems.join("; ")}`);
        else results.push(`ok    ${label}: ${seen.cells} cells, every word whole`);
      } catch (error) {
        failures.push(`FAIL  ${label}: ${error.message.split("\n")[0]}`);
      } finally {
        await page.close();
      }
    }
  }
} finally {
  await browser.close();
  server.close();
}

console.log([...results, ...failures].join("\n"));
process.exit(failures.length ? 1 : 0);
