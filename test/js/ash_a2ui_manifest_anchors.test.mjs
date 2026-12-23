// The anchors AshA2ui.Manifest (format 3) names: form and prompt inputs carry
// data-a2ui-field (the path they bind), a wizard step's page and its Next and
// Back buttons carry data-a2ui-step, the task panel's buttons carry the event
// they send in data-a2ui-action, and the admin grid's inline primary action
// and action bar submit carry theirs. The browser probe
// (priv/js/probe/manifest_probe.mjs) checks them against recorded surfaces.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {ASH_A2UI_CATALOG_ID, feedback} from "../../priv/js/ash_a2ui_protocol.js";

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deepAll(root, selector, out = []) {
  out.push(...root.querySelectorAll(selector));
  for (const node of root.querySelectorAll("*")) if (node.shadowRoot) deepAll(node.shadowRoot, selector, out);
  return out;
}

const attributeOf = (root, selector, attribute) => deepAll(root, selector).map((el) => el.getAttribute(attribute));

const ashAction = (name, context = {}) => ({
  functionCall: {
    "@call": "ashAction",
    catalogId: ASH_A2UI_CATALOG_ID,
    args: {name, sourceComponentId: name, context},
  },
});

async function mount(catalogId, components, dataModel) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId,
        components,
        dataModel: {ui: {feedback: feedback()}, ...dataModel},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element};
}

const text = (id, value) => ({id, component: "Text", text: value});

const wizard = [
  {id: "root", component: "Column", children: ["create_button", "form_step_who", "form_wizard_next_button", "form_wizard_back_button", "submit_button"]},
  {id: "create_button", component: "Button", child: "create_text", action: ashAction("start_create")},
  text("create_text", "Create"),
  {id: "form_step_who", component: "Column", children: ["form_input_name", "form_input_pinned", "form_input_kind"]},
  {id: "form_input_name", component: "TextField", label: "Name", value: {"@path": "/form/name"}},
  {id: "form_input_pinned", component: "CheckBox", label: "Pinned", value: {"@path": "/form/pinned"}},
  {
    id: "form_input_kind",
    component: "ChoicePicker",
    label: "Kind",
    options: [{value: "idea", label: "Idea"}],
    value: {"@path": "/form/kind"},
  },
  {
    id: "form_wizard_next_button",
    component: "Button",
    child: "next_text",
    action: ashAction("wizard_next", {index: {"@path": "/ui/wizard/index"}}),
  },
  text("next_text", "Next"),
  {
    id: "form_wizard_back_button",
    component: "Button",
    child: "back_text",
    action: ashAction("wizard_back", {index: {"@path": "/ui/wizard/index"}}),
  },
  text("back_text", "Back"),
  {id: "submit_button", component: "Button", child: "submit_text", action: ashAction("submit_form")},
  text("submit_text", "Save"),
];

const wizardModel = {
  form: {name: "", pinned: false, kind: ["idea"]},
  ui: {feedback: feedback(), wizard: {index: 0, steps: [{name: "who"}, {name: "what"}]}},
};

test("basic: inputs carry the path they bind, steps and the panel's buttons their anchors", async () => {
  const {hook, element} = await mount(mergedCatalog.id, wizard, wizardModel);

  assert.deepEqual(attributeOf(element, "[data-a2ui-field]", "data-a2ui-field").sort(), [
    "/form/kind",
    "/form/name",
    "/form/pinned",
  ]);
  assert.deepEqual(attributeOf(element, "[data-a2ui-step]", "data-a2ui-step").sort(), [
    "who",
    "who.back",
    "who.next",
  ]);
  assert.deepEqual(attributeOf(element, "[data-a2ui-action]", "data-a2ui-action").sort(), [
    "start_create",
    "submit_form",
  ]);

  // Next and Back name the step they leave, as the current step changes.
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/wizard/index", value: 1}},
  ]);
  await settle();
  assert.deepEqual(attributeOf(element, "[data-a2ui-step$='.next'], [data-a2ui-step$='.back']", "data-a2ui-step").sort(), [
    "what.back",
    "what.next",
  ]);
});

test("a step is named as it was declared, whatever its page's id is written as", async () => {
  // `who?`, as AshA2ui.ComponentId writes it.
  const id = "form_step_who_x3F_";
  const predicate = wizard.map((component) =>
    component.id === "form_step_who"
      ? {...component, id}
      : component.id === "root"
        ? {...component, children: component.children.map((child) => (child === "form_step_who" ? id : child))}
        : component,
  );
  const model = {...wizardModel, ui: {feedback: feedback(), wizard: {index: 0, steps: [{name: "who?"}]}}};
  const {element} = await mount(mergedCatalog.id, predicate, model);
  assert.deepEqual(attributeOf(element, "[data-a2ui-step]", "data-a2ui-step").sort(), ["who?", "who?.back", "who?.next"]);
});

test("admin: inputs, the grid's primary action and the action bar's submit carry their anchors", async () => {
  const components = [
    {id: "root", component: "Column", children: ["grid", "form_input_title", "action_bar"]},
    {
      id: "grid",
      component: "dataGrid",
      columns: [{label: "Title", path: "title"}],
      rows: {"@path": "/records"},
      rowId: "id",
      rowClick: {action: "view_record", context: {recordId: {"@path": "id"}}, inline: true, label: "View"},
    },
    {id: "form_input_title", component: "TextField", label: "Title", value: {"@path": "/form/title"}},
    {
      id: "action_bar",
      component: "actionBar",
      primaryLabel: "Save",
      action: ashAction("submit_form"),
    },
  ];
  const {element} = await mount(admin.id, components, {
    records: [{id: "r1", title: "One"}],
    form: {title: ""},
  });

  assert.deepEqual(attributeOf(element, "[data-a2ui-field]", "data-a2ui-field"), ["/form/title"]);
  const primary = deepAll(element, "[data-a2ui-primary-action]");
  assert.ok(primary.length >= 1, "the inline primary action is marked");
  assert.deepEqual([...new Set(primary.map((el) => el.getAttribute("data-a2ui-primary-action")))], ["view_record"]);
  assert.ok(primary.every((el) => el.closest("[data-a2ui-row-id]")?.getAttribute("data-a2ui-row-id") === "r1"));
  assert.ok(deepAll(element, "[data-a2ui-action='submit_form'] button").length === 1, "the action bar's primary button");
});

