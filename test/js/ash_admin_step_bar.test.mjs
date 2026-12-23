// Admin catalog 3.37: a step bar pinned to the bottom of the page, and a
// dataGrid whose rows are selected one at a time (selectRow). The bar draws
// previous at the start, then the secondary ways on, the separator and the
// primary ones; a way on with a selection waits, disabled, for the row
// selected in its table, then reads its address from that row or sends its
// envelope with the row's id.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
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

const SELECTED = "/ui/selected/table";

const bar = {
  id: "step_bar",
  component: "stepBar",
  label: "Step actions",
  previous: {label: "Previous: Choose a template", href: "/records/new", live: "navigate"},
  separator: "or",
  actions: [
    {name: "blank", label: "Start blank", variant: "secondary", href: "/records/new/details", pagePath: "/page/blank"},
    {name: "open", label: "Open selected", variant: "primary", selection: SELECTED, hrefPath: "_step_open"},
    {
      name: "close",
      label: "Close selected",
      variant: "primary",
      selection: SELECTED,
      action: {
        label: "Close selected",
        action: "invoke",
        context: {action: "close", recordId: {"@path": `${SELECTED}/id`}, component: "table"},
      },
    },
  ],
};

const grid = {
  id: "data_grid",
  component: "dataGrid",
  columns: [{label: "Name", path: "name"}],
  rows: {"@path": "/records"},
  rowId: "id",
  label: "Records",
  rowActions: [],
  selectRow: {path: SELECTED, label: "Select", selectedLabel: "Selected"},
};

async function mount({page = {}, step = bar} = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "step",
        catalogId: admin.id,
        components: [
          {id: "root", component: "entityPage", title: "Choose a record", children: ["data_grid", "step_bar"]},
          grid,
          step,
        ],
        dataModel: {
          records: [
            {id: "r1", name: "Harbour lease", _step_open: "/files/1"},
            {id: "r2", name: "Dock lease", _step_open: "/files/2"},
          ],
          page,
          ui: {selected: {table: null}},
        },
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("step");
  await settle();
  const barElement = deep(surface, "ash-admin-step-bar");
  const gridElement = deep(surface, "ash-admin-data-grid");
  assert.ok(barElement, "the step bar renders");
  assert.ok(gridElement, "the grid renders");
  return {hook, bar: barElement, grid: gridElement, surface: hook.processor.getSurface("step")};
}

const text = (node) => node.textContent.replace(/\s+/g, " ").trim();
const action = (root, name) => root.querySelector(`[data-a2ui-step-action="${name}"]`);

test("previous at the start; the secondary, the separator, then the primary ones at the end", async () => {
  const {bar: element} = await mount();
  const root = element.renderRoot;
  const group = root.querySelector("[data-a2ui-step-bar]");
  assert.equal(group.getAttribute("role"), "group");
  assert.equal(group.getAttribute("aria-label"), "Step actions");

  const previous = root.querySelector("[data-a2ui-step-previous] a");
  assert.equal(previous.getAttribute("href"), "/records/new");
  assert.equal(previous.getAttribute(LIVE_LINK_ATTRIBUTE), "navigate");
  assert.equal(text(previous), "‹ Previous: Choose a template");

  const order = [...root.querySelector(".bar-end").children].map(
    (node) => node.getAttribute("data-a2ui-step-action") || (node.hasAttribute("data-a2ui-step-separator") ? "|" : "?"),
  );
  assert.deepEqual(order, ["blank", "|", "open", "close"]);
  assert.equal(text(root.querySelector("[data-a2ui-step-separator]")), "or");
  assert.equal(text(action(root, "blank")), "Start blank ›");
});

test("a navigation reads its address from the host page's values when set", async () => {
  const {bar: element} = await mount({page: {blank: "/records/new/details?from=list"}});
  assert.equal(action(element.renderRoot, "blank").querySelector("a").getAttribute("href"), "/records/new/details?from=list");
});

test("the ways on that need a selection wait, disabled, until a row is selected", async () => {
  const {bar: element} = await mount();
  const root = element.renderRoot;
  const open = action(root, "open").querySelector("a");
  assert.equal(open.getAttribute("aria-disabled"), "true");
  assert.equal(open.hasAttribute("href"), false);
  assert.equal(action(root, "close").querySelector("button").disabled, true);
  assert.equal(action(root, "blank").querySelector("a").hasAttribute("aria-disabled"), false);
});

