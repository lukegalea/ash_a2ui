// The splitView's focus handling, run against both DOM modes the catalog
// renders in (shadow: catalogs.mjs; light DOM: light_dom_catalogs.mjs —
// the upstream @a2ui/lit 0.15+ default). Three assertions: an activateOn
// edge below the wide breakpoint moves focus into the record panel; a tab
// click moves focus to that panel; ArrowRight moves focus to the next tab.

import test from "node:test";
import assert from "node:assert/strict";

export function splitFocusCases({mode, admin, mergedCatalog, mountHook}) {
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

  // The activeElement as the document sees it: walking down composed
  // shadow roots, the document or an enclosing shadow root holds the host.
  function composedActive() {
    let active = document.activeElement;
    while (active && active.shadowRoot && active.shadowRoot.activeElement) {
      active = active.shadowRoot.activeElement;
    }
    return active;
  }

  const COLUMNS = [
    {id: "layout_review_queue", name: "queue", label: "Queue", weight: 1, min: 280, expanded: false, collapse: false, childIds: ["queue_text"]},
    {id: "layout_review_record", name: "record", label: "The pair", weight: 2, min: 0, expanded: true, collapse: false, childIds: ["record_text"]},
    {id: "layout_review_evidence", name: "evidence", label: "Evidence", weight: 1, min: 280, expanded: false, collapse: true, childIds: ["evidence_text"]},
  ];

  async function mount({width = 360} = {}) {
    const hook = mountHook({catalogs: [mergedCatalog, admin]});
    hook.processMessages([
      {
        version: "1.0",
        createSurface: {
          surfaceId: "s1",
          catalogId: admin.id,
          components: [
            {id: "root", component: "Column", children: ["layout_review"]},
            {
              id: "layout_review",
              component: "splitView",
              columns: COLUMNS,
              activateOn: {"@path": "/context/word_ctx/value"},
              children: ["queue_text", "record_text", "evidence_text"],
            },
            {id: "queue_text", component: "Text", text: "queue section"},
            {id: "record_text", component: "Text", text: "record section"},
            {id: "evidence_text", component: "Text", text: "evidence section"},
          ],
          dataModel: {context: {word_ctx: {value: ""}}},
        },
      },
    ]);
    const element = document.createElement("a2ui-surface");
    document.body.replaceChildren(element);
    element.surface = hook.processor.getSurface("s1");
    await settle();
    const split = deep(element, "ash-admin-split-view");
    assert.ok(split, "the split view renders");
    Object.defineProperty(split, "clientWidth", {value: width, configurable: true});
    split.remode();
    await settle();
    return {hook, element, split};
  }

  const activePanel = (split) =>
    split.renderRoot.querySelector(`section[data-a2ui-tabpanel="${split.getAttribute("data-active")}"]`);

  test(`[${mode}] an activateOn edge moves focus into the expanded column's panel`, async () => {
    const {hook, split} = await mount();
    const model = hook.processor.getSurface("s1").dataModel;

    model.set("/context/word_ctx/value", "cand_1");
    await settle();

    const panel = activePanel(split);
    assert.equal(split.getAttribute("data-active"), "record");
    const focused = composedActive();
    assert.ok(
      focused === panel || focused?.getAttribute?.("role") === "tabpanel",
      `focus is the record panel, got ${focused?.tagName ?? String(focused)}`,
    );
  });

  test(`[${mode}] a tab click moves focus to that panel`, async () => {
    const {split} = await mount();
    split.renderRoot.querySelector("button[data-a2ui-tab='queue']").click();
    await settle();

    const panel = split.renderRoot.querySelector("section[data-a2ui-tabpanel='queue']");
    const focused = composedActive();
    assert.ok(panel && !panel.hidden);
    assert.ok(focused === panel || focused?.getAttribute?.("data-a2ui-tabpanel") === "queue");
  });

  test(`[${mode}] ArrowRight moves focus to the next tab`, async () => {
    const {split} = await mount();
    const tablist = split.renderRoot.querySelector("[role='tablist']");
    tablist.dispatchEvent(new KeyboardEvent("keydown", {key: "ArrowRight", bubbles: true, cancelable: true}));
    await settle();

    const focused = composedActive();
    assert.equal(focused?.getAttribute?.("data-a2ui-tab"), "evidence");
  });
}
