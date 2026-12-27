// The admin catalog's editableDocument (3.22), drawn from the encoder's own
// output (test/fixtures/editable_document/surface.json, pinned by
// editable_document_test.exs): the drafts' states, review-and-next, a
// value kept as typed and checked by the server, rows removed and added,
// and the submit. The element never works a value out: every value goes to
// the server as text.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, adminCatalog, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readJson} from "./support.mjs";
import {keepDocumentDrafts} from "../../priv/js/ash_a2ui_protocol.js";

const {
  addRow,
  carriedStore,
  documentView,
  holeKey,
  holeOf,
  holeOrder,
  keepText,
  nextPending,
  nextStep,
  pendingCount,
  removeRow,
  restoredCarry,
  reviewHole,
  documentLabel,
  documentTitle,
  draftChanged,
  firstPending,
  leaveConfirm,
  leavingLink,
  pendingConfirm,
  secondaryAction,
  submitBlocked,
  submitOutcome,
  submitSpec,
} = adminCatalog;

const fixture = readJson("test/fixtures/editable_document/surface.json");
const documentOf = () => structuredClone(fixture.dataModel.document.agreement);
const draftOf = () => structuredClone(fixture.dataModel.ui.document.agreement);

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

// --- the pure helpers -----------------------------------------------------------

test("values are ordered as the document places them, rows cell by cell", () => {
  const order = holeOrder(documentOf(), draftOf()).map(holeKey);
  assert.deepEqual(order.slice(0, 4), ["field:starts_on", "field:client", "field:ends_on", "field:renewal"]);
  assert.deepEqual(order.slice(-3), ["rows:lines:r1:site", "rows:lines:r1:service", "rows:lines:r1:price"]);
});

test("the pending count is the values still filled or missing", () => {
  // the start date, the client, the missing renewal and the six cells of the two rows
  assert.equal(pendingCount(documentOf(), draftOf()), 9);
  const reviewed = reviewHole(draftOf(), {field: "client"});
  assert.equal(pendingCount(documentOf(), reviewed), 8);
  assert.equal(holeOf(reviewed, {field: "client"}).state, "reviewed");
  // a missing value confirmed stays blank, reviewed
  assert.deepEqual(holeOf(reviewHole(draftOf(), {field: "renewal"}), {field: "renewal"}), {text: "", state: "reviewed"});
  // a typed or empty value is not reviewed
  const draft = draftOf();
  assert.equal(reviewHole(draft, {field: "ends_on"}), draft);
  assert.equal(reviewHole(draft, {field: "notice_days"}), draft);
});

test("a kept text is typed, a blank one empty, an unchanged one nothing", () => {
  const draft = draftOf();
  assert.equal(keepText(draft, {field: "client"}, " Northern Services "), draft);
  assert.deepEqual(holeOf(keepText(draft, {field: "client"}, "Acme"), {field: "client"}), {text: "Acme", state: "typed"});
  assert.deepEqual(holeOf(keepText(draft, {field: "client"}, "  "), {field: "client"}), {text: "", state: "empty"});
  const cell = {rows: "lines", key: "r1", column: "price"};
  assert.deepEqual(holeOf(keepText(draft, cell, "900"), cell), {text: "900", state: "typed"});
});

test("the next value waiting follows the document, wrapping round", () => {
  const draft = draftOf();
  assert.deepEqual(nextPending(documentOf(), draft, {field: "starts_on"}), {field: "client"});
  assert.deepEqual(nextPending(documentOf(), draft, {field: "client"}), {field: "renewal"});
  assert.deepEqual(nextPending(documentOf(), draft, {field: "renewal"}), {rows: "lines", key: "r0", column: "site"});
  assert.deepEqual(nextPending(documentOf(), draft, {rows: "lines", key: "r1", column: "price"}), {field: "starts_on"});
});

test("rows are removed and added by key", () => {
  const removed = removeRow(draftOf(), "lines", "r0");
  assert.deepEqual(removed.rows.lines.map((row) => row.key), ["r1"]);
  const added = addRow(documentOf(), removed, "lines");
  const row = added.rows.lines.at(-1);
  assert.deepEqual(Object.keys(row.cells), ["site", "service", "price"]);
  assert.equal(row.cells.site.state, "empty");
});

test("the view: pages split at a page break, the pending tag counted, labels in brackets while empty", () => {
  const view = documentView({...fixture.component, document: documentOf(), draft: draftOf(), check: fixture.dataModel.ui.document_check.agreement});
  assert.equal(view.pages.length, 2);
  assert.equal(view.pendingText, "9 pending review");
  const renewal = view.pages[0][2].runs.find((run) => run.hole?.address.field === "renewal").hole;
  assert.equal(renewal.state, "missing");
  assert.equal(renewal.placeholder, "[Renewal]");
  assert.equal(renewal.source, "From the quote request");
  const notice = view.pages[0][2].runs.find((run) => run.hole?.address.field === "notice_days").hole;
  assert.equal(notice.state, "empty");
  assert.equal(notice.placeholder, "[Notice period]");
  const start = view.pages[0][1].runs.find((run) => run.hole?.address.field === "starts_on").hole;
  assert.equal(start.source, "From the quote request");
  const rows = view.pages[1].find((block) => block.kind === "rows").rows;
  assert.equal(rows.total, "5,850.50");
  assert.equal(rows.rows[0].cells[2].text, "5,000");
});

test("3.28: a declared placeholder replaces the label in brackets, and help is carried to the value and column", () => {
  const document = documentOf();
  document.fields.notice_days = {...document.fields.notice_days, placeholder: "Days", help: "Counted before the end."};
  document.rows.lines.columns[2] = {...document.rows.lines.columns[2], help: "Before tax."};
  const view = documentView({...fixture.component, document, draft: draftOf(), check: fixture.dataModel.ui.document_check.agreement});
  const notice = view.pages[0][2].runs.find((run) => run.hole?.address.field === "notice_days").hole;
  assert.equal(notice.placeholder, "Days");
  assert.equal(notice.help, "Counted before the end.");
  const renewal = view.pages[0][2].runs.find((run) => run.hole?.address.field === "renewal").hole;
  assert.equal(renewal.placeholder, "[Renewal]");
  assert.equal(renewal.help, "");
  const rows = view.pages[1].find((block) => block.kind === "rows").rows;
  assert.equal(rows.columns[2].help, "Before tax.");
  assert.equal(rows.columns[0].help, "");
});

