// Admin catalog 3.34: the entityPage description, one line under the
// title, under the eyebrow when there is one, on the plain heading and on
// a declared header alike. A formatString description follows the values
// it reads. An override reads it from headerModel().description.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";

const BASIC = "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json";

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

const bound = {
  "@call": "formatString",
  catalogId: BASIC,
  args: {value: "Records of ${/detail/record/owner} in ${/page/group}."},
};

async function mount({description = bound, header = null, page = {group: "Harbour"}, extra = {}} = {}) {
  const root = {
    id: "root",
    component: "entityPage",
    title: "New record",
    children: ["note"],
    eyebrow: {"@path": "/flow/eyebrow"},
  };
  if (description !== null) root.description = description;
  if (header) root.header = header;
  Object.assign(root, extra);

  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "described",
        catalogId: admin.id,
        components: [root, {id: "note", component: "Text", text: "Body"}],
        dataModel: {
          flow: {eyebrow: "Step 2 of 3"},
          page,
          detail: {record: {name: "Harbour lease", owner: "Ana"}},
        },
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("described");
  await settle();
  const element = deep(surface, "ash-admin-entity-page");
  assert.ok(element, "the entity page renders");
  return {hook, element, root: element.renderRoot};
}

const text = (node) => node.textContent.replace(/\s+/g, " ").trim();

test("the description sits under the plain heading's title, filled from the data model", async () => {
  const {root} = await mount();
  const heading = root.querySelector("header.page-header");
  const line = heading.querySelector("[data-a2ui-description]");
  assert.equal(text(line), "Records of Ana in Harbour.");
  assert.equal(line.previousElementSibling.tagName.toLowerCase(), "h1");
  // Under the eyebrow: eyebrow, title, description.
  assert.deepEqual(
    [...heading.children].map((node) => node.tagName.toLowerCase()),
    ["p", "h1", "p"],
  );
});

test("a bound description follows the values it reads", async () => {
  const {root, hook} = await mount();
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "described", path: "/page", value: {group: "Docks"}}},
    {version: "1.0", updateDataModel: {surfaceId: "described", path: "/detail/record/owner", value: "Bo"}},
  ]);
  await settle();
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Records of Bo in Docks.");
});

test("a literal description is drawn as it is; none draws nothing", async () => {
  let {root} = await mount({description: "Only the records your team can open."});
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Only the records your team can open.");

  ({root} = await mount({description: null}));
  assert.equal(root.querySelector("[data-a2ui-description]"), null);

  ({root} = await mount({description: ""}));
  assert.equal(root.querySelector("[data-a2ui-description]"), null);
});

test("the description sits under a declared header's title", async () => {
  const {root, element} = await mount({
    header: {context: "record", path: "/detail/record", title: "name", breadcrumbLabel: "Breadcrumb", breadcrumb: []},
  });
  const header = root.querySelector("[data-a2ui-page-header]");
  const line = header.querySelector("[data-a2ui-description]");
  assert.equal(text(line), "Records of Ana in Harbour.");
  assert.equal(line.previousElementSibling.textContent, "Harbour lease");
  assert.equal(element.headerModel().description, "Records of Ana in Harbour.");
  assert.equal(element.headerModel().eyebrow, "Step 2 of 3");
});

// 3.45: a description per host page value (descriptionPagePath and
// descriptions), the declared one for a missing value or one without an
// entry, following the page value as the host writes it.
const byPage = {
  descriptionPagePath: "/page/start",
  descriptions: [
    {value: "blank", text: "Fill in the details yourself."},
    {value: "copy", text: {"@call": "formatString", catalogId: BASIC, args: {value: "Copied from ${/page/group}."}}},
  ],
};

test("the host page's value picks the description; none or an unknown one keeps the declared", async () => {
  let {root} = await mount({description: "Check the details.", extra: byPage, page: {start: "blank"}});
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Fill in the details yourself.");

  ({root} = await mount({description: "Check the details.", extra: byPage, page: {start: "copy", group: "Harbour"}}));
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Copied from Harbour.");

  ({root} = await mount({description: "Check the details.", extra: byPage, page: {}}));
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Check the details.");

  ({root} = await mount({description: "Check the details.", extra: byPage, page: {start: "toString"}}));
  assert.equal(text(root.querySelector("[data-a2ui-description]")), "Check the details.");
});

test("the picked description follows the page value, under a declared header too", async () => {
  const {root, hook, element} = await mount({
    description: "Check the details.",
    extra: byPage,
    page: {},
    header: {context: "record", path: "/detail/record", title: "name", breadcrumbLabel: "Breadcrumb", breadcrumb: []},
  });
  const line = () => text(root.querySelector("[data-a2ui-page-header] [data-a2ui-description]"));
  assert.equal(line(), "Check the details.");

  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "described", path: "/page", value: {start: "copy", group: "Docks"}}},
  ]);
  await settle();
  assert.equal(line(), "Copied from Docks.");
  assert.equal(element.headerModel().description, "Copied from Docks.");

  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "described", path: "/page/start", value: "blank"}}]);
  await settle();
  assert.equal(line(), "Fill in the details yourself.");
});

// Issue #5: a binding prop (`{"@path": ...}`) on an admin component renders
// its value, not "[object Object]". That is the symptom of the host's zod
// and web_core's zod disagreeing, which degraded every prop to a static
// value; `buildSchemas` now refuses that combination outright.
test("an entityPage title bound to a path renders the bound value, not [object Object]", async () => {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "bound-title",
        catalogId: admin.id,
        components: [
          {id: "root", component: "entityPage", title: {"@path": "/page/title"}, children: ["note"]},
          {id: "note", component: "Text", text: "Body"},
        ],
        dataModel: {page: {title: "Vendors"}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("bound-title");
  await settle();
  const element = deep(surface, "ash-admin-entity-page");
  assert.ok(element, "the entity page renders");
  const heading = element.renderRoot.querySelector("h1");
  assert.equal(text(heading), "Vendors");
  assert.ok(!text(element.renderRoot).includes("[object Object]"));
});
