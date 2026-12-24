// Catalog 3.100: a form's submit as the person goes through it, on the
// admin actionBar, drawn from the encoder's own output
// (test/fixtures/form_submit/surface.json, pinned by form_submit_test.exs):
// the submit held while a required field is empty, the question before it
// is sent, the blocking dialog while it runs, the failed dialog and its
// retry, the way out and the pinned bar. A bar without them submits at once
// (ash_admin_record_panel_inline.test.mjs).

import test from "node:test";
import assert from "node:assert/strict";

import {admin, adminCatalog, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readJson} from "./support.mjs";

const {failedTexts, fillPlaceholders, submitOutcome, workingTexts} = adminCatalog;

const fixture = readJson("test/fixtures/form_submit/surface.json");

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

const signers = {
  vendor_signer_name: "Tom Becker",
  vendor_signer_email: "tom@clearview.ca",
  pmc_signer_name: "Marcus Chen",
};

async function mount({form = signers, bar = (component) => component} = {}) {
  const message = structuredClone(fixture);
  const surface = message.createSurface;
  surface.components = surface.components.map((component) => (component.id === "action_bar" ? bar(component) : component));
  Object.assign(surface.dataModel.form, form);

  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([message]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface(surface.surfaceId);
  await settle();
  const actionBar = deep(element, "ash-admin-action-bar");
  assert.ok(actionBar, "the action bar renders");
  const dataModel = hook.processor.getSurface(surface.surfaceId).dataModel;
  return {hook, bar: actionBar, root: actionBar.renderRoot, dataModel, surfaceId: surface.surfaceId};
}

function focused() {
  let active = document.activeElement;
  for (;;) {
    const next = active?.shadowRoot?.activeElement;
    if (!next || next === active) return active;
    active = next;
  }
}

const submitButton = (root) => root.querySelector("[data-a2ui-action=submit_form] button");
const dialogOf = (root) => root.querySelector("ash-admin-confirm-dialog");
const submits = (hook) =>
  sent(hook).filter((message) => message.callAgentFunction?.callFunction?.args?.name === "submit_form");

async function outcome(hook, surfaceId, feedback, writes = []) {
  const id = sent(hook).at(-1).callAgentFunction.functionCallId;
  hook.processMessages([
    ...writes.map(([path, value]) => ({version: "1.0", updateDataModel: {surfaceId, path, value}})),
    {version: "1.0", updateDataModel: {surfaceId, path: "/ui/feedback", value: {message: "", code: "", ...feedback, functionCallId: id}}},
    {version: "1.0", agentFunctionResponse: {functionCallId: id, value: {}}},
  ]);
  await settle();
}

// --- the pure helpers ------------------------------------------------------------

test("placeholders are filled from the reader; the dialogs' words take the document's shapes", () => {
  const read = (name) => ({a: "Tom", b: null, c: ["x", "y"]})[name];
  assert.equal(fillPlaceholders("%{a}, %{b}, %{c} and %{d}", read), "Tom, , x, y and %{d}");

  assert.equal(workingTexts(null), null);
  assert.deepEqual(workingTexts({title: "Sending", body: "To %{a}"}, (text) => fillPlaceholders(text, read)), {
    title: "Sending",
    body: "To Tom",
    confirmLabel: "",
    cancelLabel: "",
    blocking: true,
  });

  const failed = {title: "Couldn't send", body: "Nothing was sent.", retryLabel: "Try again", backLabel: "Cancel"};
  assert.equal(failedTexts(failed, "").body, "Nothing was sent.");
  assert.equal(failedTexts(failed, "Already sent.").body, "Already sent.");
  assert.equal(failedTexts(failed, undefined).confirmLabel, "Try again");
  assert.equal(failedTexts(undefined, "words"), null);

  assert.equal(submitOutcome({kind: "error", code: "VALIDATION_FAILED"}), "values");
});

// --- the submit held while a required field is empty -----------------------------

test("the submit is held while a field the action requires is empty, and freed once each has a value", async () => {
  const {hook, root, dataModel} = await mount({form: {vendor_signer_name: "Tom Becker", vendor_signer_email: "  "}});
  assert.equal(submitButton(root).disabled, true);
  submitButton(root).click();
  await settle();
  assert.equal(submits(hook).length, 0, "a held submit sends nothing");
  assert.equal(dialogOf(root), null, "and asks nothing");

  dataModel.set("/form/vendor_signer_email", "tom@clearview.ca");
  await settle();
  assert.equal(submitButton(root).disabled, true, "the PMC signer is still empty");

  dataModel.set("/form/pmc_signer_name", "Marcus Chen");
  await settle();
  assert.equal(submitButton(root).disabled, false, "the optional message does not hold it");

  dataModel.set("/form/vendor_signer_name", "");
  await settle();
  assert.equal(submitButton(root).disabled, true, "emptied again, held again");
});

// --- the question, the working dialog, the failed dialog --------------------------

test("the submit asks first, naming the signers; cancel and Escape send nothing", async () => {
  const {hook, bar, root} = await mount();
  submitButton(root).focus();
  submitButton(root).click();
  await settle();

  let dialog = dialogOf(root);
  assert.equal(bar.dialog(), "confirm");
  assert.equal(dialog.title, "Send for signature?");
  assert.equal(dialog.body, "Tom Becker and Marcus Chen will each get an email to sign the contract.");
  assert.equal(dialog.confirmLabel, "Send for signature", "the submit's own words by default");
  assert.equal(dialog.cancelLabel, "Cancel");
  assert.equal(dialog.destructive, false);
  assert.equal(dialog.blocking, false);

  assert.equal(focused(), dialog.renderRoot.querySelector("[data-dialog-heading]"), "the question takes focus");

  dialog.cancel();
  await settle();
  assert.equal(bar.dialog(), null);
  assert.equal(dialogOf(root), null);
  assert.equal(focused(), submitButton(root), "and gives it back to the submit");

  submitButton(root).click();
  await settle();
  dialog = dialogOf(root);
  dialog.renderRoot.querySelector(".overlay").dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
  await settle();
  assert.equal(bar.dialog(), null, "Escape closes the question");
  assert.equal(submits(hook).length, 0);
});

test("confirming sends the submit once, holds a blocking dialog while it runs, and closes it on success", async () => {
  const {hook, bar, root, surfaceId} = await mount();
  submitButton(root).click();
  await settle();
  const dialog = dialogOf(root);
  dialog.confirm();
  dialog.confirm();
  await settle();

  assert.equal(submits(hook).length, 1, "a second confirm sends nothing more");
  const call = submits(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.context.values.vendor_signer_name, "Tom Becker", "the submit the button sends");
  assert.equal(call.context.confirmed, undefined, "with nothing saying it was confirmed");

  assert.equal(bar.dialog(), "working");
  assert.equal(dialogOf(root).blocking, true);
  assert.equal(dialogOf(root).title, "Sending for signature");
  assert.equal(dialogOf(root).body, "Sending the contract to Tom Becker and Marcus Chen…");
  assert.equal(dialogOf(root).renderRoot.querySelector("[data-am-button]"), null, "no way to close it");
  dialogOf(root).renderRoot.querySelector(".overlay").dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
  await settle();
  assert.equal(bar.dialog(), "working", "Escape does not close it");

  submitButton(root).click();
  bar.submit();
  await settle();
  assert.equal(submits(hook).length, 1, "the submit cannot be sent again while it runs");

  await outcome(hook, surfaceId, {kind: "success"});
  assert.equal(bar.dialog(), null);
  assert.equal(dialogOf(root), null);
});

test("a field's error closes the working dialog with no failed dialog", async () => {
  const {hook, bar, root, surfaceId} = await mount();
  submitButton(root).click();
  await settle();
  dialogOf(root).confirm();
  await settle();
  await outcome(hook, surfaceId, {kind: "error", code: "VALIDATION_FAILED"}, [["/errors/vendor_signer_email", "is not an email address"]]);
  assert.equal(bar.dialog(), null);
  assert.equal(dialogOf(root), null);
});

test("any other failure offers a retry of the same submit, with its own words when the server wrote some", async () => {
  const {hook, bar, root, dataModel, surfaceId} = await mount();
  submitButton(root).click();
  await settle();
  dialogOf(root).confirm();
  await settle();
  await outcome(hook, surfaceId, {kind: "error", code: "ACTION_FAILED", message: "The action failed."}, [["/ui/panel/failed_message", ""]]);

  let dialog = dialogOf(root);
  assert.equal(bar.dialog(), "failed");
  assert.equal(dialog.blocking, false);
  assert.equal(dialog.title, "Couldn't send for signature");
  assert.equal(dialog.body, "Nothing was sent. Your signers and message are still here.");
  assert.equal(dialog.confirmLabel, "Try again");
  assert.equal(dialog.cancelLabel, "Cancel");
  assert.equal(dataModel.get("/form/vendor_signer_name"), "Tom Becker", "the values are kept");

  const first = submits(hook).at(-1).callAgentFunction.callFunction.args.context;
  dialog.confirm();
  await settle();
  assert.equal(submits(hook).length, 2, "the retry sends once, without asking again");
  assert.deepEqual(submits(hook).at(-1).callAgentFunction.callFunction.args.context, first, "the same submit");
  assert.equal(bar.dialog(), "working");

  await outcome(hook, surfaceId, {kind: "error", code: "ACTION_FAILED"}, [["/ui/panel/failed_message", "This contract was already sent."]]);
  dialog = dialogOf(root);
  assert.equal(dialog.body, "This contract was already sent.", "the failure's own words");
  assert.equal(dialog.title, "Couldn't send for signature", "the title is the declared one");

  dialog.cancel();
  await settle();
  assert.equal(bar.dialog(), null);
  assert.equal(dialogOf(root), null);
  assert.equal(submits(hook).length, 2, "back sends nothing");
});

// --- the way out and the pinned bar ------------------------------------------------

test("the bar is pinned, its way out first and addressed by the host page", async () => {
  const {bar, root, dataModel} = await mount();
  assert.equal(bar.hasAttribute("data-pinned"), true);
  assert.equal(root.querySelector(".bar").hasAttribute("data-pinned"), true);

  const link = root.querySelector("[data-a2ui-form-cancel]");
  assert.equal(link.textContent.trim(), "Cancel");
  assert.equal(link.getAttribute("href"), "/contracts/42", "the host page's value wins over href");
  assert.equal(link.dataset.a2uiLive, "navigate");
  assert.equal(root.querySelector("[data-a2ui-action=submit_form]").textContent.trim(), "Send for signature");

  dataModel.set("/page", {});
  await settle();
  assert.equal(root.querySelector("[data-a2ui-form-cancel]").getAttribute("href"), "/contracts", "without it, href");
});

test("a bar without them submits at once, as before", async () => {
  const {hook, bar, root} = await mount({
    bar: ({confirm: _c, submitWorking: _w, submitFailed: _f, cancel: _l, pinned: _p, required: _r, ...plain}) => plain,
    form: {vendor_signer_name: null},
  });
  assert.equal(bar.hasAttribute("data-pinned"), false);
  assert.equal(root.querySelector("[data-a2ui-form-cancel]"), null);
  assert.equal(submitButton(root).disabled, false, "nothing holds it");
  submitButton(root).click();
  await settle();
  assert.equal(submits(hook).length, 1);
  assert.equal(dialogOf(root), null);
});

test("a bar moved in the page still follows the fields it waits on", async () => {
  const {bar, root, dataModel} = await mount({form: {...signers, pmc_signer_name: ""}});
  assert.equal(submitButton(root).disabled, true);
  const parent = bar.parentNode;
  const next = bar.nextSibling;
  bar.remove();
  parent.insertBefore(bar, next);
  await settle();

  dataModel.set("/form/pmc_signer_name", "Marcus Chen");
  await settle();
  assert.equal(submitButton(root).disabled, false);
});
