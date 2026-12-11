// Admin catalog 3.29: a flow of pages framed by the entityPage. topBar
// {progress, back?} draws a bar above the header, the back link first (its
// address read from the host page's values when it names one) and the
// flowProgress component centred; eyebrow, bound to /flow/eyebrow, draws
// "Step N of M" over the title, on the plain heading and on a declared
// header alike. An override reads the same through topBarModel() and
// headerModel().

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {LIVE_LINK_ATTRIBUTE} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deep(root, selector) {
  const found = root.querySelector(selector);
  if (found) return found;
  for (const node of root.querySelectorAll("*")) {
    const inner = node.shadowRoot && deep(node.shadowRoot, selector);
    if (inner) return inner;
  }
  return null;
}

const steps = [
  {name: "template", label: "Choose a template", state: "done", stateLabel: "Done", number: 1},
  {name: "source", label: "Choose a source", state: "skipped", stateLabel: "Skipped"},
  {name: "details", label: "Check details", state: "current", stateLabel: "Current step", number: 2},
];

const back = {label: "Back to records", href: "/records", pagePath: "/page/back", live: "navigate"};

async function mount({topBar = {progress: "flow_progress", back}, page = {}, header = null} = {}) {
  const root = {
    id: "root",
    component: "entityPage",
    title: "New record",
    children: ["note"],
    eyebrow: {"@path": "/flow/eyebrow"},
  };
  if (topBar) root.topBar = topBar;
  if (header) root.header = header;

  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "flow",
        catalogId: admin.id,
        components: [
          root,
          {id: "flow_progress", component: "flowProgress", label: "Steps", steps: {"@path": "/flow/steps"}},
          {id: "note", component: "Text", text: "Body"},
        ],
        dataModel: {
          flow: {steps, eyebrow: "Step 2 of 2"},
          page,
          detail: {record: {name: "Harbour lease"}},
        },
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("flow");
  await settle();
  const element = deep(surface, "ash-admin-entity-page");
  assert.ok(element, "the entity page renders");
  return {hook, element, root: element.renderRoot};
}

const text = (node) => node.textContent.replace(/\s+/g, " ").trim();

test("the top bar draws the back link first and the flow progress in it", async () => {
  const {root} = await mount();
  const bar = root.querySelector("[data-a2ui-top-bar]");
  assert.ok(bar, "the top bar is drawn");

  const link = bar.querySelector("a[data-a2ui-back]");
  assert.equal(link.getAttribute("href"), "/records");
  assert.equal(link.getAttribute(LIVE_LINK_ATTRIBUTE), "navigate");
  assert.equal(text(link), "← Back to records");
  assert.equal(link.querySelector("[aria-hidden='true']").textContent.trim(), "←");

  const progress = bar.querySelector("ash-admin-flow-progress");
  assert.ok(progress, "the flow progress sits in the top bar");
  assert.equal(progress.renderRoot.querySelector("nav").getAttribute("aria-label"), "Steps");

  // The bar comes before the heading.
  const order = [...root.children].map((node) => node.tagName.toLowerCase());
  assert.ok(order.indexOf("div") < order.indexOf("header"), order.join(","));
});

test("the back link reads its address from the host page's values when set", async () => {
  const {root, hook} = await mount({page: {back: "/records?q=lease"}});
  assert.equal(root.querySelector("a[data-a2ui-back]").getAttribute("href"), "/records?q=lease");

  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "flow", path: "/page", value: {back: "/records?q=harbour"}}},
  ]);
  await settle();
  assert.equal(root.querySelector("a[data-a2ui-back]").getAttribute("href"), "/records?q=harbour");
});

test("a top bar without a back link draws only the progress", async () => {
  const {root} = await mount({topBar: {progress: "flow_progress"}});
  assert.equal(root.querySelector("a[data-a2ui-back]"), null);
  assert.ok(root.querySelector("[data-a2ui-top-bar] ash-admin-flow-progress"));
});

test("no top bar, no bar", async () => {
  const {root} = await mount({topBar: null});
  assert.equal(root.querySelector("[data-a2ui-top-bar]"), null);
});

test("the eyebrow sits over the plain heading and follows /flow/eyebrow", async () => {
  const {root, hook} = await mount();
  const heading = root.querySelector("header.page-header");
  const eyebrow = heading.querySelector("[data-a2ui-eyebrow]");
  assert.equal(text(eyebrow), "Step 2 of 2");
  assert.equal(eyebrow.nextElementSibling.tagName.toLowerCase(), "h1");

  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "flow", path: "/flow/eyebrow", value: "Step 2 of 3"}},
  ]);
  await settle();
  assert.equal(text(root.querySelector("[data-a2ui-eyebrow]")), "Step 2 of 3");
});

test("an empty eyebrow draws nothing", async () => {
  const {root, hook} = await mount();
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "flow", path: "/flow/eyebrow", value: ""}},
  ]);
  await settle();
  assert.equal(root.querySelector("[data-a2ui-eyebrow]"), null);
});

test("the eyebrow sits over a declared header's title", async () => {
  const {root, element} = await mount({
    header: {context: "record", path: "/detail/record", title: "name", breadcrumbLabel: "Breadcrumb", breadcrumb: []},
  });
  const header = root.querySelector("[data-a2ui-page-header]");
  const eyebrow = header.querySelector("[data-a2ui-eyebrow]");
  assert.equal(text(eyebrow), "Step 2 of 2");
  assert.equal(eyebrow.nextElementSibling.textContent, "Harbour lease");
  assert.equal(element.headerModel().eyebrow, "Step 2 of 2");
});

test("an override reads the top bar from topBarModel()", async () => {
  const {element} = await mount({page: {back: "/records?q=lease"}});
  assert.deepEqual(element.topBarModel(), {
    progress: {id: "flow_progress", basePath: null},
    back: {label: "Back to records", href: "/records?q=lease", live: "navigate"},
  });
  assert.equal(element.controller.props.eyebrow, "Step 2 of 2");
});
