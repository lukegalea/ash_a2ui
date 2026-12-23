// Screenshots of the built Storybook, one per story and theme, for looking at many at once.
//
//     npm run build && npm run shots -- [--match TEXT] [--themes light,dark] [--width 1280] [--out shots]

import {createReadStream, existsSync, mkdirSync, readFileSync, statSync} from "node:fs";
import {createServer} from "node:http";
import {createRequire} from "node:module";
import {extname, join, normalize} from "node:path";
import {parseArgs} from "node:util";

// From the Storybook it runs in, so another package can run this script over its own build.
const {chromium} = createRequire(join(process.cwd(), "package.json"))("playwright");

const {values} = parseArgs({
  options: {
    match: {type: "string", default: ""},
    themes: {type: "string", default: "light"},
    width: {type: "string", default: "1280"},
    out: {type: "string", default: "shots"},
    dist: {type: "string", default: "dist"},
    grey: {type: "boolean", default: false},
  },
});
const TYPES = {".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".css": "text/css",
  ".json": "application/json", ".svg": "image/svg+xml", ".woff2": "font/woff2", ".wasm": "application/wasm"};

const server = createServer((request, response) => {
  const path = join(values.dist, normalize(new URL(request.url, "http://x").pathname));
  if (!existsSync(path) || !statSync(path).isFile()) return response.writeHead(404).end();
  response.writeHead(200, {"content-type": TYPES[extname(path)] ?? "application/octet-stream"});
  createReadStream(path).pipe(response);
});
await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const base = `http://127.0.0.1:${server.address().port}`;

const {entries} = JSON.parse(readFileSync(join(values.dist, "index.json"), "utf8"));
const stories = Object.values(entries).filter((entry) => entry.id.includes(values.match.toLowerCase()) && entry.type === "story");
mkdirSync(values.out, {recursive: true});

const browser = await chromium.launch({executablePath: process.env.STORYBOOK_CHROMIUM || undefined});
let failed = 0;
for (const story of stories) {
  for (const theme of values.themes.split(",")) {
    const page = await browser.newPage({viewport: {width: Number(values.width), height: 800}});
    const errors = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.goto(`${base}/iframe.html?id=${story.id}&viewMode=story&globals=theme:${theme}`);
    await page.waitForSelector("#storybook-root > *", {timeout: 15_000}).catch(() => errors.push("drew nothing"));
    await page.waitForLoadState("networkidle");
    await page.waitForTimeout(300);
    if (values.grey) await page.addStyleTag({content: "html{filter:grayscale(1)}"});
    const file = join(values.out, `${story.id}.${theme}${values.grey ? ".grey" : ""}.png`);
    // A browser's first capture can fail before its compositor is up; the second does not.
    const shoot = () => page.screenshot({path: file, fullPage: true});
    await shoot().catch(shoot);
    console.log(errors.length ? `ERROR ${file}: ${errors.join("; ").slice(0, 300)}` : file);
    failed += errors.length > 0;
    await page.close();
  }
}
await browser.close();
server.close();
process.exitCode = failed > 0 ? 1 : 0;
