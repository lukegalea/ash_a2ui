// Admin catalog 3.32: the entityPage description, one line under the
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

async function mount({description = bound, header = null, page = {group: "Harbour"}} = {}) {
  const root = {
    id: "root",
    component: "entityPage",
    title: "New record",
    children: ["note"],
    eyebrow: {"@path": "/flow/eyebrow"},
  };
  if (description !== null) root.description = description;
  if (header) root.header = header;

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
