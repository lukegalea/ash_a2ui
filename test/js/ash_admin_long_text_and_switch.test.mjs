// Admin catalog 3.101: a TextField with a character limit (a counter and a
// hard stop), a CheckBox drawn as a switch, a line of help beside a label,
// and a fieldDisplay whose field action is turned with a switch.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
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
  return {hook, element, surface: element.surface};
}

const write = (hook, path, value) =>
  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);

// The server's answer to a call: its feedback, then the response that ends it.
const answer = (functionCallId, kind, message) => [
  {
    version: "1.0",
    updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: feedback(kind, message, {functionCallId})},
  },
  {version: "1.0", agentFunctionResponse: {functionCallId, value: {}}},
];

const lastCallId = (hook) => sent(hook).at(-1).callAgentFunction.functionCallId;

// --- TextField: long text with a limit ---------------------------------------

const message = {
  id: "form_input_body",
  component: "TextField",
  label: "Message (optional)",
  value: {"@path": "/form/body"},
  variant: "longText",
  placeholder: "Type a message for the signer…",
  maxLength: 500,
  counterLabel: "%{count} of %{max} characters",
};

test("long text with a limit: the browser takes no more, and the counter says how many are used", async () => {
  const {hook, element, surface} = await mount([message], {form: {body: ""}});
  const field = deep(element, "ash-admin-textfield");
  const area = field.renderRoot.querySelector("textarea");
  const counter = field.renderRoot.querySelector("[data-a2ui-counter]");

  assert.equal(area.getAttribute("maxlength"), "500");
  assert.equal(counter.querySelector("[aria-hidden]").textContent.replace(/\s+/g, " ").trim(), "0 / 500");
  assert.equal(counter.querySelector(".sr-only").textContent.trim(), "0 of 500 characters");
  assert.ok(area.getAttribute("aria-describedby").split(" ").includes(counter.id));
  assert.equal(counter.hasAttribute("data-full"), false);

  area.value = "Please sign by Friday.";
  area.dispatchEvent(new Event("input", {bubbles: true}));
  await settle();
  assert.equal(surface.dataModel.get("/form/body"), "Please sign by Friday.");
  assert.equal(counter.querySelector("[aria-hidden]").textContent.replace(/\s+/g, " ").trim(), "22 / 500");

  write(hook, "/form/body", "x".repeat(500));
  await settle();
  assert.equal(field.renderRoot.querySelector("[data-a2ui-counter]").hasAttribute("data-full"), true);
});

test("an input without a limit draws no counter and no maxlength", async () => {
  const plain = {id: "t", component: "TextField", label: "Title", value: {"@path": "/form/title"}};
  const {element} = await mount([plain], {form: {title: ""}});
  const field = deep(element, "ash-admin-textfield");

  assert.equal(field.renderRoot.querySelector("input").hasAttribute("maxlength"), false);
  assert.equal(field.renderRoot.querySelector("[data-a2ui-counter]"), null);
  assert.equal(field.renderRoot.querySelector("[data-a2ui-help]"), null);
  assert.equal(field.renderRoot.querySelector(".label-line"), null);
});

test("a short text field takes a limit too, with the counter's default words", async () => {
  const title = {id: "t", component: "TextField", label: "Title", value: {"@path": "/form/title"}, maxLength: 80};
  const {element} = await mount([title], {form: {title: "Gate"}});
  const field = deep(element, "ash-admin-textfield");

  assert.equal(field.renderRoot.querySelector("input").getAttribute("maxlength"), "80");
  assert.equal(field.renderRoot.querySelector("[data-a2ui-counter] .sr-only").textContent.trim(), "4 / 80");
});

// --- CheckBox: a switch, with help -------------------------------------------

const reminders = {
  id: "form_input_reminders",
  component: "CheckBox",
  label: "Remind every 3 days",
  value: {"@path": "/form/reminders"},
  variant: "switch",
  help: "A reminder goes out every 3 days until it is answered.",
};

test("a check box drawn as a switch is a role=switch checkbox bound like the box", async () => {
  const {element, surface} = await mount([reminders], {form: {reminders: true}});
  const field = deep(element, "ash-admin-checkbox");
  const input = field.renderRoot.querySelector("input");

  assert.equal(input.getAttribute("role"), "switch");
  assert.ok(input.classList.contains("switch"));
  assert.equal(input.checked, true);

  input.click();
  await settle();
  assert.equal(surface.dataModel.get("/form/reminders"), false);

  const mark = field.renderRoot.querySelector("[data-a2ui-help]");
  assert.equal(mark.getAttribute("title"), reminders.help);
  assert.equal(mark.getAttribute("aria-label"), reminders.help);
  assert.equal(mark.getAttribute("tabindex"), "0");
  // the input is described by it
  assert.ok(mark.id);
  assert.ok(input.getAttribute("aria-describedby").split(" ").includes(mark.id));
});

test("a plain check box keeps its own markup", async () => {
  const box = {id: "b", component: "CheckBox", label: "Urgent", value: {"@path": "/form/urgent"}};
  const {element} = await mount([box], {form: {urgent: false}});
  const field = deep(element, "ash-admin-checkbox");
  const input = field.renderRoot.querySelector("input");

  assert.equal(input.hasAttribute("role"), false);
  assert.equal(input.hasAttribute("class"), false);
  assert.ok(field.renderRoot.querySelector("label.choice"));
  assert.equal(field.renderRoot.querySelector(".label-line"), null);
});

