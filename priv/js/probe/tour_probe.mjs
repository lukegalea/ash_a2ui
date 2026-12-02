/**
 * AshA2uiTour probe: the browser gate for priv/js/ash_a2ui_tour.js, which
 * happy-dom cannot give (it has no layout). Against two Lit elements, one in
 * the other's shadow root, below the fold:
 *
 *   - Driver.js draws its stage around an element inside a shadow root and
 *     inside a shadow root nested in another, and scrolls to it: the stage
 *     cutout is the element's own bounding box plus the stage padding;
 *   - the same step given as a selector string (what Driver.js resolves with
 *     `document.querySelector`) finds nothing inside a shadow root, which is
 *     why the player resolves anchors itself;
 *   - the steps play in order;
 *   - a row anchor skips a row with the `hidden` attribute;
 *   - a missing and an ambiguous anchor stop the tour with their marker and
 *     draw no stage;
 *   - no console errors.
 *
 * Run (the browser, Playwright's module and the pinned modules are the
 * caller's):
 *
 *   cd test/js && npm ci
 *   PLAYWRIGHT_NODE_MODULES=<dir holding playwright/> CHROME=<chromium> \
 *     node priv/js/probe/tour_probe.mjs
 *
 * Chromium needs `--disable-software-rasterizer` on a host without a GPU for
 * requestAnimationFrame to run at all (Driver.js animates on it); the probe
 * passes it.
 */

import {createServer} from "node:http";
import {existsSync, readFileSync, statSync} from "node:fs";
import {dirname, extname, join, resolve} from "node:path";
import {fileURLToPath} from "node:url";

const probeDir = dirname(fileURLToPath(import.meta.url));
const privJs = resolve(probeDir, "..");
const nodeModules = process.env.TOUR_NODE_MODULES || resolve(privJs, "../../test/js/node_modules");
const executablePath = process.env.CHROME || "/usr/bin/google-chrome";
const {chromium} = await import(`${process.env.PLAYWRIGHT_NODE_MODULES ?? `${process.cwd()}/node_modules`}/playwright/index.mjs`);

const types = {".js": "text/javascript", ".mjs": "text/javascript", ".css": "text/css", ".html": "text/html"};
const server = createServer((request, response) => {
  const path = request.url.split("?")[0];
  const file = path.startsWith("/nm/")
    ? join(nodeModules, path.slice(4))
    : path.startsWith("/catalog/")
      ? join(privJs, path.slice(9))
      : join(probeDir, path === "/" ? "tour_probe.html" : path.slice(1));
  if (existsSync(file) && statSync(file).isFile()) {
    response.writeHead(200, {"content-type": types[extname(file)] || "text/plain"});
    response.end(readFileSync(file));
  } else if (path === "/favicon.ico") {
    response.writeHead(204);
    response.end();
  } else {
    response.writeHead(404);
    response.end();
  }
}).listen(0, "127.0.0.1");
await new Promise((done) => server.once("listening", done));

