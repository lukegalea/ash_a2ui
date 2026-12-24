// Admin catalog 3.103: a field the surface marks required (`required true`)
// says so on its TextField: an asterisk after the label, hidden from a screen
// reader, and aria-required on the input. A field not marked keeps its label
// as it was. A form's start value is the server's (/form); the switch shows
// it as sent.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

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

function all(root, selector, acc = []) {
  acc.push(...root.querySelectorAll(selector));
  for (const node of root.querySelectorAll("*")) if (node.shadowRoot) all(node.shadowRoot, selector, acc);
  return acc;
}

async function mount(components, dataModel) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [{id: "root", component: "Column", children: components.map((c) => c.id)}, ...components],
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

const name = {
  id: "form_input_vendor_signer_name",
  component: "TextField",
  label: "Full name",
  value: {"@path": "/form/vendor_signer_name"},
  required: true,
};

const message = {
  id: "form_input_message",
  component: "TextField",
  label: "Message (optional)",
  value: {"@path": "/form/message"},
  variant: "longText",
};

const reminders = {
  id: "form_input_reminders_enabled",
  component: "CheckBox",
  label: "Send a reminder every 3 days",
  value: {"@path": "/form/reminders_enabled"},
  variant: "switch",
};

test("a field marked required: an asterisk after its label, hidden from a screen reader, and aria-required", async () => {
  const {element} = await mount([name, message], {form: {vendor_signer_name: "", message: ""}});
  const [required, optional] = all(element, "ash-admin-textfield");

  const mark = required.renderRoot.querySelector("label [data-a2ui-required]");
  assert.ok(mark, "no required mark");
  assert.equal(mark.getAttribute("aria-hidden"), "true");
  assert.equal(mark.textContent.trim(), "*");
  assert.equal(required.renderRoot.querySelector("input").getAttribute("aria-required"), "true");

  assert.equal(optional.renderRoot.querySelector("[data-a2ui-required]"), null);
  assert.equal(optional.renderRoot.querySelector("textarea").hasAttribute("aria-required"), false);
});

test("a switch shows the start value the server sent, so an untouched submit sends what it shows", async () => {
  const {element} = await mount([reminders], {form: {reminders_enabled: true}});
  const box = deep(element, "ash-admin-checkbox");
  const input = box.renderRoot.querySelector("input");

  assert.equal(input.checked, true);
});
