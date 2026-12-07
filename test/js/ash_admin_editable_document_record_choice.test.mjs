// The admin catalog's editableDocument (3.24): a value that is a choice of
// records, drawn from the encoder's own output
// (test/fixtures/editable_document/record_choice.json, pinned by
// record_choice_test.exs). The element offers the options the server read,
// searches on the server when the choice is searchable (narrows by label
// when it is not), and drafts the picked option's value and label; the
// server checks the value.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, adminCatalog, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readJson} from "./support.mjs";

const {choiceOptions, documentView, holeOf, keepChoice, reviewHole, searchSpec} = adminCatalog;

const fixture = readJson("test/fixtures/editable_document/record_choice.json");
const draftOf = () => structuredClone(fixture.dataModel.ui.document.order);
const site = {field: "site_id"};
const service = {rows: "lines", key: "r0", column: "service_id"};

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

const holes = (view) =>
  view.pages.flat().flatMap((block) =>
    block.kind === "rows" ? block.rows.rows.flatMap((row) => row.cells) : block.runs.filter((run) => run.hole).map((run) => run.hole),
  );

// --- the pure helpers -----------------------------------------------------------

test("a record choice's hole carries its value, its options and whether it is searched", () => {
  const view = documentView({...fixture.component, document: fixture.dataModel.document.order, draft: draftOf(), check: {}});
  const [siteHole, , serviceHole] = holes(view);
  assert.equal(siteHole.kind, "record");
  assert.equal(siteHole.text, "North Tower");
  assert.equal(siteHole.value, "site-north");
  assert.equal(siteHole.searchable, true);
  assert.deepEqual(siteHole.options.map((option) => option.label), ["Harbour Point", "North Tower"]);
  assert.equal(serviceHole.choice, "lines.service_id");
  assert.equal(serviceHole.searchable, false);
  assert.equal(view.noOptionsLabel, "No matches");
  // a value of another kind carries none of it
  assert.equal(holes(view)[1].options, undefined);
});

test("a picked option is typed with its label and value; reviewing keeps the value", () => {
  const draft = draftOf();
  const picked = keepChoice(draft, site, {label: "Harbour Point", value: "site-harbour"});
  assert.deepEqual(holeOf(picked, site), {text: "Harbour Point", state: "typed", value: "site-harbour"});
  assert.equal(keepChoice(picked, site, {label: "Harbour Point", value: "site-harbour"}), picked);
  assert.deepEqual(holeOf(keepChoice(picked, site, null), site), {text: "", state: "empty"});
  assert.deepEqual(holeOf(reviewHole(draft, site), site), {text: "North Tower", state: "reviewed", value: "site-north"});
});

test("an unsearched choice narrows by label; a searched one shows the server's list", () => {
  const unsearched = {searchable: false, options: [{label: "Salt", value: "a"}, {label: "Snow removal", value: "b"}]};
  assert.deepEqual(choiceOptions(unsearched, "SNOW").map((option) => option.value), ["b"]);
  assert.equal(choiceOptions(unsearched, "").length, 2);
  assert.equal(choiceOptions({...unsearched, searchable: true}, "snow").length, 2);
});

test("the search envelope adds the choice's key and the text", () => {
  assert.deepEqual(searchSpec(fixture.component, "site_id", "nor", "cat"), {
    name: "option_search",
    context: {document: "order", field: "site_id", search: "nor"},
    catalogId: "cat",
  });
  assert.equal(searchSpec({}, "site_id", "nor", "cat"), null);
});

// --- the element ----------------------------------------------------------------

async function mount() {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "work_order_document",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: [fixture.component.id]},
          fixture.component,
        ],
        dataModel: {...structuredClone(fixture.dataModel), ui: {...structuredClone(fixture.dataModel.ui), feedback: {kind: "", message: ""}}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("work_order_document");
  await settle();
  const element = deep(surface, "ash-admin-editable-document");
  assert.ok(element, "the document renders");
  const dataModel = hook.processor.getSurface("work_order_document").dataModel;
  return {hook, element, root: element.renderRoot, dataModel};
}

