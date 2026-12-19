// Admin catalog 3.91: a button of the page header or of the pinned acts whose
// action declares prompt_fields opens the grid's prompt dialog. Opening it
// sends `prompt` with the button's name, its place and the record; Confirm
// sends the button's own page_action with the values, on the record the
// prompt was filled from. The dialog keeps the words of a failure and closes
// on success.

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

const contexts = {"@path": "/context"};

// The button `call_off` of `place`, which runs `dismiss` and asks for its reason first. Its own action carries no
// values: Confirm sends `prompt.confirm`.
// With `inputs`, it also sends what the page shows of its record (`inputs notes: :notes`).
function act(place, {inputs = false} = {}) {
  const context = {action: "call_off", recordId: {"@path": "/detail/visit/id"}, contexts};
  if (place === "pinned_acts") context.place = place;
  if (inputs) context.inputs = {notes: {"@path": "/detail/visit/notes"}};
  const action = {label: "Call off", action: "page_action", context};
  return {
    name: "call_off",
    label: "Call off",
    variant: "secondary",
    tone: "danger",
    visible: place === "pinned_acts" ? "_pinned_act_call_off" : "_header_action_call_off",
    action,
    prompt: {
      content: `${place}_call_off_prompt`,
      title: "Call off the visit",
      confirmLabel: "Confirm",
      cancelLabel: "Cancel",
      open: {
        action: "prompt",
        context: {
          action: "call_off",
          place,
          prompt: "dismiss",
          recordId: {"@path": "/detail/visit/id"},
          ...(inputs ? {inputs: context.inputs} : {}),
          contexts,
        },
      },
      confirm: {...action, context: {...context, values: {"@path": "/prompt/values/dismiss"}}},
    },
  };
}

const prompt = (place) => [
  {id: `${place}_call_off_prompt`, component: "Column", children: [`${place}_call_off_prompt_input_reason`]},
  {
    id: `${place}_call_off_prompt_input_reason`,
    component: "TextField",
    label: "Reason",
    value: {"@path": "/prompt/values/dismiss/reason"},
  },
];

// An act that asks for nothing.
const plain = {
  name: "confirm",
  label: "Confirm visit",
  variant: "primary",
  visible: "_pinned_act_confirm",
  action: {
    label: "Confirm visit",
    action: "page_action",
    context: {action: "confirm", place: "pinned_acts", recordId: {"@path": "/detail/visit/id"}, contexts},
  },
};

async function mountPage(options = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin], actionTimeoutMs: 0});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {
            id: "root",
            component: "entityPage",
            title: "Visit",
            children: ["facts"],
            header: {
              context: "visit",
              path: "/detail/visit",
              title: "name",
              breadcrumbLabel: "Breadcrumb",
              breadcrumb: [],
              tags: [],
              meta: [],
              actions: [act("page_header", options)],
            },
            pinned: "pinned_acts",
          },
          {id: "facts", component: "Text", text: "Facts"},
          {
            id: "pinned_acts",
            component: "pinnedActs",
            record: {"@path": "/detail/visit"},
            chosen: {"@path": "/context/visit/value"},
            label: "name",
            actions: [act("pinned_acts", options), plain],
            strings: {name: "Acts", on: "Acts on %{record}", idle: "None on %{record}", unnamed: "", none: "", unread: ""},
          },
          ...prompt("page_header"),
          ...prompt("pinned_acts"),
        ],
        dataModel: {
          detail: {
            visit: {
              id: "v1",
              name: "Boiler check",
              notes: "Gate code 4411",
              _header_action_call_off: true,
              _pinned_act_call_off: true,
              _pinned_act_confirm: true,
            },
          },
          context: {visit: {value: "v1", search: ""}},
          prompt: {values: {dismiss: {reason: ""}}},
          ui: {feedback: feedback()},
        },
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const pageEl = deep(element, "ash-admin-entity-page");
  const bar = deep(element, "ash-admin-pinned-acts");
  assert.ok(pageEl && bar, "the page and its bar render");
  return {hook, pageEl, bar};
}

