// Admin catalog 3.92: a record input on a field edited in place. A
// fieldDisplay whose `edit.input` is "record" opens as a search over the
// options bound at `editOptions` (narrowed by label, or searched on the
// server through `edit.search`). A pick keeps the option's value as the
// draft at /ui/edits/<card>/values/<field> and its label beside it at
// /ui/edits/<card>/labels/<field>, shows the label, and sends `edit.select`
// with the value for the server to read the record again.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog, adminCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";

const {writeDraft, EDITS_PATH} = adminCatalog;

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

function fakeModel(initial = {}) {
  const data = structuredClone(initial);
  const walk = (path, create) => {
    const parts = path.split("/").filter(Boolean);
    const last = parts.pop();
    let node = data;
    for (const part of parts) {
      if (node[part] === undefined) {
        if (!create) return [undefined, last];
        node[part] = {};
      }
      node = node[part];
    }
    return [node, last];
  };
  return {
    get(path) {
      const [node, last] = walk(path, false);
      return node === undefined ? undefined : node[last];
    },
    set(path, value) {
      const [node, last] = walk(path, true);
      if (value === undefined) delete node[last];
      else node[last] = value;
    },
  };
}

// --- the pure helper ---------------------------------------------------------

test("a pick's label is kept beside its value, and goes with it", () => {
  const model = fakeModel();
  const edit = {component: "facts", field: "payee_name"};

  writeDraft(model, edit, {recordId: "b1", value: "p2", stored: "p1", label: "Brick & Co"});
  assert.deepEqual(model.get(EDITS_PATH), {
    facts: {recordId: "b1", values: {payee_name: "p2"}, labels: {payee_name: "Brick & Co"}},
  });

  // a text field's change keeps the other field's label
  writeDraft(model, {component: "facts", field: "title"}, {recordId: "b1", value: "New", stored: "Old"});
  assert.equal(model.get("/ui/edits/facts/labels/payee_name"), "Brick & Co");
  assert.equal(model.get("/ui/edits/facts/labels/title"), undefined);

  // back at the stored value, the value and its label go
  writeDraft(model, edit, {recordId: "b1", value: "p1", stored: "p1", label: "Acme Plumbing"});
  assert.deepEqual(model.get(EDITS_PATH), {facts: {recordId: "b1", values: {title: "New"}}});
});

// --- the element -------------------------------------------------------------

const options = [
  {label: "Acme Plumbing", value: "p1"},
  {label: "Brick & Co", value: "p2"},
  {label: "Cobble Roofing", value: "p3"},
];

function payeeField({search = false} = {}) {
  return {
    id: "payee",
    component: "fieldDisplay",
    label: "Payee",
    value: {"@path": "/detail/bill/payee_name"},
    edit: {
      component: "facts",
      field: "payee_name",
      recordId: {"@path": "/detail/bill/id"},
      input: "record",
      select: {action: "option_select", context: {component: "facts", field: "payee_name"}},
      ...(search ? {search: {action: "option_search", context: {field: "facts.payee_name"}}} : {}),
      noOptionsLabel: "No matches",
    },
    editValue: {"@path": "/detail/bill/_edit_payee_name"},
    editVisible: {"@path": "/detail/bill/_editable_facts"},
    editDraft: {"@path": "/ui/edits/facts/values/payee_name"},
    editError: {"@path": "/ui/edit_errors/facts/payee_name"},
    editOptions: {"@path": "/options/facts.payee_name"},
    editLabel: {"@path": "/ui/edits/facts/labels/payee_name"},
  };
}

async function mountField(opts = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [{id: "root", component: "Column", children: ["payee"]}, payeeField(opts)],
        dataModel: {
          detail: {
            bill: {id: "b1", payee_name: "Acme Plumbing", _edit_payee_name: "p1", _editable_facts: true},
          },
          options: {"facts.payee_name": options},
          ui: {feedback: feedback()},
        },
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const field = deep(element, "ash-admin-field-display");
  assert.ok(field, "the field renders");
  return {hook, field, model: hook.processor.getSurface("s1").dataModel};
}

const input = (field) => field.renderRoot.querySelector("[data-a2ui-edit-input]");
const shownOptions = (field) =>
  [...field.renderRoot.querySelectorAll('[role="option"]')].map((option) => option.textContent.trim());