test("a refresh of the whole data model keeps the drafts; a surface created again does not", () => {
  const drafts = {agreement: {values: {client: {text: "Acme", state: "typed"}}}};
  const refreshed = keepDocumentDrafts(
    [
      {version: "1.0", updateDataModel: {surfaceId: "s", path: "/", value: {ui: {document: {agreement: {}}}, x: 1}}},
      {version: "1.0", updateDataModel: {surfaceId: "s", path: "/ui", value: {feedback: {}}}},
      {version: "1.0", updateDataModel: {surfaceId: "s", path: "/ui/document/agreement", value: {}}},
      {version: "1.0", createSurface: {surfaceId: "s", dataModel: {ui: {document: {}}}}},
    ],
    () => drafts,
  );
  assert.deepEqual(refreshed[0].updateDataModel.value.ui.document, drafts);
  assert.equal(refreshed[0].updateDataModel.value.x, 1);
  assert.deepEqual(refreshed[1].updateDataModel.value.document, drafts);
  assert.deepEqual(refreshed[2].updateDataModel.value, {});
  assert.deepEqual(refreshed[3].createSurface.dataModel.ui.document, {});
});

// --- the element ----------------------------------------------------------------

async function mount(component = fixture.component, adjust = (model) => model) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "agreement_document",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: [component.id]},
          component,
        ],
        dataModel: adjust({...structuredClone(fixture.dataModel), ui: {...structuredClone(fixture.dataModel.ui), feedback: {kind: "", message: ""}}}),
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("agreement_document");
  await settle();
  const element = deep(surface, "ash-admin-editable-document");
  assert.ok(element, "the document renders");
  const dataModel = hook.processor.getSurface("agreement_document").dataModel;
  return {hook, element, root: element.renderRoot, dataModel};
}

const hole = (root, key) => root.querySelector(`[data-a2ui-hole="${key}"]`);

test("each value is drawn in its state, an empty one as its label in brackets", async () => {
  const {root} = await mount();
  assert.equal(hole(root, "field:starts_on").dataset.state, "filled");
  assert.equal(hole(root, "field:ends_on").dataset.state, "typed");
  assert.equal(hole(root, "field:renewal").dataset.state, "missing");
  assert.match(hole(root, "field:renewal").textContent, /\[Renewal\]/);
  assert.ok(hole(root, "field:renewal").querySelector(".hole-confirm"), "a missing value can be confirmed blank");
  assert.equal(hole(root, "field:notice_days").dataset.state, "empty");
  assert.equal(hole(root, "field:notice_days").querySelector(".hole-confirm"), null);
  assert.equal(root.querySelectorAll("article.page").length, 2);
  assert.match(root.querySelector("[data-total]").textContent, /5,850\.50/);
  assert.match(root.textContent, /9 pending review/);
});

test("confirming a filled value reviews it and moves focus to the next one waiting", async () => {
  const {element, root, dataModel} = await mount();
  hole(root, "field:starts_on").querySelector(".hole-confirm").click();
  await settle();
  assert.equal(dataModel.get("/ui/document/agreement").values.starts_on.state, "reviewed");
  const next = hole(root, "field:client").querySelector("[data-a2ui-hole-value]");
  assert.ok(next, "the next value is drawn as a control");
  assert.equal(element.shadowRoot.activeElement, next);
  assert.match(root.textContent, /8 pending review/);
});

test("a value kept with Enter is typed and checked by the server; Escape keeps nothing", async () => {
  const {hook, root, dataModel} = await mount();
  const before = sent(hook).length;

  hole(root, "field:client").querySelector("[data-a2ui-hole-value]").click();
  await settle();
  let input = hole(root, "field:client").querySelector("input");
  input.value = "Acme";
  input.dispatchEvent(new KeyboardEvent("keydown", {key: "Enter", bubbles: true}));
  await settle();

  assert.deepEqual(dataModel.get("/ui/document/agreement").values.client, {text: "Acme", state: "typed"});
  assert.equal(sent(hook).length, before + 1);
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_check");
  assert.equal(call.context.document, "agreement");
  assert.equal(call.context.draft.values.client.text, "Acme");

  hole(root, "field:renewal").querySelector("[data-a2ui-hole-value]").click();
  await settle();
  input = hole(root, "field:renewal").querySelector("input");
  input.value = "renew";
  input.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
  await settle();
  assert.equal(dataModel.get("/ui/document/agreement").values.renewal.state, "missing");
  assert.equal(sent(hook).length, before + 1, "Escape sends nothing");
});

test("the server's message shows at its value", async () => {
  const {root, dataModel} = await mount();
  dataModel.set("/ui/document_check/agreement", {errors: {notice_days: "is not a number"}, rowErrors: {lines: [{}, {price: "is not a number"}]}, totals: {lines: ""}});
  await settle();
  assert.match(hole(root, "field:notice_days").textContent, /is not a number/);
  assert.equal(hole(root, "field:notice_days").querySelector("[data-a2ui-hole-value]").getAttribute("aria-invalid"), "true");
  assert.match(hole(root, "rows:lines:r1:price").textContent, /is not a number/);
});

test("a row is removed, and checked", async () => {
  const {hook, root, dataModel} = await mount();
  root.querySelector('tr[data-row="r0"] [data-am-button]').click();
  await settle();
  assert.deepEqual(dataModel.get("/ui/document/agreement").rows.lines.map((row) => row.key), ["r1"]);
  assert.equal(sent(hook).at(-1).callAgentFunction.callFunction.args.name, "document_check");
});

test("submit sends the drafts and is busy until the outcome", async () => {
  const {hook, element, root} = await mount();
  const button = [...root.querySelectorAll("[data-am-button]")].find((b) => b.textContent.includes("Generate"));
  button.click();
  await settle();
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_submit");
  assert.equal(call.context.draft.values.client.text, "Northern Services");
  assert.equal(element.busy(), true);

  const id = sent(hook).at(-1).callAgentFunction.functionCallId;
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "agreement_document", path: "/ui/feedback", value: {kind: "success", message: "Agreement generated.", functionCallId: id}}},
    {version: "1.0", agentFunctionResponse: {functionCallId: id, value: {}}},
  ]);
  await settle();
  assert.equal(element.busy(), false);
});

// --- 3.25: the submit waits until no value does -----------------------------------

const reviewedDraft = () => {
  const draft = draftOf();
  for (const cell of Object.values(draft.values)) if (["filled", "missing"].includes(cell.state)) cell.state = "reviewed";
  for (const row of draft.rows.lines) for (const cell of Object.values(row.cells)) if (["filled", "missing"].includes(cell.state)) cell.state = "reviewed";
  return draft;
};

