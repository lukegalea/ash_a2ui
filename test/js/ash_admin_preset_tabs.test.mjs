// Admin catalog 3.90: the presetTabs element. What it draws of the bound
// preset and counts, the keys of tabs, and what a chosen tab sends. How it
// looks is in storybook/stories/components/preset_tabs.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent as sentMessages} from "./harness.mjs";
import {chosenPreset, nextTab, presetCount} from "../../priv/js/ash_admin_preset_tabs.js";
import {ASH_A2UI_CATALOG_ID} from "../../priv/js/ash_a2ui_protocol.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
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

const OPTIONS = [
  {label: "Open", value: "open"},
  {label: "Mine", value: "mine"},
  {label: "Closed", value: "closed"},
];

const ACTION = {name: "query", context: {query: {"@path": "/query"}, component: "table", page: 1}};

async function mount(query, props = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["tabs"]},
          {
            id: "tabs",
            component: "presetTabs",
            label: "View",
            options: OPTIONS,
            value: {"@path": "/query/preset"},
            counts: {"@path": "/query/presetCounts"},
            action: ACTION,
            ...props,
          },
        ],
        dataModel: {query: structuredClone(query)},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const tabs = deep(element, "ash-admin-preset-tabs");
  const sent = [];
  tabs.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push(functionCall.args);
    return Promise.resolve();
  };
  return {hook, tabs, root: tabs.renderRoot, sent, surface: element.surface};
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
const tabsOf = (root) => [...root.querySelectorAll('[role="tab"]')];
const QUERY = {preset: "open", search: "leak", page: 3, presetCounts: {open: 12, mine: 3, closed: 40}};

test("the helpers read what is bound, and nothing else", () => {
  assert.equal(chosenPreset("open"), "open");
  assert.equal(chosenPreset(["mine"]), "mine");
  for (const value of [undefined, null, 3, [], {}]) assert.equal(chosenPreset(value), "");

  assert.equal(presetCount({open: 0}, "open"), 0);
  for (const counts of [undefined, null, [], {open: "3"}, {open: -1}, {open: 1.5}]) {
    assert.equal(presetCount(counts, "open"), null, JSON.stringify(counts));
  }
  assert.equal(presetCount({"": 4}, ""), null);

  assert.deepEqual(
    ["ArrowRight", "ArrowLeft", "Home", "End", "ArrowDown", "ArrowUp", "a"].map((key) => nextTab(key, 0, 3)),
    [1, 2, 0, 2, 1, 2, null],
  );
  assert.equal(nextTab("ArrowRight", 2, 3), 0);
});

test("a tablist with one tab for each preset, its count, the chosen one selected", async () => {
  const {root} = await mount(QUERY);
  const list = root.querySelector('[role="tablist"]');
  assert.equal(list.getAttribute("aria-label"), "View");
  assert.equal(list.getAttribute("data-a2ui-preset-tabs"), "tabs");
  const tabs = tabsOf(root);
  assert.deepEqual(tabs.map(words), ["Open 12", "Mine 3", "Closed 40"]);
  assert.deepEqual(
    tabs.map((tab) => tab.getAttribute("aria-selected")),
    ["true", "false", "false"],
  );
  assert.deepEqual(
    tabs.map((tab) => tab.getAttribute("tabindex")),
    ["0", "-1", "-1"],
  );
  assert.deepEqual(
    tabs.map((tab) => tab.getAttribute("data-a2ui-preset")),
    ["open", "mine", "closed"],
  );
});

test("a preset without a count has none, and All is chosen when nothing is", async () => {
  const {root} = await mount(
    {preset: "", presetCounts: {open: 2}},
    {options: [{label: "All", value: ""}, ...OPTIONS.slice(0, 2)]},
  );
  const tabs = tabsOf(root);
  assert.deepEqual(tabs.map(words), ["All", "Open 2", "Mine"]);
  assert.equal(tabs[0].getAttribute("aria-selected"), "true");

  const {root: nothingChosen} = await mount({presetCounts: {}}, {counts: undefined});
  assert.deepEqual(tabsOf(nothingChosen).map(words), ["Open", "Mine", "Closed"]);
  assert.deepEqual(
    tabsOf(nothingChosen).map((tab) => tab.getAttribute("tabindex")),
    ["0", "-1", "-1"],
    "one tab is in the tab order",
  );
});

test("the arrows, Home and End move the focus and choose nothing", async () => {
  const {root, sent} = await mount(QUERY);
  const tabs = tabsOf(root);
  const press = (key) => {
    root.activeElement.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true, composed: true}));
  };
  tabs[0].focus();
  press("ArrowRight");
  assert.equal(root.activeElement, tabs[1]);
  press("End");
  assert.equal(root.activeElement, tabs[2]);
  press("ArrowRight");
  assert.equal(root.activeElement, tabs[0]);
  press("ArrowLeft");
  assert.equal(root.activeElement, tabs[2]);
  press("Home");
  assert.equal(root.activeElement, tabs[0]);
  await settle();
  assert.deepEqual(sent, []);
});

test("a chosen tab is written to the preset and sends the query with it at page 1", async () => {
  const {root, sent, surface} = await mount(QUERY);
  tabsOf(root)[2].click();
  await settle();

  assert.equal(surface.dataModel.get("/query/preset"), "closed");
  assert.equal(sent.length, 1);
  assert.equal(sent[0].name, "query");
  assert.equal(sent[0].context.component, "table");
  assert.equal(sent[0].context.page, 1);
  assert.equal(sent[0].context.query.preset, "closed");
  assert.equal(sent[0].context.query.search, "leak");
  assert.equal(sent[0].context.query.page, 1);
  assert.equal(tabsOf(root)[2].getAttribute("aria-selected"), "true");
});

test("the tab that is chosen sends nothing", async () => {
  const {root, sent} = await mount(QUERY);
  tabsOf(root)[0].click();
  await settle();
  assert.deepEqual(sent, []);
});

// A query that applies on change: the encoder sends the tabs without an
// action, and the hidden Apply button (the merged catalog's Button) applies
// the preset when it changes. A chosen tab is one query, not two.
test("on a query that applies on change, a chosen tab sends one query, by the Apply button", async () => {
  const apply = {
    functionCall: {
      "@call": "ashAction",
      catalogId: ASH_A2UI_CATALOG_ID,
      args: {
        name: "query",
        sourceComponentId: "query_apply_button",
        context: {query: {"@path": "/query"}, component: "table", page: 1},
      },
    },
  };
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["tabs", "query_apply_button"]},
          {id: "tabs", component: "presetTabs", label: "View", options: OPTIONS, value: {"@path": "/query/preset"}},
          {id: "query_apply_button", component: "Button", child: "query_apply_text", action: apply},
          {id: "query_apply_text", component: "Text", text: "Apply"},
        ],
        dataModel: {query: {...structuredClone(QUERY), autoApply: {debounceMs: 0}}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();

  const tabs = deep(element, "ash-admin-preset-tabs");
  tabsOf(tabs.renderRoot)[2].click();
  await new Promise((resolve) => setTimeout(resolve, 20));
  await settle();

  const queries = sentMessages(hook)
    .map((message) => message.callAgentFunction?.callFunction)
    .filter((call) => call?.["@call"] === "ashAction" && call.args?.name === "query");

  assert.equal(queries.length, 1, "one query");
  assert.equal(queries[0].args.context.query.preset, "closed");
  assert.equal(queries[0].args.context.page, 1);
  assert.equal(element.surface.dataModel.get("/query/preset"), "closed");
});
