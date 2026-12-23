// Admin catalog 3.53: the receiptDrawer element and the button that opens it.
// What it draws from a bound state, also a malformed one: never more than the
// state says is known. What opens, closes and gives back the focus in a real
// browser is in storybook/stories/components/receipt_drawer.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readReceipt, receiptAddress} from "../../priv/js/ash_admin_receipt.js";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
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

const row = (kind, text, more = {}) => ({kind, label: kind, text, ...more});
const RECEIPT = {
  status: "complete",
  address: "score/1",
  subject: "Score of case 1",
  notices: [],
  cut: "",
  steps: [
    {title: "Score", mark: "admitted", gap: "", rows: [row("value", "72", {state: "value"}), row("mark", "Admitted")]},
    {title: "Income", mark: "proposed", gap: "", rows: [row("mark", "Proposed"), row("fact", "Ana")]},
  ],
};

test("readReceipt keeps only what can be drawn", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {status: "fine"}, {...RECEIPT, status: ""}]) {
    assert.equal(readReceipt(value), null, JSON.stringify(value));
  }
  const bare = readReceipt({status: "none"});
  assert.deepEqual([bare.address, bare.subject, bare.cut, bare.notices, bare.steps], ["", "", "", [], []]);

  const steps = [null, "x", {}, {title: "A", rows: [null, {}, row("fact", " ")]}];
  assert.deepEqual(
    readReceipt({...RECEIPT, steps}).steps.map(({title, mark, rows}) => [title, mark, rows.length]),
    [["", "unknown", 0], ["A", "unknown", 0]],
  );
});

test("a step with a gap, or a mark that is not known, is unknown", () => {
  const mark = (step) => readReceipt({...RECEIPT, steps: [step]}).steps[0].mark;
  assert.equal(mark({title: "A", mark: "admitted", gap: ""}), "admitted");
  assert.equal(mark({title: "A", mark: "proposed"}), "proposed");
  assert.equal(mark({title: "A", mark: "conflicting"}), "conflicting");
  assert.equal(mark({title: "A", mark: "admitted", gap: "erased"}), "unknown");
  for (const odd of ["certain", "", null, undefined, 1, "Admitted"]) assert.equal(mark({title: "A", mark: odd}), "unknown");
});

test("there is a button only for an address that is a text", () => {
  const entry = {label: "Receipt", action: "context_select", context: {}};
  assert.equal(receiptAddress(entry, "score/1"), "score/1");
  for (const none of [undefined, null, "", "  ", 7, {}, []]) assert.equal(receiptAddress(entry, none), "");
  for (const none of [undefined, null, "x", {}, {action: 1}]) assert.equal(receiptAddress(none, "score/1"), "");
});

const CONTEXTS = {"@path": "/context"};

async function mount({receipt = RECEIPT, presentation = "pane", addresses = [{address: "score/1"}]} = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  const path = "/detail/case/_receipt_score/0/address";
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["score", "cases", "why"]},
          {
            id: "score",
            component: "fieldDisplay",
            label: "Score",
            value: {"@path": "/detail/case/score"},
            receipt: {
              label: "Receipt for Score",
              action: "context_select",
              context: {context: "receipt", value: {"@path": path}, contexts: CONTEXTS},
            },
            receiptAddress: {"@path": path},
          },
          {
            id: "cases",
            component: "dataGrid",
            label: "Cases",
            rowId: "id",
            rows: {"@path": "/records"},
            rowActions: [],
            children: [],
            columns: [
              {
                label: "Score",
                path: "score",
                receipt: {
                  label: "Receipt for Score",
                  action: "context_select",
                  context: {context: "receipt", value: {"@path": "_receipt_score/0/address"}, contexts: CONTEXTS},
                },
                receiptAddress: {path: "_receipt_score/0/address"},
              },
            ],
          },
          {
            id: "why",
            component: "receiptDrawer",
            label: "Where this came from",
            receipt: {"@path": "/receipt/why"},
            presentation,
            closeAction: {label: "Close", action: "context_clear", context: {context: "receipt", contexts: CONTEXTS}},
          },
        ],
        dataModel: {
          receipt: {why: receipt},
          context: {receipt: {value: ""}},
          detail: {case: {score: 72, _receipt_score: addresses}},
          records: [
            {id: "a", score: 1, _receipt_score: [{address: "score/a"}]},
            {id: "b", score: 2, _receipt_score: []},
          ],
        },
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const at = (tag) => deep(element, tag)?.renderRoot;
  return {
    hook,
    drawer: at("ash-admin-receipt-drawer"),
    field: at("ash-admin-field-display"),
    grid: at("ash-admin-data-grid"),
  };
}

