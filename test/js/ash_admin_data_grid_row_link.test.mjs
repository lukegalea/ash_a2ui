// 3.32: dataGrid's rowLink, a secondary link in each row ("Preview"), drawn
// before the row's primary action, its address read off the row.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {feedback} from "../../priv/js/ash_a2ui_protocol.js";
import {CELL_ICONS, rowLinkHref} from "../../priv/js/ash_admin_tokens.js";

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

async function mountGrid(rowLink) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["grid"]},
          {
            id: "grid",
            component: "dataGrid",
            columns: [{label: "Template", path: "name"}],
            rows: {"@path": "/records"},
            rowId: "id",
            rowActions: [],
            rowLink,
            rowClick: {
              label: "Select",
              action: "context_select",
              context: {value: {"@path": "id"}},
              inline: true,
            },
          },
        ],
        dataModel: {
          records: [
            {id: "t1", name: "Service agreement", _row_link_href: "/templates/t1"},
            {id: "t2", name: "Snow removal", _row_link_href: ""},
            {id: "t3", name: "Odd", _row_link_href: " javascript:alert(1)"},
          ],
          ui: {feedback: feedback()},
        },
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const grid = deep(element, "ash-admin-data-grid");
  assert.ok(grid, "the grid renders");
  return grid;
}

const link = {label: "Preview", hrefPath: "_row_link_href", icon: "eye", newTab: true};

test("each row links to its own address, before its primary action", async () => {
  const grid = await mountGrid(link);
  const row = grid.renderRoot.querySelector('tr[data-a2ui-row-id="t1"]');
  const anchor = row.querySelector("a[data-a2ui-row-link]");

  assert.ok(anchor, "the link is drawn");
  assert.equal(anchor.textContent.trim(), "Preview");
  assert.equal(anchor.getAttribute("href"), "/templates/t1");
  assert.equal(anchor.getAttribute("target"), "_blank");
  assert.equal(anchor.getAttribute("rel"), "noopener noreferrer");
  assert.equal(anchor.querySelector("svg path").getAttribute("d"), CELL_ICONS.eye.join(" "));

  // its cell comes right before the primary action's
  const cells = [...row.children].map((cell) => cell.className);
  assert.deepEqual(cells.slice(-2), ["cell-link", "cell-primary"]);
  // the header names the column for readers
  const headers = [...grid.renderRoot.querySelectorAll("thead th")].map((th) => th.textContent.trim());
  assert.deepEqual(headers.slice(-2), ["Preview", "Select"]);
});

test("a row with no address, or a script address, draws no link", async () => {
  const grid = await mountGrid(link);
  for (const id of ["t2", "t3"]) {
    const row = grid.renderRoot.querySelector(`tr[data-a2ui-row-id="${id}"]`);
    assert.equal(row.querySelector("a[data-a2ui-row-link]"), null, id);
    assert.ok(row.querySelector("td.cell-link"), "the cell stays, so the columns line up");
  }
});

test("without newTab or icon, a plain same-tab link", async () => {
  const grid = await mountGrid({label: "Open", hrefPath: "_row_link_href"});
  const anchor = grid.renderRoot.querySelector('tr[data-a2ui-row-id="t1"] a[data-a2ui-row-link]');
  assert.equal(anchor.getAttribute("target"), null);
  assert.equal(anchor.getAttribute("rel"), null);
  assert.equal(anchor.querySelector("svg"), null);
});

test("the narrow layout's card draws it before the primary action", async () => {
  const grid = await mountGrid(link);
  const actions = grid.renderRoot.querySelector('.grid-cards [data-a2ui-row-id="t1"] .card-actions');
  const first = actions.firstElementChild;
  assert.equal(first.tagName, "A");
  assert.equal(first.getAttribute("href"), "/templates/t1");
});

test("no rowLink, no link column", async () => {
  const grid = await mountGrid(undefined);
  assert.equal(grid.renderRoot.querySelector("td.cell-link"), null);
});

test("rowLinkHref keeps addresses and drops script schemes", () => {
  assert.equal(rowLinkHref("/a/b"), "/a/b");
  assert.equal(rowLinkHref("https://example.com/x"), "https://example.com/x");
  assert.equal(rowLinkHref(""), "");
  assert.equal(rowLinkHref(null), "");
  assert.equal(rowLinkHref("JavaScript:alert(1)"), "");
  assert.equal(rowLinkHref("java\tscript:alert(1)"), "");
  assert.equal(rowLinkHref("data:text/html,x"), "");
});
