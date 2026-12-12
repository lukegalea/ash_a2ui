// Catalog 3.47: recordPanel's `inline`. A form bound to the record its page is
// about is open from the start; it is part of the page, not a task opened from
// it, so the panel leaves focus where it is. Without `inline` the panel still
// moves focus to its heading when it opens.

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

function deepActive() {
  let active = document.activeElement;
  for (;;) {
    const next = active?.shadowRoot?.activeElement;
    if (!next || next === active) return active;
    active = next;
  }
}

function panelSurface(inline) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "entityPage", title: "Order", children: ["record_panel"]},
          {
            id: "record_panel",
            component: "recordPanel",
            mode: {"@path": "/ui/panel/mode"},
            title: {"@path": "/ui/panel/title"},
            recordId: {"@path": "/ui/panel/record_id"},
            children: ["form_section", "action_bar"],
            ...(inline ? {inline: true} : {}),
          },
          {id: "form_section", component: "formSection", children: ["form_input_note"]},
          {id: "form_input_note", component: "TextField", label: "Note", value: {"@path": "/form/note"}},
          {
            id: "action_bar",
            component: "actionBar",
            primaryLabel: {"@path": "/ui/panel/primary_label"},
            busy: false,
            action: {
              functionCall: {
                call: "ashAction",
                args: {name: "submit_form", context: {values: {"@path": "/form"}}},
              },
            },
            children: [],
          },
        ],
        dataModel: {
          form: {id: "o1", note: "kept"},
          ui: {
            feedback: feedback(),
            panel: {mode: "edit", title: "Attach the signed copy", record_id: "o1", primary_label: "Attach copy"},
          },
        },
      },
    },
  ]);
  return hook;
}

async function render(hook) {
  const outside = document.createElement("button");
  outside.textContent = "Elsewhere";
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(outside, element);
  outside.focus();
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {element, outside};
}

test("an inline panel opens with the page and leaves focus where it is", async () => {
  const {element, outside} = await render(panelSurface(true));

  const panel = deep(element, "ash-admin-record-panel");
  assert.ok(panel, "the panel renders");
  assert.equal(panel.renderRoot.querySelector("[data-panel-heading]").textContent.trim(), "Attach the signed copy");
  assert.ok(deepActive() === outside, "focus stays where it was");

  const bar = deep(element, "ash-admin-action-bar");
  const buttons = [...bar.renderRoot.querySelectorAll("button")].map((b) => b.textContent.trim());
  assert.deepEqual(buttons, ["Attach copy"], "the submit, and no Cancel");
});

test("a panel without inline still takes focus when it opens", async () => {
  const {element, outside} = await render(panelSurface(false));

  const panel = deep(element, "ash-admin-record-panel");
  assert.ok(panel, "the panel renders");
  assert.ok(deepActive() !== outside, "focus moved into the panel");
});