// The server answers favicon requests with 204 so a 404 here is a real one.
const results = [];
const failures = [];
async function check(label, fn) {
  try {
    await fn();
    results.push(`ok    ${label}`);
  } catch (error) {
    failures.push(`FAIL  ${label}: ${error.message.split("\n")[0]}`);
  }
}
const expect = (actual, expected, note = "") => {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`${note} expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
};

const browser = await chromium.launch({executablePath, args: ["--disable-software-rasterizer"]});
const page = await browser.newPage({viewport: {width: 900, height: 600}});
const consoleErrors = [];
page.on("pageerror", (error) => consoleErrors.push(error.message));
page.on("console", (message) => {
  if (message.type() === "error") consoleErrors.push(`${message.text()} ${message.location().url}`);
});
await page.goto(`http://127.0.0.1:${server.address().port}/`);
await page.waitForFunction(() => window.ready);

const anchor = (selector, extra = {}) => ({selector, shadow: true, row: null, ...extra});
const step = (name, a) => ({name, title: name, body: [{type: "say", text: `Say ${name}`}], anchor: a});
const tour = (steps) => ({journey: "j", surface: "s", locale: "en", steps, continues: null});
const settle = () => page.waitForTimeout(600);

// Where the stage's cutout starts, and the stage padding (10) and radius (5)
// Driver.js adds around the element.
const stageMatches = (find) =>
  page.evaluate((findSource) => {
    const element = new Function(`return (${findSource})()`)();
    const rect = element.getBoundingClientRect();
    const path = document.querySelector("svg.driver-overlay path");
    const cutout = path.getAttribute("d").split("\n")[1].trim().match(/^M([-\d.]+),([-\d.]+) h([-\d.]+)/);
    const [x, y, width] = cutout.slice(1).map(Number);
    const near = (a, b) => Math.abs(a - b) < 1.5;
    return {
      stage: near(x, rect.x - 10 + 5) && near(y, rect.y - 10) && near(width, rect.width + 20 - 10),
      active: element.classList.contains("driver-active-element"),
      inView: rect.top >= 0 && rect.bottom <= window.innerHeight,
    };
  }, find);

const nameButton = `() => document.getElementById("card").shadowRoot.querySelector("[data-a2ui-field='/form/name']")`;
const deepButton = `() => document.getElementById("card").shadowRoot.querySelector("probe-inner").shadowRoot.querySelector("button")`;
const rowButton = `() => document.getElementById("card").shadowRoot.querySelector("[data-a2ui-row-id=r1] button")`;

await check("the stage surrounds elements in a shadow root and in one nested in another, in order", async () => {
  await page.evaluate((t) => window.playTour(t), tour([
    step("name", anchor("[data-a2ui-field='/form/name']")),
    step("deep", anchor("[data-a2ui-field='/form/deep']")),
  ]));
  await settle();
  expect(await page.textContent(".driver-popover-title"), "name", "first title");
  expect(await stageMatches(nameButton), {stage: true, active: true, inView: true}, "first step");
  await page.evaluate(() => document.querySelector(".driver-popover-next-btn").click());
  await settle();
  expect(await page.textContent(".driver-popover-title"), "deep", "second title");
  expect(await stageMatches(deepButton), {stage: true, active: true, inView: true}, "nested step");
  await page.evaluate(() => document.querySelector(".driver-popover-next-btn").click());
  await settle();
  expect(await page.evaluate(() => !!document.querySelector(".driver-popover")), false, "popover gone");
  expect(await page.evaluate((s) => new Function(`return (${s})()`)().classList.contains("driver-active-element"), deepButton), false, "class released");
});

await check("a string selector finds nothing inside a shadow root", async () => {
  const found = await page.evaluate(() => document.querySelector("[data-a2ui-field='/form/name']"));
  expect(found, null);
});

await check("a row anchor skips a row with the hidden attribute", async () => {
  await page.evaluate((t) => window.playTour(t), tour([
    step("archive", {selector: "[data-a2ui-action='archive']", shadow: true, row: {selector: "[data-a2ui-row-id]", visible_only: true}}),
  ]));
  await settle();
  expect(await stageMatches(rowButton), {stage: true, active: true, inView: true}, "row r1, not the hidden one");
  await page.evaluate(() => document.querySelector(".driver-popover-close-btn").click());
});

await check("a missing anchor stops the tour with its marker and draws no stage", async () => {
  await page.evaluate((t) => window.playTour(t), tour([step("ok", anchor("[data-a2ui-field='/form/name']")), step("gone", anchor("[data-a2ui-field='/form/nope']"))]));
  await settle();
  expect(await page.getAttribute("[data-a2ui-tour-error]", "data-a2ui-tour-error"), "missing");
  expect(await page.getAttribute("[data-a2ui-tour-error]", "data-a2ui-tour-step"), "gone");
  expect(await page.evaluate(() => !!document.querySelector("svg.driver-overlay, .driver-popover")), false, "nothing drawn");
  expect(await page.isVisible("[data-a2ui-tour-error]"), true, "message visible");
});

await check("an ambiguous anchor stops the tour with its marker", async () => {
  await page.evaluate((t) => window.playTour(t), tour([step("two", anchor("[data-a2ui-action='archive']"))]));
  expect(await page.getAttribute("[data-a2ui-tour-error]", "data-a2ui-tour-error"), "ambiguous");
});

await check("a locator that says the document, for an element in a shadow root, is missing", async () => {
  await page.evaluate((t) => window.playTour(t), tour([step("shadowed", anchor("[data-a2ui-field='/form/name']", {shadow: false}))]));
  expect(await page.getAttribute("[data-a2ui-tour-error]", "data-a2ui-tour-error"), "missing");
});

await check("no console errors", async () => expect(consoleErrors, []));

await browser.close();
server.close();
console.log([...results, ...failures].join("\n"));
process.exit(failures.length ? 1 : 0);
