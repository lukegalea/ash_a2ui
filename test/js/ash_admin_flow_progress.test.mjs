// The admin catalog's flowProgress (3.23): a surface's place in a flow of
// pages, its steps bound at /flow/steps. The stock element draws a nav over
// an ordered list, the current step marked aria-current="step", each
// state in the server's words, a skipped step without a number; a change of
// /flow redraws it. A swap reads the same steps, resolved, from the
// controller's props.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";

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

const component = {
  id: "root",
  component: "flowProgress",
  label: "Steps",
  steps: {"@path": "/flow/steps"},
};

const steps = [
  {name: "template", label: "Choose a template", state: "done", stateLabel: "Done", number: 1},
  {name: "source", label: "Choose a source", state: "skipped", stateLabel: "Skipped"},
  {name: "details", label: "Check details", state: "current", stateLabel: "Current step", number: 2},
  {name: "send", label: "Send", state: "todo", stateLabel: "Not started", number: 3},
];

async function mount(flowSteps) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "flow",
        catalogId: admin.id,
        components: [component],
        dataModel: {flow: {steps: flowSteps}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("flow");
  await settle();
  const element = deep(surface, "ash-admin-flow-progress");
  assert.ok(element, "the flow progress renders");
  return {hook, element, root: element.renderRoot};
}

const text = (node) => node.textContent.replace(/\s+/g, " ").trim();

test("draws a named nav over an ordered list, one item per step", async () => {
  const {root} = await mount(steps);
  const nav = root.querySelector("nav");
  assert.equal(nav.getAttribute("aria-label"), "Steps");

  const items = [...nav.querySelectorAll("ol > li")];
  assert.deepEqual(
    items.map((li) => li.dataset.state),
    ["done", "skipped", "current", "todo"],
  );
  assert.deepEqual(
    items.map((li) => li.dataset.step),
    ["template", "source", "details", "send"],
  );
});

test("marks the current step and says every state in the server's words", async () => {
  const {root} = await mount(steps);
  const items = [...root.querySelectorAll("li")];

  assert.deepEqual(
    items.map((li) => li.getAttribute("aria-current")),
    [null, null, "step", null],
  );
  assert.deepEqual(items.map(text), [
    "1 Choose a template (Done)",
    "Choose a source (Skipped)",
    "2 Check details (Current step)",
    "3 Send (Not started)",
  ]);
});

test("a skipped step keeps its place without a number; numbers are hidden from readers", async () => {
  const {root} = await mount(steps);
  const [, skipped] = root.querySelectorAll("li");
  assert.equal(skipped.querySelector(".flow-number"), null);

  for (const number of root.querySelectorAll(".flow-number")) {
    assert.equal(number.getAttribute("aria-hidden"), "true");
  }
});

test("a change of /flow redraws the steps", async () => {
  const {hook, root} = await mount(steps);
  hook.processMessages([
    {
      version: "1.0",
      updateDataModel: {
        surfaceId: "flow",
        path: "/flow",
        value: {
          steps: [
            {name: "template", label: "Choose a template", state: "done", stateLabel: "Done", number: 1},
            {name: "source", label: "Choose a source", state: "done", stateLabel: "Done", number: 2},
            {name: "details", label: "Check details", state: "current", stateLabel: "Current step", number: 3},
          ],
        },
      },
    },
  ]);
  await settle();

  assert.deepEqual(
    [...root.querySelectorAll("li")].map((li) => li.dataset.state),
    ["done", "done", "current"],
  );
});

test("draws nothing without a step to show, and skips a step without a label", async () => {
  const {root} = await mount([]);
  assert.equal(root.querySelector("nav"), null);

  const second = await mount([{name: "x", state: "current"}, ...steps.slice(0, 1)]);
  assert.equal(second.root.querySelectorAll("li").length, 1);
});

test("a swap reads the steps resolved from the controller's props", async () => {
  const {element} = await mount(steps);
  const props = element.controller.props;
  assert.equal(props.label, "Steps");
  assert.deepEqual(props.steps, steps);
});