test("selecting a row marks it, writes it whole, and enables the ways on", async () => {
  const {bar: element, grid: gridElement, surface} = await mount();
  const rows = () => [...gridElement.renderRoot.querySelectorAll("tbody tr")];
  assert.deepEqual(rows().map((row) => row.getAttribute("aria-selected")), ["false", "false"]);

  rows()[1].querySelector("[data-a2ui-select-row] button").click();
  await settle();

  assert.deepEqual(surface.dataModel.get(SELECTED), {id: "r2", name: "Dock lease", _step_open: "/files/2"});
  assert.deepEqual(rows().map((row) => row.getAttribute("aria-selected")), ["false", "true"]);
  assert.ok(rows()[1].classList.contains("is-selected"));
  assert.equal(text(rows()[1].querySelector("[data-a2ui-select-row]")), "Selected");
  assert.equal(text(rows()[0].querySelector("[data-a2ui-select-row]")), "Select");

  const open = action(element.renderRoot, "open").querySelector("a");
  assert.equal(open.getAttribute("href"), "/files/2");
  assert.equal(open.hasAttribute("aria-disabled"), false);
  assert.equal(action(element.renderRoot, "close").querySelector("button").disabled, false);
});

test("one row at a time: the row itself selects, choosing it again clears", async () => {
  const {grid: gridElement, surface} = await mount();
  const rows = () => [...gridElement.renderRoot.querySelectorAll("tbody tr")];

  rows()[0].click();
  await settle();
  assert.equal(surface.dataModel.get(SELECTED).id, "r1");

  rows()[1].click();
  await settle();
  assert.equal(surface.dataModel.get(SELECTED).id, "r2");
  assert.deepEqual(rows().map((row) => row.getAttribute("aria-selected")), ["false", "true"]);

  rows()[1].querySelector("[data-a2ui-select-row] button").click();
  await settle();
  // Cleared: writing null removes the value.
  assert.equal(surface.dataModel.get(SELECTED) ?? null, null);
  assert.deepEqual(rows().map((row) => row.getAttribute("aria-selected")), ["false", "false"]);
});

test("an action sends its envelope with the selected row's id", async () => {
  const {hook, bar: element, grid: gridElement} = await mount();
  gridElement.renderRoot.querySelectorAll("tbody tr")[0].click();
  await settle();

  action(element.renderRoot, "close").querySelector("button").click();
  await settle();

  const call = sent(hook)
    .map((message) => message.callAgentFunction?.callFunction?.args)
    .find((args) => args?.name === "invoke");
  assert.ok(call, "invoke was sent");
  assert.deepEqual(call.context, {action: "close", recordId: "r1", component: "table"});
});

test("no separator without both kinds; an override reads barModel()", async () => {
  const step = {...bar, actions: bar.actions.filter((entry) => entry.variant === "primary")};
  const {bar: element} = await mount({step});
  assert.equal(element.renderRoot.querySelector("[data-a2ui-step-separator]"), null);

  const model = element.barModel();
  assert.equal(model.separator, null);
  assert.deepEqual(model.previous, {label: "Previous: Choose a template", href: "/records/new", live: "navigate"});
  assert.deepEqual(
    model.primary.map(({name, enabled, href}) => ({name, enabled, href})),
    [
      {name: "open", enabled: false, href: null},
      {name: "close", enabled: false, href: null},
    ],
  );
});

// 3.44: an action's emphasis follows the selection (whenSelected), and a
// waiting action can stay out of the bar (untilSelected: "hidden").
const following = {
  ...bar,
  previous: undefined,
  actions: [
    {
      name: "blank",
      label: "Start blank",
      variant: "primary",
      href: "/records/new/details",
      whenSelected: {selection: SELECTED, variant: "secondary"},
    },
    {name: "open", label: "Proceed with selected", variant: "primary", selection: SELECTED, hrefPath: "_step_open", untilSelected: "hidden"},
  ],
};

const drawn = (root) =>
  [...root.querySelector(".bar-end").children].map((node) =>
    node.hasAttribute("data-a2ui-step-separator")
      ? "|"
      : `${node.getAttribute("data-a2ui-step-action")}:${node.getAttribute("data-variant")}`,
  );

test("nothing selected: the following action is primary, the hidden one and the separator are out", async () => {
  const {bar: element} = await mount({step: following});
  assert.deepEqual(drawn(element.renderRoot), ["blank:primary"]);
  assert.ok(action(element.renderRoot, "blank").querySelector("a.am-btn-primary"));

  const model = element.barModel();
  assert.equal(model.separator, null);
  assert.deepEqual(model.secondary, []);
  assert.deepEqual(model.primary.map(({name}) => name), ["blank"]);
});

test("a row selected: it steps back to secondary, then the separator and the shown action", async () => {
  const {bar: element, grid: gridElement} = await mount({step: following});
  gridElement.renderRoot.querySelectorAll("tbody tr")[1].click();
  await settle();

  const root = element.renderRoot;
  assert.deepEqual(drawn(root), ["blank:secondary", "|", "open:primary"]);
  assert.equal(action(root, "blank").querySelector("a.am-btn-primary"), null);
  assert.equal(action(root, "open").querySelector("a").getAttribute("href"), "/files/2");

  // Cleared again: back to the first shape.
  gridElement.renderRoot.querySelectorAll("tbody tr")[1].click();
  await settle();
  assert.deepEqual(drawn(root), ["blank:primary"]);
});