test("the submit is blocked only when the document says so and a value waits", () => {
  assert.equal(submitBlocked({submitWhilePending: false}, 1), true);
  assert.equal(submitBlocked({submitWhilePending: false}, 0), false);
  assert.equal(submitBlocked({}, 3), false, "absent: values may wait, as in 3.22");
  assert.equal(submitBlocked({submitWhilePending: true}, 3), false);

  const props = {...fixture.component, document: documentOf(), check: fixture.dataModel.ui.document_check.agreement};
  assert.equal(documentView({...props, draft: draftOf()}).submitDisabled, false);
  assert.equal(documentView({...props, submitWhilePending: false, draft: draftOf()}).submitDisabled, true);
  assert.equal(documentView({...props, submitWhilePending: false, draft: reviewedDraft()}).submitDisabled, false);
});

test("with submitWhilePending false the submit is disabled until nothing waits", async () => {
  const {hook, root, dataModel} = await mount({...fixture.component, submitWhilePending: false});
  const submit = () => [...root.querySelectorAll("[data-am-button]")].find((b) => b.textContent.includes("Generate"));
  assert.equal(submit().disabled, true);
  const before = sent(hook).length;
  submit().click();
  await settle();
  assert.equal(sent(hook).length, before, "a disabled submit sends nothing");

  dataModel.set("/ui/document/agreement", reviewedDraft());
  await settle();
  assert.equal(submit().disabled, false);
  submit().click();
  await settle();
  assert.equal(sent(hook).at(-1).callAgentFunction.callFunction.args.name, "document_submit");
});

test("without it the submit can be pressed with values waiting", async () => {
  const {root} = await mount();
  const submit = [...root.querySelectorAll("[data-am-button]")].find((b) => b.textContent.includes("Generate"));
  assert.equal(submit.disabled, false);
});

// --- 3.30: a confirmation before submitting with values waiting --------------------

const confirmPending = {
  title: "Generate with %{count} values not reviewed?",
  titleOne: "Generate with 1 value not reviewed?",
  body: "%{count} values still wait.",
  confirmLabel: "Generate anyway",
  cancelLabel: "Cancel",
};

test("the confirmation's words count the values waiting, and only while some do", () => {
  assert.deepEqual(pendingConfirm({confirmPending}, 3), {
    title: "Generate with 3 values not reviewed?",
    body: "3 values still wait.",
    confirmLabel: "Generate anyway",
    cancelLabel: "Cancel",
  });
  assert.equal(pendingConfirm({confirmPending}, 1).title, "Generate with 1 value not reviewed?");
  assert.equal(pendingConfirm({confirmPending}, 0), null);
  assert.equal(pendingConfirm({}, 3), null, "absent: no confirmation, as in 3.25");

  const props = {...fixture.component, confirmPending};
  assert.equal(submitSpec(props, {}, "c").context.confirmed, undefined, "a plain submit says nothing");
  assert.equal(submitSpec(props, {confirmed: true}, "c").context.confirmed, true);
  assert.equal(submitSpec(props, {confirmed: true}, "c").name, "document_submit");
});

const submitButton = (root) => [...root.querySelectorAll("[data-am-button]")].find((b) => b.textContent.includes("Generate"));
// --- 3.107: a rows field counted as one value waiting ------------------------------

const reviewRow = (draft, key) => {
  for (const cell of Object.values(draft.rows.lines.find((row) => row.key === key).cells)) {
    if (["filled", "missing"].includes(cell.state)) cell.state = "reviewed";
  }
  return draft;
};

test("a rows field in pendingAsOne counts one while any of its cells waits, none when none does", () => {
  // the start date, the client, the missing renewal, and the two rows' six cells as one
  assert.equal(pendingCount(documentOf(), draftOf(), ["lines"]), 4);
  assert.equal(pendingCount(documentOf(), draftOf(), []), 9, "absent: every cell counts, as before");
  assert.equal(pendingCount(documentOf(), draftOf(), ["other"]), 9, "a name that is no rows field changes nothing");
  assert.equal(pendingCount(documentOf(), draftOf(), ["client"]), 9, "a field is not a rows field");

  // one row reviewed, the other still waits: still one
  assert.equal(pendingCount(documentOf(), reviewRow(draftOf(), "r0"), ["lines"]), 4);
  // a single cell waiting (missing, say) is enough
  const one = reviewRow(reviewRow(draftOf(), "r0"), "r1");
  one.rows.lines[1].cells.price = {text: "", state: "missing"};
  assert.equal(pendingCount(documentOf(), one, ["lines"]), 4);
  // every cell reviewed: none
  assert.equal(pendingCount(documentOf(), reviewRow(reviewRow(draftOf(), "r0"), "r1"), ["lines"]), 3);
});

test("pendingAsOne changes the status and the confirmation's count, not what waits", () => {
  const props = {
    ...fixture.component,
    pendingAsOne: ["lines"],
    confirmPending,
    document: documentOf(),
    draft: draftOf(),
    check: fixture.dataModel.ui.document_check.agreement,
  };
  const view = documentView(props);
  assert.equal(view.pending, 4);
  assert.equal(view.pendingText, fixture.component.pendingStatus.replaceAll("%{count}", "4"));
  assert.equal(view.pendingConfirm.title, "Generate with 4 values not reviewed?");

  // the cells still wait one by one, and the submit still waits for each
  const rows = view.pages.flat().find((block) => block.kind === "rows").rows;
  assert.ok(rows.rows.every((row) => row.cells.every((cell) => cell.state === "filled")));
  // only cells waiting, in both rows: counted as one, and the submit still waits for each
  const onlyCells = reviewedDraft();
  onlyCells.rows.lines[0].cells.site.state = "filled";
  onlyCells.rows.lines[1].cells.price.state = "missing";
  const waiting = documentView({...props, submitWhilePending: false, draft: onlyCells});
  assert.equal(waiting.pending, 1);
  assert.equal(documentView({...props, pendingAsOne: undefined, draft: onlyCells}).pending, 2);
  assert.equal(waiting.submitDisabled, true);
  assert.deepEqual(firstPending(documentOf(), onlyCells), {rows: "lines", key: "r0", column: "site"});
});

const dialogOf = (root) => root.querySelector("ash-admin-confirm-dialog");

test("with values waiting the submit asks first; cancel sends nothing", async () => {
  const {hook, element, root} = await mount({...fixture.component, confirmPending});
  assert.equal(submitButton(root).disabled, false, "the submit can be pressed while values wait");
  const before = sent(hook).length;

  submitButton(root).click();
  await settle();
  const dialog = dialogOf(root);
  assert.ok(dialog, "the catalog's confirm dialog opens");
  assert.equal(dialog.open, true);
  assert.equal(dialog.title, "Generate with 9 values not reviewed?");
  assert.equal(dialog.body, "9 values still wait.");
  assert.equal(dialog.confirmLabel, "Generate anyway");
  assert.equal(element.dialog(), "confirm");
  assert.equal(sent(hook).length, before, "nothing is sent before the person confirms");

  dialog.cancel();
  await settle();
  assert.equal(dialogOf(root), null);
  assert.equal(element.dialog(), null);
  assert.equal(sent(hook).length, before);
  assert.equal(element.busy(), false);
});