async function open(field) {
  field.renderRoot.querySelector("[data-a2ui-edit]").click();
  await settle();
  assert.ok(input(field), "the input opens");
}

async function typeText(field, text) {
  const control = input(field);
  control.value = text;
  control.dispatchEvent(new Event("input", {bubbles: true}));
  await settle();
}

async function key(field, name) {
  input(field).dispatchEvent(new KeyboardEvent("keydown", {key: name, bubbles: true}));
  await settle();
}

test("the input is a combobox over the options, the stored value its placeholder", async () => {
  const {field} = await mountField();
  await open(field);

  assert.equal(input(field).getAttribute("role"), "combobox");
  assert.equal(input(field).getAttribute("placeholder"), "Acme Plumbing");
  assert.deepEqual(shownOptions(field), ["Acme Plumbing", "Brick & Co", "Cobble Roofing"]);
});

test("without a search, typing narrows the options by label", async () => {
  const {hook, field} = await mountField();
  const before = sent(hook).length;
  await open(field);
  await typeText(field, "bri");

  assert.deepEqual(shownOptions(field), ["Brick & Co"]);
  assert.equal(sent(hook).length, before, "nothing is sent");

  await typeText(field, "zzz");
  assert.match(field.renderRoot.querySelector("[data-empty]").textContent, /No matches/);
});

test("a pick keeps the id as the draft and shows its label, and the server reads it again", async () => {
  const {hook, field, model} = await mountField();
  await open(field);
  await typeText(field, "brick");
  await key(field, "Enter");

  assert.deepEqual(model.get("/ui/edits"), {
    facts: {recordId: "b1", values: {payee_name: "p2"}, labels: {payee_name: "Brick & Co"}},
  });
  assert.equal(input(field), null, "the input closes");
  assert.equal(field.renderRoot.querySelector("[data-a2ui-edit]").textContent.trim(), "Brick & Co");

  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "option_select");
  assert.deepEqual(call.context, {component: "facts", field: "payee_name", value: "p2"});
});

test("the arrows move through the options and a click picks one", async () => {
  const {field, model} = await mountField();
  await open(field);
  await key(field, "ArrowDown");
  await key(field, "ArrowDown");
  await key(field, "Enter");
  assert.equal(model.get("/ui/edits/facts/values/payee_name"), "p3");

  await open(field);
  const option = field.renderRoot.querySelectorAll('[role="option"]')[1];
  option.dispatchEvent(new MouseEvent("mousedown", {bubbles: true, cancelable: true}));
  await settle();
  assert.equal(model.get("/ui/edits/facts/values/payee_name"), "p2");
  assert.equal(model.get("/ui/edits/facts/labels/payee_name"), "Brick & Co");
});

test("picking the stored record again drops the change and sends nothing", async () => {
  const {hook, field, model} = await mountField();
  await open(field);
  await typeText(field, "brick");
  await key(field, "Enter");
  const before = sent(hook).length;

  await open(field);
  await typeText(field, "acme");
  await key(field, "Enter");
  assert.equal(model.get("/ui/edits/facts"), undefined);
  assert.equal(sent(hook).length, before);
});

test("Escape and leaving the input keep nothing", async () => {
  const {field, model} = await mountField();
  await open(field);
  await typeText(field, "brick");
  await key(field, "Escape");
  assert.equal(input(field), null);
  assert.equal(model.get("/ui/edits"), undefined);

  await open(field);
  await typeText(field, "brick");
  input(field).dispatchEvent(new Event("blur"));
  await settle();
  assert.equal(model.get("/ui/edits"), undefined);
});

test("with a search, typing has the server search the options", async () => {
  const {hook, field} = await mountField({search: true});
  await open(field);
  await typeText(field, "york");
  await new Promise((resolve) => setTimeout(resolve, 300));

  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "option_search");
  assert.deepEqual(call.context, {field: "facts.payee_name", search: "york"});
  // the server's list is drawn as it stands: no narrowing on the client
  assert.equal(shownOptions(field).length, 3);
});

test("a refused pick's message is shown at the input", async () => {
  const {field, model} = await mountField();
  model.set("/ui/edit_errors", {facts: {payee_name: "The selected option was not found."}});
  await settle();
  assert.match(field.renderRoot.textContent, /The selected option was not found\./);

  await open(field);
  assert.equal(input(field).getAttribute("aria-invalid"), "true");
});