const hole = (root, key) => root.querySelector(`[data-a2ui-hole="${key}"]`);
const open = async (root, key) => {
  hole(root, key).querySelector("[data-a2ui-hole-value]").click();
  await settle();
  return hole(root, key).querySelector('input[role="combobox"]');
};

test("a record choice opens as a combobox over its options, and a pick is checked", async () => {
  const {hook, root, dataModel} = await mount();
  assert.match(hole(root, "field:site_id").textContent, /North Tower/);
  const before = sent(hook).length;

  const input = await open(root, "field:site_id");
  assert.ok(input, "editing draws a combobox");
  const options = [...hole(root, "field:site_id").querySelectorAll('[role="option"]')];
  assert.deepEqual(options.map((option) => option.textContent.trim()), ["Harbour Point", "North Tower"]);
  assert.equal(input.getAttribute("aria-activedescendant"), options[0].id);

  input.dispatchEvent(new KeyboardEvent("keydown", {key: "ArrowDown", bubbles: true}));
  await settle();
  input.dispatchEvent(new KeyboardEvent("keydown", {key: "ArrowUp", bubbles: true}));
  await settle();
  options[0].dispatchEvent(new MouseEvent("mousedown", {bubbles: true, cancelable: true}));
  await settle();

  assert.deepEqual(dataModel.get("/ui/document/order").values.site_id, {text: "Harbour Point", state: "typed", value: "site-harbour"});
  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(sent(hook).length, before + 1);
  assert.equal(call.name, "document_check");
  assert.equal(call.context.draft.values.site_id.value, "site-harbour");
  assert.equal(hole(root, "field:site_id").querySelector('input[role="combobox"]'), null);
});

test("typing in a searched choice asks the server; its answer is the list", async () => {
  const {hook, root, dataModel} = await mount();
  const input = await open(root, "field:site_id");
  const before = sent(hook).length;
  input.value = "harb";
  input.dispatchEvent(new Event("input", {bubbles: true}));
  await new Promise((resolve) => setTimeout(resolve, 300));
  await settle();

  const call = sent(hook).at(-1).callAgentFunction.callFunction.args;
  assert.equal(sent(hook).length, before + 1, "one search after the pause");
  assert.equal(call.name, "option_search");
  assert.deepEqual(call.context, {document: "order", field: "site_id", search: "harb"});

  // the server's answer, as the hook applies it
  hook.processMessages([
    {version: "1.0", updateDataModel: {surfaceId: "work_order_document", path: "/document/order/choices/site_id", value: [{label: "Harbour Point", value: "site-harbour"}]}},
  ]);
  await settle();
  const options = [...hole(root, "field:site_id").querySelectorAll('[role="option"]')];
  assert.deepEqual(options.map((option) => option.textContent.trim()), ["Harbour Point"]);

  input.dispatchEvent(new KeyboardEvent("keydown", {key: "Enter", bubbles: true}));
  await settle();
  assert.equal(dataModel.get("/ui/document/order").values.site_id.value, "site-harbour");
});

test("an unsearched choice narrows by label without the server; no match says so", async () => {
  const {hook, root} = await mount();
  const input = await open(root, "rows:lines:r0:service_id");
  const before = sent(hook).length;
  input.value = "zzz";
  input.dispatchEvent(new Event("input", {bubbles: true}));
  await new Promise((resolve) => setTimeout(resolve, 300));
  await settle();
  assert.equal(sent(hook).length, before, "nothing is sent");
  const cell = hole(root, "rows:lines:r0:service_id");
  assert.equal(cell.querySelectorAll('[role="option"]').length, 0);
  assert.match(cell.textContent, /No matches/);

  input.value = "snow";
  input.dispatchEvent(new Event("input", {bubbles: true}));
  await settle();
  assert.deepEqual([...cell.querySelectorAll('[role="option"]')].map((option) => option.textContent.trim()), ["Snow removal"]);
});

test("Escape closes the choice and keeps the value", async () => {
  const {hook, root, dataModel} = await mount();
  const input = await open(root, "field:site_id");
  const before = sent(hook).length;
  input.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
  await settle();
  assert.equal(dataModel.get("/ui/document/order").values.site_id.value, "site-north");
  assert.equal(sent(hook).length, before);
  assert.equal(hole(root, "field:site_id").querySelector('input[role="combobox"]'), null);
});