test("3.107: the confirmation counts a rows field in pendingAsOne as one", async () => {
  const {root} = await mount({...fixture.component, confirmPending, pendingAsOne: ["lines"]});
  submitButton(root).click();
  await settle();
  assert.equal(dialogOf(root).title, "Generate with 4 values not reviewed?");
  assert.equal(dialogOf(root).body, "4 values still wait.");
});

test("confirming submits once, with confirmed: true", async () => {
  const {hook, element, root} = await mount({...fixture.component, confirmPending});
  submitButton(root).click();
  await settle();
  dialogOf(root).confirm();
  await settle();

  assert.equal(dialogOf(root), null);
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_submit");
  assert.equal(call.context.confirmed, true);
  assert.equal(element.busy(), true);
});

test("with nothing waiting the submit goes at once, unconfirmed", async () => {
  const {hook, root, dataModel} = await mount({...fixture.component, confirmPending});
  dataModel.set("/ui/document/agreement", reviewedDraft());
  await settle();
  submitButton(root).click();
  await settle();
  assert.equal(dialogOf(root), null);
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_submit");
  assert.equal(call.context.confirmed, undefined);
});

// --- 3.30: the submit's working and failed states ---------------------------------

const submitWorking = {title: "Generating", body: "Filling \"%{title}\"…"};
const submitFailed = {title: "Couldn't generate", body: "Nothing was saved.", retryLabel: "Try again", backLabel: "Back to the document"};

test("the document's title is its title block as it stands; an outcome reads as done, values or failed", () => {
  assert.equal(documentTitle({...fixture.component, document: documentOf(), draft: draftOf()}), "Service agreement");
  const titled = {
    label: "Doc",
    document: {blocks: [{kind: "title", runs: [{text: "Agreement with "}, {field: "client"}]}], fields: {client: {label: "Client"}}},
    draft: {values: {client: {text: "Acme", state: "typed"}}},
  };
  assert.equal(documentTitle(titled), "Agreement with Acme");
  assert.equal(documentTitle({...titled, draft: {}}), "Agreement with [Client]");
  assert.equal(documentTitle({label: "Doc", document: {blocks: []}}), "Doc");

  assert.equal(submitOutcome({kind: "success"}), "done");
  assert.equal(submitOutcome({kind: "error", code: "VALIDATION_FAILED"}), "values");
  assert.equal(submitOutcome({kind: "", code: "VALIDATION_FAILED"}), "values");
  assert.equal(submitOutcome({kind: "error", code: "ACTION_FAILED"}), "failed");
  assert.equal(submitOutcome({kind: "error", code: "FORBIDDEN"}), "failed");
});

async function outcome(hook, feedback) {
  const id = sent(hook).at(-1).callAgentFunction.functionCallId;
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "agreement_document", path: "/ui/feedback", value: {message: "", code: "", ...feedback, functionCallId: id}}},
    {version: "1.0", agentFunctionResponse: {functionCallId: id, value: {}}},
  ]);
  await settle();
}

test("a blocking dialog names the document while the submit runs, and closes on success", async () => {
  const {hook, element, root} = await mount({...fixture.component, submitWorking, submitFailed});
  submitButton(root).click();
  await settle();
  const dialog = dialogOf(root);
  assert.equal(element.dialog(), "working");
  assert.equal(dialog.blocking, true);
  assert.equal(dialog.title, "Generating");
  assert.equal(dialog.body, "Filling \"Service agreement\"…");
  assert.equal(dialog.renderRoot.querySelector("[data-am-button]"), null, "no way to close it");

  dialog.renderRoot.querySelector(".overlay").dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
  await settle();
  assert.equal(element.dialog(), "working", "Escape does not close it");

  await outcome(hook, {kind: "success"});
  assert.equal(element.dialog(), null);
  assert.equal(dialogOf(root), null);
});

test("errors on the values close it with no failed dialog", async () => {
  const {hook, element, root} = await mount({...fixture.component, submitWorking, submitFailed});
  submitButton(root).click();
  await settle();
  await outcome(hook, {kind: "error", code: "VALIDATION_FAILED"});
  assert.equal(element.dialog(), null);
  assert.equal(dialogOf(root), null);
});

test("any other failure opens the failed dialog: retry sends the same submit, back closes it", async () => {
  const {hook, element, root, dataModel} = await mount({...fixture.component, confirmPending, submitWorking, submitFailed});
  submitButton(root).click();
  await settle();
  dialogOf(root).confirm();
  await settle();
  await outcome(hook, {kind: "error", code: "ACTION_FAILED", message: "the service is unreachable"});

  let dialog = dialogOf(root);
  assert.equal(element.dialog(), "failed");
  assert.equal(dialog.blocking, false);
  assert.equal(dialog.title, "Couldn't generate");
  assert.equal(dialog.confirmLabel, "Try again");
  assert.equal(dialog.cancelLabel, "Back to the document");
  assert.equal(dataModel.get("/ui/document/agreement").values.client.text, "Northern Services", "values kept");

  const before = sent(hook).length;
  dialog.confirm();
  await settle();
  assert.equal(sent(hook).length, before + 1);
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_submit");
  assert.equal(call.context.confirmed, true, "the retry is the submit that failed, confirmed as it was");
  assert.equal(element.dialog(), "working");

  await outcome(hook, {kind: "error", code: "ACTION_FAILED"});
  dialog = dialogOf(root);
  dialog.cancel();
  await settle();
  assert.equal(element.dialog(), null);
  assert.equal(dialogOf(root), null);
  assert.equal(sent(hook).length, before + 1, "back sends nothing");
});

// --- 3.99: the failure's own words ------------------------------------------------

test("a failure the server worded for the person is the failed dialog's body; otherwise the declared one", async () => {
  const {hook, element, root, dataModel} = await mount({...fixture.component, submitWorking, submitFailed});
  const checkPath = "/ui/document_check/agreement";

  submitButton(root).click();
  await settle();
  dataModel.set(checkPath, {...dataModel.get(checkPath), failedMessage: "You can create contracts but not edit them."});
  await outcome(hook, {kind: "error", code: "ACTION_FAILED", message: "You can create contracts but not edit them."});
  assert.equal(element.dialog(), "failed");
  assert.equal(dialogOf(root).body, "You can create contracts but not edit them.");
  assert.equal(dialogOf(root).title, "Couldn't generate", "the title is the declared one");

  dialogOf(root).confirm();
  await settle();
  const {failedMessage: _gone, ...unworded} = dataModel.get(checkPath);
  dataModel.set(checkPath, unworded);
  await outcome(hook, {kind: "error", code: "ACTION_FAILED", message: "The action failed."});
  assert.equal(element.dialog(), "failed");
  assert.equal(dialogOf(root).body, "Nothing was saved.");
});

