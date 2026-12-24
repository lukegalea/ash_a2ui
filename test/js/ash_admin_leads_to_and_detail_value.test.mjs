// Admin catalog 3.102: a page header's link that leads to an action is drawn
// as a button that is not available, with the action's reasons, while they
// say something against it, and is the link again when they say nothing; and
// a column's detail line takes its value ({value}, valuePath), as its caption
// does.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";
import {detailText} from "../../priv/js/ash_admin_tokens.js";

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
      createSurface: {surfaceId: "s1", catalogId: admin.id, components, dataModel: {...dataModel, ui: {feedback: feedback()}}},
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  return {hook, element};
}

const write = (hook, path, value) =>
  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path, value}}]);

// --- a link that leads to an action ------------------------------------------

// happy-dom has no popover: the reasons' place is the page's, and is not what is tested here.
HTMLElement.prototype.showPopover ??= function () {};
HTMLElement.prototype.hidePopover ??= function () {};

const refusal = {path: "_refused_send", label: "Not available now:", unknown: "Whether this can be done now is not known."};

const header = {
  context: "contract",
  path: "/detail/contract",
  title: "name",
  breadcrumbLabel: "Breadcrumb",
  breadcrumb: [],
  tags: [],
  meta: [],
  actions: [
    {name: "send", label: "Send for approval", variant: "primary", href: "send_url", visible: "_header_action_send", refusal},
    {name: "about", label: "About", variant: "secondary", href: "about_url"},
  ],
};

const reasons = ["3 fields still need review."];

async function mountHeader(record) {
  const {hook, element} = await mount(
    [{id: "root", component: "entityPage", title: "Contract", children: [], header}],
    {
      detail: {
        contract: {
          id: "c1",
          name: "Supply agreement",
          send_url: "/contracts/c1/send",
          about_url: "/contracts/c1",
          _header_action_send: true,
          _refused_send: reasons,
          ...record,
        },
      },
    },
  );
  const page = deep(element, "ash-admin-entity-page");
  assert.ok(page, "the page renders");
  return {hook, page, slot: () => page.renderRoot.querySelector("[data-a2ui-action='send']")};
}

test("a link whose action is refused is not available, has no address, and says why", async () => {
  const {hook, slot} = await mountHeader();

  const link = slot().querySelector("a");
  assert.equal(link.textContent.trim(), "Send for approval");
  assert.equal(link.hasAttribute("href"), false, "it leads nowhere while it is refused");
  assert.equal(link.getAttribute("aria-disabled"), "true");
  assert.equal(link.getAttribute("tabindex"), "0", "it stays in the tab order");

  const words = slot().querySelector(`#${link.getAttribute("aria-describedby")}`);
  assert.ok(words, "the link is described by its reasons");
  assert.match(words.textContent, /3 fields still need review\./);

  const before = sent(hook).length;
  const click = new MouseEvent("click", {bubbles: true, cancelable: true});
  link.dispatchEvent(click);
  const enter = new KeyboardEvent("keydown", {key: "Enter", bubbles: true, cancelable: true});
  link.dispatchEvent(enter);
  await settle();
  assert.equal(click.defaultPrevented && enter.defaultPrevented, true, "a press follows nothing");
  assert.equal(sent(hook).length, before, "a press sends nothing");
});

test("a link whose action nothing speaks against is the link, and the same element when a reason comes", async () => {
  const {hook, slot} = await mountHeader({_refused_send: []});
  const link = slot().querySelector("a");
  assert.equal(link.getAttribute("href"), "/contracts/c1/send");
  assert.equal(link.hasAttribute("aria-disabled"), false);
  const click = new MouseEvent("click", {bubbles: true, cancelable: true});
  link.addEventListener("click", (event) => event.preventDefault(), {once: true});
  link.dispatchEvent(click);

  // A reason that comes later refuses it, and it is the element it was, so that it keeps the focus.
  write(hook, "/detail/contract/_refused_send", reasons);
  await settle();
  assert.equal(slot().querySelector("a"), link);
  assert.equal(link.getAttribute("aria-disabled"), "true");
  assert.equal(link.hasAttribute("href"), false);

  write(hook, "/detail/contract/_refused_send", []);
  await settle();
  assert.equal(slot().querySelector("a"), link);
  assert.equal(link.getAttribute("href"), "/contracts/c1/send");
});

test("a refused link needs no address, and one that is not refused does", async () => {
  const {hook, slot} = await mountHeader({send_url: ""});
  assert.equal(slot().querySelector("a").getAttribute("aria-disabled"), "true");

  write(hook, "/detail/contract/_refused_send", []);
  await settle();
  assert.equal(slot(), null, "no address, no link");
});

test("a link that is not offered is not drawn, refused or not", async () => {
  const {slot} = await mountHeader({_header_action_send: false});
  assert.equal(slot(), null);
});

test("a link whose record says nothing readable is refused as not known", async () => {
  const {slot} = await mountHeader({_refused_send: undefined});
  const link = slot().querySelector("a");
  const words = slot().querySelector(`#${link.getAttribute("aria-describedby")}`);
  assert.match(words.textContent, /Whether this can be done now is not known\./);
});

test("a link that leads to no action is as it was", async () => {
  const {page} = await mountHeader();
  const link = page.renderRoot.querySelector("a[data-a2ui-action='about']");
  assert.equal(link.getAttribute("href"), "/contracts/c1");
});

// --- a detail line that takes its value --------------------------------------

test("{value} in a detail line is the value as it is, and a line without one is not drawn", () => {
  assert.equal(detailText("{value} approved", null, "1 of 2"), "1 of 2 approved");
  assert.equal(detailText("{value} approved", null, 3), "3 approved");
  assert.equal(detailText("{value} approved", null, ""), "");
  assert.equal(detailText("{value} approved", null, null), "");
  // A line without the placeholder is as it was, and so is one given no value.
  assert.equal(detailText("Circulating", null, "1 of 2"), "Circulating");
  assert.equal(detailText("{value} approved", null), "{value} approved");
  // Both placeholders.
  assert.equal(detailText("{value} · since {date}", "2026-12-01", "1 of 2").startsWith("1 of 2 · since "), true);
});

test("the grid fills a detail line's {value} from the row, beside the caption's", async () => {
  const rows = [
    {id: "r1", title: "Supply agreement", _detail_title: "{value} approved", approvals: "1 of 2", note: "Lease"},
    {id: "r2", title: "Lease", _detail_title: "{value} approved", approvals: "", note: ""},
    {id: "r3", title: "Draft", _detail_title: "", approvals: "0 of 2", note: ""},
  ];
  const {element} = await mount(
    [
      {id: "root", component: "Column", children: ["grid"]},
      {
        id: "grid",
        component: "dataGrid",
        columns: [
          {
            label: "Title",
            path: "title",
            detail: {path: "_detail_title", valuePath: "approvals"},
            caption: {path: "note", text: "About {value}"},
          },
        ],
        rows: {"@path": "/records"},
        rowId: "id",
      },
    ],
    {records: rows},
  );
  const grid = deep(element, "ash-admin-data-grid");
  const cell = (id, selector) => grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"] ${selector}`);

  assert.equal(cell("r1", ".am-cell-detail").textContent.trim(), "1 of 2 approved");
  assert.equal(cell("r1", ".am-cell-caption").textContent.trim(), "About Lease");
  assert.equal(cell("r2", ".am-cell-detail"), null, "a value that is empty draws no line");
  assert.equal(cell("r3", ".am-cell-detail"), null, "a row with no detail draws none");
});