const write = (hook, path, value) =>
  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);

const calls = (hook, name) =>
  sent(hook)
    .map((message) => message.callAgentFunction?.callFunction?.args)
    .filter((args) => args?.name === name);

// The server's answer to the last `name` call: its feedback, then the response that settles the call (its pending
// entry goes, ADR 0055's scoped pending).
const answer = (hook, name, kind, message) => {
  const {functionCallId} = sent(hook)
    .map((message) => message.callAgentFunction)
    .filter((call) => call?.callFunction?.args?.name === name)
    .at(-1);
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "s1", path: "/ui/feedback", value: feedback(kind, message, {functionCallId})}},
    {version: "1.0", agentFunctionResponse: {functionCallId, value: {kind}}},
  ]);
};

const buttonLabelled = (root, label) =>
  [...root.querySelectorAll(".prompt-dialog button")].find((button) => button.textContent.trim() === label);

for (const [place, host] of [
  ["page_header", (page) => page.pageEl],
  ["pinned_acts", (page) => page.bar],
]) {
  const opener = (element) => element.renderRoot.querySelector("[data-a2ui-action='call_off'] button");

  test(`${place}: the act opens its prompt, filled from the record, and runs nothing`, async () => {
    const page = await mountPage();
    const element = host(page);
    opener(element).click();
    await settle();

    assert.deepEqual(calls(page.hook, "prompt").map((args) => args.context), [
      {action: "call_off", place, prompt: "dismiss", recordId: "v1", contexts: {visit: {value: "v1", search: ""}}},
    ]);
    assert.equal(calls(page.hook, "page_action").length, 0, "nothing runs before Confirm");

    const dialog = element.renderRoot.querySelector(".prompt-dialog");
    assert.ok(dialog, "the prompt dialog opens");
    assert.equal(dialog.querySelector("[data-prompt-heading]").textContent.trim(), "Call off the visit");
    assert.ok(deep(dialog, "input"), "with the prompt's input in it");
    assert.ok(deep(dialog, "label")?.textContent.includes("Reason"));
  });

  test(`${place}: Confirm sends prompt.confirm with the values, keeps the dialog on a failure and closes it on success`, async () => {
    const page = await mountPage();
    const element = host(page);
    opener(element).click();
    await settle();

    // The record chosen since the prompt opened is not the one it runs on.
    write(page.hook, "/detail/visit/id", "v2");
    write(page.hook, "/prompt/values/dismiss/reason", "Tenant away");
    await settle();

    buttonLabelled(element.renderRoot, "Confirm").click();
    await settle();
    const [call] = calls(page.hook, "page_action");
    assert.equal(call.context.recordId, "v1");
    assert.equal(call.context.action, "call_off");
    assert.deepEqual(call.context.values, {reason: "Tenant away"});
    if (place === "pinned_acts") assert.equal(call.context.place, "pinned_acts");

    answer(page.hook, "page_action", "error", "Reason: is too short");
    await settle();
    assert.equal(element.renderRoot.querySelector(".prompt-error")?.textContent, "Reason: is too short");
    assert.ok(element.renderRoot.querySelector(".prompt-dialog"), "a failure keeps the dialog");

    buttonLabelled(element.renderRoot, "Confirm").click();
    await settle();
    assert.equal(calls(page.hook, "page_action").length, 2);
    answer(page.hook, "page_action", "success", "Call off: done.");
    await settle();
    assert.equal(element.renderRoot.querySelector(".prompt-dialog"), null, "a success closes it");
  });

  // An act that also sends what the page showed of its record sends what was shown when its button was pressed: the
  // record redrawn while the dialog is open changes nothing it sends.
  test(`${place}: the act's inputs are read when it is pressed, not at Confirm`, async () => {
    const page = await mountPage({inputs: true});
    const element = host(page);
    opener(element).click();
    await settle();
    const [opened] = calls(page.hook, "prompt");
    assert.deepEqual(opened.context.inputs, {notes: "Gate code 4411"}, "the prompt's call carries them, as pressed");

    write(page.hook, "/detail/visit/notes", "Gate code changed");
    write(page.hook, "/prompt/values/dismiss/reason", "Tenant away");
    await settle();
    buttonLabelled(element.renderRoot, "Confirm").click();
    await settle();

    const [call] = calls(page.hook, "page_action");
    assert.deepEqual(call.context.inputs, {notes: "Gate code 4411"});
    assert.deepEqual(call.context.values, {reason: "Tenant away"});
    assert.equal(call.context.recordId, "v1");

    // A failure keeps the dialog, and a second Confirm still sends what was shown when it opened.
    answer(page.hook, "page_action", "error", "The notes changed since they were shown.");
    await settle();
    buttonLabelled(element.renderRoot, "Confirm").click();
    await settle();
    assert.deepEqual(calls(page.hook, "page_action")[1].context.inputs, {notes: "Gate code 4411"});

    // Pressed again once it is closed, it reads them anew.
    answer(page.hook, "page_action", "success", "Call off: done.");
    await settle();
    assert.equal(element.renderRoot.querySelector(".prompt-dialog"), null);
    opener(element).click();
    await settle();
    assert.deepEqual(calls(page.hook, "prompt")[1].context.inputs, {notes: "Gate code changed"});
  });

  test(`${place}: Escape closes the prompt and runs nothing`, async () => {
    const page = await mountPage();
    const element = host(page);
    opener(element).focus();
    opener(element).click();
    await settle();
    assert.ok(element.renderRoot.querySelector("[data-prompt-heading]"));

    element.renderRoot
      .querySelector(".prompt-overlay")
      .dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true, composed: true}));
    await settle();
    assert.equal(element.renderRoot.querySelector(".prompt-dialog"), null);
    assert.equal(calls(page.hook, "page_action").length, 0);
  });

  // A refresh (ADR 0053) rewrites the record, and leaves the prompt alone; one that finds the record gone closes it.
  test(`${place}: the prompt outlives a refresh, and closes when its record is gone`, async () => {
    const page = await mountPage();
    const element = host(page);
    opener(element).click();
    await settle();
    write(page.hook, "/prompt/values/dismiss/reason", "Tenant away");

    write(page.hook, "/detail/visit", {id: "v1", name: "Boiler check, moved", _header_action_call_off: true, _pinned_act_call_off: true});
    await settle();
    assert.ok(element.renderRoot.querySelector(".prompt-dialog"), "an unrelated refresh keeps the dialog");
    assert.equal(page.hook.processor.getSurface("s1").dataModel.get("/prompt/values/dismiss/reason"), "Tenant away");

    write(page.hook, "/prompt/gone/dismiss", {recordId: "v2", message: "Another record is gone."});
    await settle();
    assert.ok(element.renderRoot.querySelector(".prompt-dialog"), "another record's going changes nothing");

    write(page.hook, "/prompt/gone/dismiss", {recordId: "v1", message: "This record is no longer available."});
    await settle();
    assert.equal(element.renderRoot.querySelector(".prompt-dialog"), null, "its record's going closes it");
    assert.equal(page.hook.processor.getSurface("s1").dataModel.get("/ui/feedback/message"), "This record is no longer available.");
    assert.equal(calls(page.hook, "page_action").length, 0);
  });
}

// The bar's busy button is released when the outcome lands (it had no `surface`, so it never was).
test("pinned_acts: a pressed act is busy until its outcome, then can be pressed again", async () => {
  const page = await mountPage();
  const button = () => page.bar.renderRoot.querySelector("[data-a2ui-action='confirm'] button");
  button().click();
  await settle();
  assert.equal(calls(page.hook, "page_action").length, 1);
  assert.equal(button().getAttribute("aria-busy"), "true");

  answer(page.hook, "page_action", "success", "Confirm: done.");
  await settle();
  assert.notEqual(button().getAttribute("aria-busy"), "true");
  button().click();
  await settle();
  assert.equal(calls(page.hook, "page_action").length, 2);
});