// --- fieldDisplay: a switch that runs the field action -----------------------

const entry = {
  label: "Reminders",
  action: "field_action",
  context: {
    component: "settings",
    field: "reminders",
    recordId: {"@path": "/detail/bulletin/id"},
    contexts: {"@path": "/context"},
  },
};

async function mountCard({value = true, offered = true} = {}) {
  const display = {
    id: "reminders",
    component: "fieldDisplay",
    label: "Remind every 3 days",
    value: {"@path": "/detail/bulletin/reminders"},
    format: "boolean",
    action: entry,
    switch: true,
    actionVisible: {"@path": "/detail/bulletin/_switch_reminders"},
    help: "A reminder goes out every 3 days until it is answered.",
  };
  const mounted = await mount([display], {
    detail: {bulletin: {id: "b1", reminders: value, _switch_reminders: offered}},
    context: {bulletin: {value: "b1", label: "Gate code"}},
  });
  const field = deep(mounted.element, "ash-admin-field-display");
  assert.ok(field, "the field renders");
  return {...mounted, field};
}

const toggle = (field) => field.renderRoot.querySelector("[data-a2ui-switch]");
const calls = (hook) =>
  sent(hook)
    .map((message) => message.callAgentFunction?.callFunction?.args)
    .filter((args) => args?.name === "field_action");

test("the card draws the value as a switch, its help beside the label, and no button", async () => {
  const {field} = await mountCard();
  const input = toggle(field);

  assert.equal(input.getAttribute("role"), "switch");
  assert.equal(input.getAttribute("aria-label"), "Remind every 3 days");
  assert.equal(input.checked, true);
  assert.equal(input.disabled, false);
  assert.equal(field.renderRoot.querySelector("button"), null);
  assert.equal(
    field.renderRoot.querySelector(".field-label [data-a2ui-help]").getAttribute("title"),
    "A reminder goes out every 3 days until it is answered.",
  );
});

test("turning it sends the field action with the value, and holds it until the call settles", async () => {
  const {hook, field, surface} = await mountCard();
  toggle(field).click();
  await settle();

  assert.deepEqual(calls(hook).at(-1).context, {
    component: "settings",
    field: "reminders",
    recordId: "b1",
    contexts: {bulletin: {value: "b1", label: "Gate code"}},
    value: false,
  });
  // the switch shows the value it was turned to, busy; the data model is the server's
  assert.equal(toggle(field).checked, false);
  assert.equal(toggle(field).getAttribute("aria-busy"), "true");
  assert.equal(surface.dataModel.get("/detail/bulletin/reminders"), true);

  // a turn while it is in flight sends nothing
  toggle(field).click();
  await settle();
  assert.equal(calls(hook).length, 1);
  assert.equal(toggle(field).checked, false);

  // success: the record read again, then the outcome
  write(hook, "/detail/bulletin", {id: "b1", reminders: false, _switch_reminders: true});
  hook.processMessages(answer(lastCallId(hook), "success", "Reminders done."));
  await settle();
  assert.equal(toggle(field).checked, false);
  assert.equal(toggle(field).hasAttribute("aria-busy"), false);
});

test("a failure draws the stored value again", async () => {
  const {hook, field} = await mountCard();
  toggle(field).click();
  await settle();
  assert.equal(toggle(field).checked, false);

  hook.processMessages(answer(lastCallId(hook), "error", "This bulletin is locked."));
  await settle();
  assert.equal(toggle(field).checked, true);
  assert.equal(toggle(field).hasAttribute("aria-busy"), false);
});

test("a switch the actor may not turn is drawn disabled, with its value", async () => {
  const {hook, field} = await mountCard({value: false, offered: false});

  assert.equal(toggle(field).disabled, true);
  assert.equal(toggle(field).checked, false);

  write(hook, "/detail/bulletin/_switch_reminders", true);
  await settle();
  assert.equal(toggle(field).disabled, false);
});

test("a field action's button settles on its call's outcome too", async () => {
  const display = {
    id: "title",
    component: "fieldDisplay",
    label: "Title",
    value: {"@path": "/detail/bulletin/title"},
    action: {...entry, label: "Check", context: {...entry.context, field: "title"}},
    actionVisible: {"@path": "/detail/bulletin/_action_title"},
  };
  const {hook, element} = await mount([display], {
    detail: {bulletin: {id: "b1", title: "Gate code", _action_title: true}},
    context: {bulletin: {value: "b1", label: "Gate code"}},
  });
  const field = deep(element, "ash-admin-field-display");
  const button = () => field.renderRoot.querySelector("[data-a2ui-action='field_action'] button");

  button().click();
  await settle();
  assert.equal(button().getAttribute("aria-busy"), "true");

  hook.processMessages(answer(lastCallId(hook), "success", "Checked."));
  await settle();
  assert.notEqual(button().getAttribute("aria-busy"), "true");
});

test("a turn that sends nothing draws the stored value again", async () => {
  const {hook, field} = await mountCard();
  // No call to send (the element is not wired to a surface's component).
  field.onSwitch = () => false;
  toggle(field).click();
  await settle();
  assert.equal(calls(hook).length, 0);
  assert.equal(toggle(field).checked, true);
});
