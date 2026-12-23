// Admin catalog 3.59: an action's tone. Every button the catalog draws for an action with `tone: "danger"` is asked
// for with `destructive: true`, whatever its own tone, so a host that draws the buttons itself can draw it red. The
// tone opens no dialog. How the buttons look is checked in a browser (storybook/stories/surfaces/buttons.stories.js).

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";

const settle = async () => {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
};

function all(root, selector) {
  const found = [...root.querySelectorAll(selector)];
  for (const node of [root, ...root.querySelectorAll("*")]) if (node.shadowRoot) found.push(...all(node.shadowRoot, selector));
  return found;
}

const text = (node) => node.textContent.replace(/\s+/g, " ").trim();
const invoke = (label, action, tone) => ({
  label,
  action: "invoke",
  context: {action, recordId: {"@path": "id"}, component: "cases"},
  ...(tone ? {tone} : {}),
});
const field = (label, tone) => ({label, action: "field_action", context: {field: "name"}, ...(tone ? {tone} : {})});

const components = [
  {
    id: "root",
    component: "entityPage",
    title: "Case",
    header: {
      context: "case",
      path: "/detail/case",
      title: "title",
      breadcrumb: [],
      tags: [],
      meta: [],
      actions: [
        {name: "approve", label: "Approve", variant: "primary", action: {label: "Approve", action: "page_action", context: {}}},
        {name: "reject", label: "Reject", variant: "primary", tone: "danger", action: {label: "Reject", action: "page_action", context: {}}},
        {name: "leave", label: "Leave", variant: "quiet", tone: "danger", action: {label: "Leave", action: "page_action", context: {}}},
        {name: "stop", label: "Stop", variant: "secondary", tone: "danger", href: "stop_url"},
      ],
    },
    children: ["data_grid", "fact", "step_bar"],
  },
  {
    id: "data_grid",
    component: "dataGrid",
    label: "Cases",
    rows: {"@path": "/records"},
    rowId: "id",
    columns: [{label: "Name", path: "name", action: field("Erase", "danger")}],
    rowActions: [invoke("Assign", "assign"), invoke("Refuse", "refuse", "danger")],
  },
  {id: "fact", component: "fieldDisplay", label: "Name", value: "Harbour", action: field("Strike", "danger")},
  {
    id: "step_bar",
    component: "stepBar",
    label: "Step actions",
    actions: [
      {name: "quit", label: "Quit", variant: "secondary", tone: "danger", href: "/quit"},
      {name: "decline", label: "Decline", variant: "primary", tone: "danger", action: {label: "Decline", action: "invoke", context: {}}},
    ],
  },
];

async function mount() {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "tones",
        catalogId: admin.id,
        components,
        dataModel: {records: [{id: "r1", name: "Harbour lease"}], detail: {case: {id: "r1", title: "Harbour lease", stop_url: "/stop"}}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("tones");
  await settle();
  return {hook, surface};
}

const classesOf = (surface, label) =>
  new Set(all(surface, ".am-btn").filter((node) => text(node).startsWith(label)).map((node) => node.className));

test("each emphasis has a red form, on a button and on a link drawn as one", async () => {
  const {surface} = await mount();
  assert.deepEqual([...classesOf(surface, "Approve")], ["am-btn am-btn-primary"]);
  assert.deepEqual([...classesOf(surface, "Reject")], ["am-btn am-btn-destructive"]);
  assert.deepEqual([...classesOf(surface, "Leave")], ["am-btn am-btn-quiet am-btn-danger"]);
  assert.deepEqual([...classesOf(surface, "Stop")], ["am-btn am-btn-danger"]);
  assert.deepEqual([...classesOf(surface, "Quit")], ["am-btn am-btn-danger"]);
  assert.deepEqual([...classesOf(surface, "Decline")], ["am-btn am-btn-destructive"]);
  assert.deepEqual([...classesOf(surface, "Assign")], ["am-btn am-btn-quiet am-btn-sm"]);
  for (const label of ["Refuse", "Erase", "Strike"])
    for (const classes of classesOf(surface, label)) assert.match(classes, /am-btn-danger/, label);
});

test("a row action with a tone is sent on the click, with no dialog", async () => {
  const {hook, surface} = await mount();
  all(surface, '[data-a2ui-action="refuse"] button')[0].click();
  await settle();
  assert.equal(all(surface, "dialog[open]").length, 0);
  const calls = sent(hook).map((message) => message.callAgentFunction.callFunction.args);
  assert.deepEqual(calls.map(({name, context}) => [name, context.action]), [["invoke", "refuse"]]);
});

test("a host that draws the buttons is told which are red, beside their emphasis", async (t) => {
  const asked = new Map();
  globalThis.__testRenderActionButton = (opts) => void asked.set(opts.label, [opts.tone ?? "default", opts.destructive === true]);
  t.after(() => delete globalThis.__testRenderActionButton);
  await mount();
  const of = (label) => asked.get(label);
  assert.deepEqual(of("Approve"), ["primary", false]);
  assert.deepEqual(of("Reject"), ["primary", true]);
  assert.deepEqual(of("Leave"), ["quiet", true]);
  assert.deepEqual(of("Decline"), ["primary", true]);
  assert.deepEqual(of("Assign"), ["quiet", false]);
  for (const label of ["Refuse", "Erase", "Strike"]) assert.equal(of(label)?.[1], true, label);
});
