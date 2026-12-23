// Admin catalog 3.68: a fieldDisplay whose label is not drawn. Every form a value has keeps the label in the document,
// for a screen reader. How it looks is in storybook/stories/components/field_display.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

const deep = (root, selector) =>
  [...root.querySelectorAll("*")].flatMap((node) => [...(node.matches(selector) ? [node] : []), ...(node.shadowRoot ? deep(node.shadowRoot, selector) : [])]);

async function draw(props) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  const components = [
    {id: "root", component: "Column", children: ["field"]},
    {id: "field", component: "fieldDisplay", label: "Outcome", value: "Approved", ...props},
  ];
  hook.processMessages([{version: "1.0", createSurface: {surfaceId: "s1", catalogId: admin.id, components, dataModel: {}}}]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const [field] = deep(element, "ash-admin-field-display");
  return field.renderRoot;
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();

test("a label is drawn unless it is told not to be", async () => {
  for (const hideLabel of [undefined, false]) {
    const root = await draw({hideLabel});
    assert.equal(words(root.querySelector("dt")), "Outcome");
    assert.equal(root.querySelectorAll(".sr-only").length, 0);
    assert.equal(root.querySelectorAll("[data-label-hidden]").length, 0);
  }
});

test("a hidden label is there for a screen reader, and its note for everyone", async () => {
  const alone = (await draw({hideLabel: true})).querySelector("dl[data-label-hidden] dt");
  assert.equal(words(alone), "Outcome");
  assert.ok(alone.matches(".sr-only"));

  const noted = (await draw({hideLabel: true, note: "Calculated"})).querySelector("dt");
  assert.equal(words(noted), "Outcome Calculated");
  assert.ok(!noted.matches(".sr-only"));
  assert.equal(words(noted.querySelector(".sr-only")), "Outcome");
});

test("so it is for every form of a value", async () => {
  const forms = {
    badge: {badge: "Approved", badgeTone: "success"},
    mark: {mark: {mark: "admitted", label: "Admitted"}},
    pairs: {pairs: [{label: "Term", value: "One year"}]},
    steps: {steps: [{number: 1, label: "Sent", state: "done", stateLabel: "Done", line: false}]},
    empty: {value: "", emptyText: "Not decided"},
  };
  for (const [name, props] of Object.entries(forms)) {
    const root = await draw({...props, hideLabel: true});
    assert.equal(words(root.querySelector("dl[data-label-hidden] dt.sr-only")), "Outcome", name);
  }
});