test("without the declarations the submit shows only its busy button", async () => {
  const {hook, element, root} = await mount();
  submitButton(root).click();
  await settle();
  assert.equal(dialogOf(root), null);
  await outcome(hook, {kind: "error", code: "ACTION_FAILED"});
  assert.equal(element.dialog(), null);
});

// --- 3.31: a question before leaving with unsaved edits ---------------------------

const leaveGuard = {title: "Leave without saving?", body: "Your changes will be lost.", keepLabel: "Keep editing", discardLabel: "Discard and leave"};

// The drafts as the source loaded them, as the server writes them with a guard.
const withLoaded = (model) => {
  model.document.agreement.loaded = structuredClone(model.ui.document.agreement);
  return model;
};

test("the drafts are changed by a text, a review or a row, and not otherwise", () => {
  const loaded = draftOf();
  assert.equal(draftChanged(loaded, draftOf()), false);
  assert.equal(draftChanged(loaded, keepText(draftOf(), {field: "client"}, "Northern Services")), false, "the same text");
  assert.equal(draftChanged(loaded, keepText(draftOf(), {field: "client"}, "Acme")), true);
  assert.equal(draftChanged(loaded, reviewHole(draftOf(), {field: "client"})), true, "a review is the person's work too");
  assert.equal(draftChanged(loaded, keepText(draftOf(), {rows: "lines", key: "r1", column: "price"}, "1")), true);
  assert.equal(draftChanged(loaded, removeRow(draftOf(), "lines", "r1")), true);
  assert.equal(draftChanged(loaded, addRow(documentOf(), draftOf(), "lines")), true);
  assert.equal(draftChanged(null, keepText(draftOf(), {field: "client"}, "Acme")), false, "nothing loaded, nothing to compare");
});

test("the leave dialog's words: discard confirms, keep cancels", () => {
  assert.deepEqual(leaveConfirm({leaveGuard}), {
    title: "Leave without saving?",
    body: "Your changes will be lost.",
    confirmLabel: "Discard and leave",
    cancelLabel: "Keep editing",
    destructive: true,
  });
  assert.equal(leaveConfirm({}), null);
});

function linkTo(href, attributes = {}) {
  const link = document.createElement("a");
  link.setAttribute("href", href);
  for (const [name, value] of Object.entries(attributes)) link.setAttribute(name, value);
  document.body.appendChild(link);
  return link;
}

test("a link leaves the page on a plain click, not to a fragment or a new tab", () => {
  const location = {href: "http://localhost/documents/new?step=2", origin: "http://localhost"};
  const click = (link, init = {}) => {
    let found;
    link.addEventListener("click", (event) => {
      found = leavingLink(event, location);
      event.preventDefault();
    }, {once: true});
    link.dispatchEvent(new MouseEvent("click", {bubbles: true, composed: true, cancelable: true, ...init}));
    return found;
  };

  const away = linkTo("/documents");
  assert.equal(click(away), away);
  assert.equal(click(away, {ctrlKey: true}), null);
  assert.equal(click(away, {button: 1}), null);
  assert.equal(click(linkTo("/documents", {target: "_blank"})), null);
  assert.equal(click(linkTo("/report.pdf", {download: ""})), null);
  assert.equal(click(linkTo("#schedule")), null, "a fragment of this page");
  const otherStep = linkTo("/documents/new?step=1#top");
  assert.equal(click(otherStep), otherStep, "another address, with a fragment, still leaves");
  assert.equal(click(linkTo("mailto:someone@example.com")), null);

  // A link drawn in a shadow root is found through the composed path.
  const host = document.createElement("div");
  document.body.appendChild(host);
  const shadowLink = document.createElement("a");
  shadowLink.setAttribute("href", "/documents");
  shadowLink.textContent = "Back";
  host.attachShadow({mode: "open"}).appendChild(shadowLink);
  let found;
  globalThis.addEventListener("click", (event) => (found = leavingLink(event, location)), {capture: true, once: true});
  shadowLink.addEventListener("click", (event) => event.preventDefault(), {once: true});
  shadowLink.click();
  assert.equal(found, shadowLink);
  document.body.replaceChildren();
});

// Follows a link without loading anything: records that the click got
// through to the link itself (LiveView's handler or the browser).
function watchedLink(href = "/documents") {
  const link = linkTo(href);
  link.followed = 0;
  link.addEventListener("click", (event) => {
    link.followed += 1;
    event.preventDefault();
  });
  return link;
}

async function guarded() {
  const mounted = await mount({...fixture.component, leaveGuard}, withLoaded);
  const link = watchedLink();
  return {...mounted, link};
}

const reviewClient = async (root) => {
  hole(root, "field:client").querySelector(".hole-confirm").click();
  await settle();
};

test("nothing changed, a link is followed without asking", async () => {
  const {element, link} = await guarded();
  assert.equal(element.dirty(), false);
  link.click();
  await settle();
  assert.equal(link.followed, 1);
  assert.equal(element.dialog(), null);
});

test("with an edit, a link asks first; keep stays, discard follows it", async () => {
  const {element, root, link} = await guarded();
  await reviewClient(root);
  assert.equal(element.dirty(), true);

  link.click();
  await settle();
  assert.equal(link.followed, 0, "the click is stopped before anything follows it");
  assert.equal(element.dialog(), "leave");
  let dialog = dialogOf(root);
  assert.equal(dialog.title, "Leave without saving?");
  assert.equal(dialog.body, "Your changes will be lost.");
  assert.equal(dialog.confirmLabel, "Discard and leave");
  assert.equal(dialog.cancelLabel, "Keep editing");
  assert.equal(dialog.destructive, true);

  dialog.cancel();
  await settle();
  assert.equal(element.dialog(), null);
  assert.equal(link.followed, 0);
  assert.equal(element.dirty(), true, "the edits are still there");

  link.click();
  await settle();
  dialog = dialogOf(root);
  dialog.confirm();
  await settle();
  assert.equal(link.followed, 1, "discard follows the link");
  assert.equal(element.dialog(), null);
  assert.equal(element.dirty(), false);
});