test("basic and admin: a query's Apply button carries the query path it applies, no other button does", async () => {
  for (const catalogId of [mergedCatalog.id, admin.id]) {
    const components = [
      {id: "root", component: "Column", children: ["query_search_input", "query_apply_button", "query_next_button"]},
      {id: "query_search_input", component: "TextField", label: "Search", value: {"@path": "/query/search"}},
      {
        id: "query_apply_button",
        component: "Button",
        child: "apply_text",
        action: ashAction("query", {page: 1, query: {"@path": "/query"}}),
      },
      text("apply_text", "Apply"),
      {
        id: "query_next_button",
        component: "Button",
        child: "next_text",
        action: ashAction("query", {pageDelta: 1, query: {"@path": "/query"}}),
      },
      text("next_text", "Next"),
    ];
    const {element} = await mount(catalogId, components, {query: {search: "", page: 1}});

    assert.deepEqual(attributeOf(element, "[data-a2ui-apply]", "data-a2ui-apply"), ["/query"], catalogId);
    assert.ok(deepAll(element, '[data-a2ui-apply="/query"]')[0].textContent.includes("Apply"), catalogId);
  }
});

// The manifest's `anchors` the admin catalog draws: a sortable header's
// button carries data-a2ui-sort, the pager its component id and its turn
// controls data-a2ui-page, and a "+N more" tag that lists its values
// data-a2ui-reveal, revealing data-a2ui-revealed on a click.
test("admin: sort headers, the pager and a revealing +N more tag carry their anchors", async () => {
  const components = [
    {id: "root", component: "Column", children: ["data_grid", "pagination"]},
    {
      id: "data_grid",
      component: "dataGrid",
      columns: [
        {label: "Title", path: "title", sortable: true},
        {
          label: "Site",
          path: "site",
          more: {path: "site_count", textPath: "_more_text_site", valuesPath: "_more_values_site"},
        },
        {label: "Tag", path: "tag", more: {path: "tag_count"}},
      ],
      rows: {"@path": "/records"},
      rowId: "id",
      sort: {path: "/query/sort", action: {name: "query", context: {}}},
    },
    {
      id: "pagination",
      component: "pagination",
      page: {"@path": "/query/page"},
      pageSize: {"@path": "/query/pageSize"},
      total: {"@path": "/query/totalCount"},
      hasNext: {"@path": "/query/hasMore"},
      visible: {"@path": "/query/paginationVisible"},
      previousVisible: {"@path": "/query/previousVisible"},
      nextVisible: {"@path": "/query/nextVisible"},
      previousAction: {name: "query", context: {pageDelta: -1}},
      nextAction: {name: "query", context: {pageDelta: 1}},
    },
  ];
  const {element} = await mount(admin.id, components, {
    records: [
      {
        id: "r1",
        title: "One",
        site: "North",
        site_count: 3,
        _more_text_site: "+2 more",
        _more_values_site: ["North", "East", "West"],
        tag: "a",
        tag_count: 2,
      },
    ],
    query: {
      page: 2,
      pageSize: 1,
      totalCount: 3,
      hasMore: true,
      paginationVisible: true,
      previousVisible: true,
      nextVisible: true,
      sort: null,
    },
  });

  assert.deepEqual(attributeOf(element, "[data-a2ui-sort]", "data-a2ui-sort"), ["title"]);
  assert.equal(deepAll(element, '[data-a2ui-id="data_grid"]').length, 1, "the grid names its component");
  assert.equal(deepAll(element, '[data-a2ui-pager="pagination"]').length, 1, "the pager names its component");
  assert.deepEqual(attributeOf(element, "[data-a2ui-page]", "data-a2ui-page"), ["previous", "next"]);
  assert.ok(deepAll(element, '[data-a2ui-page="next"] button').length === 1, "the turn control wraps the button");

  // Only the tag that lists its values reveals them; the plain tag is a tag.
  const tags = deepAll(element, "[data-a2ui-reveal]");
  assert.ok(tags.length >= 1);
  assert.deepEqual([...new Set(tags.map((el) => el.getAttribute("data-a2ui-reveal")))], ["site"]);
  assert.equal(deepAll(element, "[data-a2ui-revealed]").length, 0, "nothing is revealed before a click");
  assert.equal(tags[0].getAttribute("aria-expanded"), "false");

  tags[0].click();
  await settle();

  const lists = deepAll(element, '[data-a2ui-revealed="site"]');
  assert.ok(lists.length >= 1, "the click reveals the list");
  assert.deepEqual(
    [...lists[0].querySelectorAll("li")].map((li) => li.textContent.trim()),
    ["North", "East", "West"],
  );
  assert.equal(deepAll(element, "[data-a2ui-reveal]")[0].getAttribute("aria-expanded"), "true");

  deepAll(element, "[data-a2ui-reveal]")[0].click();
  await settle();
  assert.equal(deepAll(element, "[data-a2ui-revealed]").length, 0, "a second click hides it");
});