const calls = (hook) =>
  sent(hook).map(({callAgentFunction}) => {
    const {name, context} = callAgentFunction.callFunction.args;
    return {name, context};
  });

const words = (root) => root.textContent.replace(/\s+/g, " ").trim();
const BUTTON = "[data-a2ui-action='context_select'] button";

test("the steps, with the mark of each in words", async () => {
  const {drawer} = await mount();
  const steps = [...drawer.querySelectorAll("li.step")];
  assert.deepEqual(steps.map((step) => step.dataset.mark), ["admitted", "proposed"]);
  assert.match(words(steps[0]), /Score 72 Admitted/);
  assert.match(words(steps[1]), /Income Proposed/);
});

test("a state that cannot be read is said to be one", async () => {
  for (const receipt of [null, "x", {status: "fine"}]) {
    const {drawer} = await mount({receipt});
    assert.match(words(drawer), /This receipt could not be read\./);
    assert.equal(drawer.querySelector("section").dataset.status, "failed");
  }
});

test("notices and the cut are drawn whatever the status is", async () => {
  for (const status of ["complete", "incomplete", "failed", "none"]) {
    const {drawer} = await mount({receipt: {...RECEIPT, status, notices: [{text: "Something."}], cut: "It stops."}});
    assert.match(words(drawer), /Something\./);
    assert.match(words(drawer), /It stops\./);
  }
});

test("the mark's word is Unknown when a step claims more than it has", async () => {
  const steps = [{title: "A", mark: "admitted", gap: "erased", rows: [row("mark", "Admitted"), row("gap", "Erased.")]}];
  const {drawer} = await mount({receipt: {...RECEIPT, steps}});
  assert.match(words(drawer.querySelector("li.step")), /^A Unknown Erased\.$/);
});

test("a drawer is there while a value is chosen", async () => {
  assert.equal((await mount({presentation: "drawer", receipt: {status: "none"}})).drawer.querySelector("dialog"), null);
  assert.ok((await mount({presentation: "drawer"})).drawer.querySelector("dialog"));
});

test("closing sends the close action", async () => {
  const {hook, drawer} = await mount();
  drawer.querySelector("button").click();
  await settle();
  assert.deepEqual(calls(hook), [
    {name: "context_clear", context: {context: "receipt", contexts: {receipt: {value: ""}}}},
  ]);
});

test("the button beside a value chooses its address", async () => {
  const {hook, field} = await mount();
  const button = field.querySelector(BUTTON);
  assert.equal(words(button), "Receipt for Score");
  button.click();
  await settle();
  assert.equal(button.disabled, false);
  assert.deepEqual(calls(hook), [
    {name: "context_select", context: {context: "receipt", value: "score/1", contexts: {receipt: {value: ""}}}},
  ]);
  for (const addresses of [[], null, [{address: ""}]]) {
    assert.equal((await mount({addresses})).field.querySelector(BUTTON), null);
  }
});

test("a row's button chooses the row's address, and a row without one has none", async () => {
  const {hook, grid} = await mount();
  const buttons = [...grid.querySelectorAll(`table ${BUTTON}`)];
  assert.equal(buttons.length, 1);
  buttons[0].click();
  await settle();
  assert.equal(calls(hook)[0].context.value, "score/a");
});