test("unloading the page asks with the browser's prompt only while edits are unsaved", async () => {
  const {hook, element, root} = await guarded();
  const unload = () => {
    const event = new Event("beforeunload", {cancelable: true});
    globalThis.dispatchEvent(event);
    return event.defaultPrevented;
  };
  assert.equal(unload(), false);
  await reviewClient(root);
  assert.equal(unload(), true);

  // A successful submit saves them: leaving no longer asks, until the next edit.
  submitButton(root).click();
  await settle();
  await outcome(hook, {kind: "success"});
  assert.equal(element.dirty(), false);
  assert.equal(unload(), false);

  hole(root, "field:starts_on").querySelector(".hole-confirm").click();
  await settle();
  assert.equal(unload(), true);
});

test("LiveView's back and forward ask too; discard goes again", async () => {
  const {element, root} = await guarded();
  await reviewClient(root);
  const calls = [];
  const original = globalThis.history.back;
  globalThis.history.back = () => calls.push("back");
  try {
    const navigate = new CustomEvent("phx:before-navigate", {cancelable: true, detail: {href: "http://localhost/documents", patch: false, pop: true, direction: "backward"}});
    globalThis.dispatchEvent(navigate);
    assert.equal(navigate.defaultPrevented, true);
    await settle();
    assert.equal(element.dialog(), "leave");
    dialogOf(root).confirm();
    await settle();
    assert.deepEqual(calls, ["back"]);

    const again = new CustomEvent("phx:before-navigate", {cancelable: true, detail: {pop: true, direction: "backward"}});
    globalThis.dispatchEvent(again);
    assert.equal(again.defaultPrevented, false, "after a discard nothing is asked");
  } finally {
    globalThis.history.back = original;
  }
});

test("without a leave guard nothing is asked", async () => {
  const {element, root} = await mount();
  const link = watchedLink();
  await reviewClient(root);
  assert.equal(element.dirty(), false);
  link.click();
  await settle();
  assert.equal(link.followed, 1);
  const event = new Event("beforeunload", {cancelable: true});
  globalThis.dispatchEvent(event);
  assert.equal(event.defaultPrevented, false);
});

// --- 3.31: aids to the review ------------------------------------------------------

const aids = {
  secondaryAction: {label: "‹ Previous: Choose a template", href: "/agreements/new", live: "navigate"},
  firstPendingLabel: "Go to the first value to review",
  stateHelp: {filled: "Check it, edit it if needed, or mark it reviewed.", missing: "Type it, or mark it reviewed to leave it blank."},
};

test("the first value waiting follows the document; none once all are reviewed", () => {
  assert.deepEqual(firstPending(documentOf(), draftOf()), {field: "starts_on"});
  assert.deepEqual(firstPending(documentOf(), reviewHole(draftOf(), {field: "starts_on"})), {field: "client"});
  assert.equal(firstPending(documentOf(), reviewedDraft()), null);
});

test("the secondary action's address: the page's value over href, none without one", () => {
  const props = {secondaryAction: {label: "Back", href: "/list", pagePath: "/page/back", live: "patch"}};
  assert.deepEqual(secondaryAction(props), {label: "Back", href: "/list", live: "patch"});
  assert.deepEqual(secondaryAction(props, (path) => (path === "/page/back" ? "/list?page=3" : null)).href, "/list?page=3");
  assert.equal(secondaryAction({secondaryAction: {label: "Back", pagePath: "/page/back"}}), null, "no address, no link");
  assert.equal(secondaryAction({secondaryAction: {label: "Back", href: "/list", live: "reload"}}).live, null);
  assert.equal(secondaryAction({}), null);
});

test("3.36: the secondary action's words: the labels entry the page's value picks, else label", () => {
  const props = {
    secondaryAction: {
      label: "‹ Previous",
      href: "/start",
      labelPagePath: "/page/start",
      labels: {template: "‹ Previous: Choose a template", quote: "‹ Previous: Choose a quote"},
    },
  };
  const reading = (start) => (path) => (path === "/page/start" ? start : null);
  assert.equal(secondaryAction(props, reading("quote")).label, "‹ Previous: Choose a quote");
  assert.equal(secondaryAction(props, reading("template")).label, "‹ Previous: Choose a template");
  assert.equal(secondaryAction(props, reading("other")).label, "‹ Previous", "no entry: label");
  assert.equal(secondaryAction(props, reading(null)).label, "‹ Previous", "no value: label");
  assert.equal(secondaryAction(props, reading("toString")).label, "‹ Previous", "not an inherited key");
  assert.equal(secondaryAction(props).label, "‹ Previous");
});

test("3.36: the bar's link follows the host page's values as the host writes them", async () => {
  const {root, dataModel} = await mount(
    {
      ...fixture.component,
      secondaryAction: {
        label: "‹ Previous",
        href: "/start",
        pagePath: "/page/previous",
        live: "navigate",
        labelPagePath: "/page/start",
        labels: {template: "‹ Previous: Choose a template", quote: "‹ Previous: Choose a quote"},
      },
    },
    (model) => ({...model, page: {start: "template", previous: "/start?step=1"}}),
  );
  const link = () => root.querySelector(".doc-actions a.doc-secondary");
  assert.match(link().textContent, /Choose a template/);
  assert.equal(link().getAttribute("href"), "/start?step=1");
  dataModel.set("/page", {start: "quote", previous: "/start?step=2"});
  await settle();
  assert.match(link().textContent, /Choose a quote/);
  assert.equal(link().getAttribute("href"), "/start?step=2");
});

test("the view: help by a waiting value's state, the jump only while values wait", () => {
  const view = documentView({...fixture.component, ...aids, document: documentOf(), draft: draftOf()});
  const holes = view.pages.flat().flatMap((block) => (block.runs || []).filter((run) => run.hole).map((run) => run.hole));
  const byKey = Object.fromEntries(holes.map((hole) => [hole.key, hole]));
  assert.equal(byKey["field:starts_on"].help, aids.stateHelp.filled);
  assert.equal(byKey["field:renewal"].help, aids.stateHelp.missing);
  assert.equal(byKey["field:ends_on"].help, "", "a typed value has none");
  assert.equal(view.firstPendingLabel, "Go to the first value to review");
  assert.deepEqual(view.secondaryAction, {label: "‹ Previous: Choose a template", href: "/agreements/new", live: "navigate"});

  const done = documentView({...fixture.component, ...aids, document: documentOf(), draft: reviewedDraft()});
  assert.equal(done.firstPendingLabel, "");
  const plain = documentView({...fixture.component, document: documentOf(), draft: draftOf()});
  assert.equal(plain.firstPendingLabel, "");
  assert.equal(plain.secondaryAction, null);
});

test("the bar draws the secondary action as a live link before the submit", async () => {
  const {root} = await mount({...fixture.component, ...aids});
  const link = root.querySelector(".doc-actions a.doc-secondary");
  assert.ok(link, "the link is drawn");
  assert.equal(link.getAttribute("href"), "/agreements/new");
  assert.equal(link.getAttribute("data-a2ui-live"), "navigate");
  assert.match(link.textContent, /Previous: Choose a template/);
  const bar = [...root.querySelector(".doc-actions").children];
  assert.ok(bar.indexOf(link) < bar.indexOf(submitButton(root)), "before the submit");
});

test("with a leave guard, the secondary action asks too while edits are unsaved", async () => {
  const {element, root} = await mount({...fixture.component, ...aids, leaveGuard}, withLoaded);
  await reviewClient(root);
  const link = root.querySelector("a.doc-secondary");
  link.addEventListener("click", (event) => event.preventDefault());
  link.click();
  await settle();
  assert.equal(element.dialog(), "leave");
  dialogOf(root).cancel();
  await settle();
});

test("the jump focuses the first value waiting, and the next once that one is reviewed", async () => {
  const {element, root} = await mount({...fixture.component, ...aids});
  const jump = () => root.querySelector(".doc-first-pending");
  assert.match(jump().textContent, /Go to the first value to review/);

  jump().click();
  await settle();
  assert.equal(element.shadowRoot.activeElement, hole(root, "field:starts_on").querySelector("[data-a2ui-hole-value]"));

  hole(root, "field:starts_on").querySelector(".hole-confirm").click();
  await settle();
  jump().click();
  await settle();
  assert.equal(element.shadowRoot.activeElement, hole(root, "field:client").querySelector("[data-a2ui-hole-value]"));
});

test("a waiting value carries its state's help as its tooltip and description", async () => {
  const {root} = await mount({...fixture.component, ...aids});
  const control = (key) => hole(root, key).querySelector("[data-a2ui-hole-value]");
  const description = (key) =>
    (control(key).getAttribute("aria-describedby") || "")
      .split(" ")
      .filter(Boolean)
      .map((id) => root.getElementById?.(id) ?? root.querySelector(`[id="${id}"]`))
      .map((node) => node?.textContent ?? "")
      .join(" ");

  assert.match(control("field:starts_on").title, /From the quote request/);
  assert.match(control("field:starts_on").title, /Check it, edit it if needed/);
  assert.equal(description("field:starts_on"), aids.stateHelp.filled);
  assert.equal(description("field:renewal"), aids.stateHelp.missing);
  assert.equal(control("field:ends_on").getAttribute("aria-describedby"), null);

  // Reviewed, the help goes.
  hole(root, "field:starts_on").querySelector(".hole-confirm").click();
  await settle();
  assert.equal(control("field:starts_on").getAttribute("aria-describedby"), null);
  assert.equal(control("field:starts_on").getAttribute("title"), null);
});

// --- 3.40: the document as a step of a flow -----------------------------------------

const step = {label: "Next: Attachments", href: "/agreements/new/attachments", live: "navigate"};
const carryKey = "agreement_step:agreement";
const nextButton = (root) => [...root.querySelectorAll("[data-am-button]")].find((b) => b.textContent.includes("Next: Attachments"));

// Records (and stops) the next link click the element makes.
function catchFollow() {
  const caught = [];
  const listener = (event) => {
    const link = event.composedPath().find((node) => node?.tagName === "A");
    if (link?.hasAttribute("data-a2ui-carry")) {
      caught.push({href: link.getAttribute("href"), live: link.getAttribute("data-a2ui-live")});
      event.preventDefault();
    }
  };
  globalThis.addEventListener("click", listener);
  return {caught, stop: () => globalThis.removeEventListener("click", listener)};
}

test("3.40: the next step's address, as the secondary action's", () => {
  const props = {nextStep: {label: "Next", href: "/next", pagePath: "/page/next", live: "patch"}};
  assert.deepEqual(nextStep(props), {label: "Next", href: "/next", live: "patch"});
  assert.equal(nextStep(props, (path) => (path === "/page/next" ? "/next?q=1" : null)).href, "/next?q=1");
  assert.equal(nextStep({nextStep: {label: "Next", pagePath: "/page/next"}}), null);
  assert.equal(nextStep({}), null);
});

test("3.40: the carried store keeps a value per key, in memory where storage is refused", () => {
  const memory = null;
  assert.equal(carriedStore.read("k", memory), null);
  carriedStore.write("k", {draft: {values: {}}}, memory);
  assert.deepEqual(carriedStore.read("k", memory), {draft: {values: {}}});
  carriedStore.clear("k", memory);
  assert.equal(carriedStore.read("k", memory), null);
  assert.equal(carriedStore.write("", {}, memory), false, "no key, nothing kept");
});

test("3.40: drafts are restored only over the same loaded drafts", () => {
  const document = {...documentOf(), loaded: draftOf()};
  const draft = reviewHole(draftOf(), {field: "client"});
  const carried = {document, draft, check: {errors: {fee: "bad"}}};
  assert.deepEqual(restoredCarry({document}, carried), {draft, check: {errors: {fee: "bad"}}});
  const otherLoaded = keepText(draftOf(), {field: "client"}, "Other");
  assert.equal(restoredCarry({document: {...documentOf(), loaded: otherLoaded}}, carried), null, "another document");
  assert.equal(restoredCarry({document: documentOf()}, carried), null, "nothing loaded to compare with");
  assert.equal(restoredCarry({document}, null), null);
});

test("3.40: a carried page with nothing carried cannot submit", () => {
  assert.equal(submitBlocked({carried: true, document: {blocks: []}}, 0), true);
  assert.equal(submitBlocked({carried: true, document: {loaded: draftOf()}}, 0), false);
});

test("3.40: Next carries the drafts and follows the link, without submitting or asking", async () => {
  carriedStore.clear(carryKey);
  const {hook, element, root} = await mount({...fixture.component, nextStep: step, carryKey, leaveGuard}, withLoaded);
  await reviewClient(root);
  assert.equal(element.dirty(), true);
  assert.equal(submitButton(root), undefined, "Next takes the submit's place");
  const before = sent(hook).length;
  const follow = catchFollow();

  nextButton(root).click();
  await settle();
  follow.stop();

  assert.deepEqual(follow.caught, [{href: "/agreements/new/attachments", live: "navigate"}]);
  assert.equal(sent(hook).length, before, "nothing is sent to the server");
  assert.equal(element.dialog(), null, "the leave guard does not ask");
  const carried = carriedStore.read(carryKey);
  assert.equal(carried.draft.values.client.state, "reviewed");
  assert.deepEqual(carried.document.loaded, draftOf());
  assert.equal(element.dirty(), false, "LiveView's navigation goes through too");
  carriedStore.clear(carryKey);
});

test("3.40: a step drawn again shows the document as it was left", async () => {
  const draft = keepText(draftOf(), {field: "client"}, "Acme");
  carriedStore.write(carryKey, {document: {...documentOf(), loaded: draftOf()}, draft, check: {errors: {client: "is taken"}, rowErrors: {}, totals: {}}});
  const {dataModel, root} = await mount({...fixture.component, nextStep: step, carryKey}, withLoaded);
  await settle();
  assert.deepEqual(dataModel.get("/ui/document/agreement").values.client, {text: "Acme", state: "typed"});
  assert.equal(dataModel.get("/ui/document_check/agreement").errors.client, "is taken");
  assert.match(hole(root, "field:client").textContent, /Acme/);
  carriedStore.clear(carryKey);
});

test("3.40: carried drafts over other loaded drafts are not restored", async () => {
  const otherLoaded = keepText(draftOf(), {field: "client"}, "Someone else");
  carriedStore.write(carryKey, {document: {...documentOf(), loaded: otherLoaded}, draft: otherLoaded, check: null});
  const {dataModel} = await mount({...fixture.component, nextStep: step, carryKey}, withLoaded);
  await settle();
  assert.deepEqual(dataModel.get("/ui/document/agreement"), draftOf());
  carriedStore.clear(carryKey);
});

const carriedPage = {
  ...fixture.component,
  carried: true,
  carryKey,
  confirmPending,
  leaveGuard,
  secondaryAction: {label: "‹ Previous: Check details", href: "/agreements/new/details", live: "navigate"},
};
const emptyDocument = (model) => ({
  ...model,
  document: {agreement: {blocks: [], fields: {}, rows: {}, error: ""}},
  ui: {...model.ui, document: {agreement: {values: {}, rows: {}}}, document_check: {agreement: {errors: {}, rowErrors: {}, totals: {}}}},
});

async function carry(draft = reviewHole(draftOf(), {field: "client"})) {
  carriedStore.write(carryKey, {document: {...documentOf(), loaded: draftOf()}, draft, check: null});
  const mounted = await mount(carriedPage, emptyDocument);
  await settle();
  return mounted;
}

test("3.40: a carried page draws the bar only and submits the carried drafts, confirmed", async () => {
  const {hook, root, dataModel} = await carry();
  assert.equal(root.querySelector("article.page"), null, "no pages");
  assert.equal(root.querySelector(".am-badge"), null, "no pending tag");
  assert.match(root.querySelector("a.doc-secondary").textContent, /Previous: Check details/);
  assert.equal(dataModel.get("/ui/document/agreement").values.client.state, "reviewed");

  submitButton(root).click();
  await settle();
  assert.equal(dialogOf(root).title, "Generate with 8 values not reviewed?", "the carried values waiting");
  dialogOf(root).confirm();
  await settle();
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(call.name, "document_submit");
  assert.equal(call.context.confirmed, true);
  assert.equal(call.context.draft.values.client.state, "reviewed");

  await outcome(hook, {kind: "success"});
  assert.equal(carriedStore.read(carryKey), null, "a successful submit clears what was carried");
});

test("3.40: a refused submit keeps its messages with the carried drafts", async () => {
  const {hook, root, dataModel} = await carry(reviewedDraft());
  submitButton(root).click();
  await settle();
  dataModel.set("/ui/document_check/agreement", {errors: {fee: "is too high"}, rowErrors: {}, totals: {}});
  await outcome(hook, {kind: "error", code: "VALIDATION_FAILED"});
  assert.equal(carriedStore.read(carryKey).check.errors.fee, "is too high");
  carriedStore.clear(carryKey);
});

test("3.40: a carried page with nothing carried disables its submit", async () => {
  carriedStore.clear(carryKey);
  const {root} = await mount(carriedPage, emptyDocument);
  await settle();
  assert.equal(submitButton(root).disabled, true);
});

test("3.40: on a carried page the way back keeps the drafts; leaving asks, and discard drops them", async () => {
  const {element, root} = await carry();
  assert.equal(element.dirty(), true, "the carried values are unsaved");

  const back = root.querySelector("a.doc-secondary");
  back.addEventListener("click", (event) => event.preventDefault(), {once: true});
  back.click();
  await settle();
  assert.equal(element.dialog(), null, "going back to the document does not ask");
  assert.ok(carriedStore.read(carryKey), "and keeps what was carried");

  element._amCarrying = false;
  const link = watchedLink();
  link.click();
  await settle();
  assert.equal(element.dialog(), "leave");
  assert.equal(link.followed, 0);
  dialogOf(root).confirm();
  await settle();
  assert.equal(link.followed, 1);
  assert.equal(carriedStore.read(carryKey), null, "discard drops what was carried");
  document.body.replaceChildren();
});

// --- 3.33: the document's title in its label -------------------------------------

test("%{title} in the label is the title block as it stands, nothing without one", () => {
  const titled = {
    label: "%{title} · Click any value to edit it",
    document: {blocks: [{kind: "title", runs: [{text: "Agreement with "}, {field: "client"}]}], fields: {client: {label: "Client"}}},
    draft: {values: {client: {text: "Acme", state: "typed"}}},
  };
  assert.equal(documentLabel(titled), "Agreement with Acme · Click any value to edit it");
  assert.equal(documentLabel({...titled, draft: {}}), "Agreement with [Client] · Click any value to edit it");
  assert.equal(documentLabel({...titled, document: {blocks: []}}), "· Click any value to edit it");
  assert.equal(documentLabel({label: "Service agreement", document: documentOf(), draft: draftOf()}), "Service agreement");
  // The working dialog's %{title} never reads the placeholder back.
  assert.equal(documentTitle({...titled, document: {blocks: []}}), "· Click any value to edit it");
  assert.equal(documentTitle(titled), "Agreement with Acme");
});

test("the header bar names the document, and follows its title", async () => {
  const {root, dataModel} = await mount({...fixture.component, label: "%{title} · Click any value to edit it"});
  const bar = () => root.querySelector(".doc-bar");
  assert.equal(bar().textContent.trim(), "Service agreement · Click any value to edit it");
  assert.equal(root.querySelector("section").getAttribute("aria-label"), "Service agreement · Click any value to edit it");

  const document = documentOf();
  document.blocks[0] = {kind: "title", runs: [{text: "Lease renewal"}]};
  dataModel.set("/document/agreement", document);
  await settle();
  assert.equal(bar().textContent.trim(), "Lease renewal · Click any value to edit it");
});
