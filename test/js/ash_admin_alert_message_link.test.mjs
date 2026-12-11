// Admin catalog 3.42: a link inside an alert's message. The alertBanner's
// messageLink carries the words around the link and binds the link's words
// and address to the record; the stock element draws one paragraph with the
// link inline, plain words when the record has no address, and never
// follows a script address. The alert's own linkHref/linkLabel link stays.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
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

let surfaceCount = 0;

async function mountAlert(alert, record) {
  const surfaceId = `link${++surfaceCount}`;
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId,
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["filled"]},
          {id: "filled", component: "alertBanner", variant: "ai", layout: "inline", ...alert},
        ],
        dataModel: {detail: {d: record}, ui: {feedback: feedback()}},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface(surfaceId);
  await settle();
  return element;
}

const messageLink = (extra = {}) => ({
  before: "Filled in from the ",
  label: {"@path": "/detail/d/title"},
  href: {"@path": "/detail/d/url"},
  after: " request.",
  ...extra,
});

test("the link is drawn inline, between the words around it, in a new tab", async () => {
  const element = await mountAlert(
    {title: "These values were filled in for you", messageLink: messageLink({newTab: true})},
    {title: "Spring audit", url: "/requests/7"},
  );
  const message = deep(element, ".alert-message");
  assert.equal(message.textContent.replace(/\s+/g, " ").trim(), "Filled in from the Spring audit request.");

  const link = message.querySelector("a[data-a2ui-message-link]");
  assert.ok(link, "the link sits inside the message");
  assert.equal(link.getAttribute("href"), "/requests/7");
  assert.equal(link.textContent.trim(), "Spring audit");
  assert.equal(link.getAttribute("target"), "_blank");
  assert.equal(link.getAttribute("rel"), "noopener noreferrer");
});

test("without newTab the link opens in place", async () => {
  const element = await mountAlert({messageLink: messageLink()}, {title: "Spring audit", url: "/requests/7"});
  const link = deep(element, "a[data-a2ui-message-link]");
  assert.equal(link.hasAttribute("target"), false);
  assert.equal(link.hasAttribute("rel"), false);
});

test("a record with no address draws the link's words plain", async () => {
  const element = await mountAlert({messageLink: messageLink({newTab: true})}, {title: "Spring audit", url: ""});
  const message = deep(element, ".alert-message");
  assert.equal(message.querySelector("a"), null);
  assert.equal(message.textContent.replace(/\s+/g, " ").trim(), "Filled in from the Spring audit request.");
});

test("a script address is never followed", async () => {
  for (const url of ["javascript:alert(1)", " JavaScript:alert(1)", "data:text/html,x", "vbscript:x"]) {
    const element = await mountAlert({messageLink: messageLink()}, {title: "Spring audit", url});
    const message = deep(element, ".alert-message");
    assert.equal(message.querySelector("a"), null, `${url} is not a link`);
    assert.match(message.textContent, /Spring audit/);
  }
});

test("the alert's own link stays a separate link after the message", async () => {
  const element = await mountAlert(
    {
      messageLink: messageLink(),
      linkHref: {"@path": "/detail/d/more"},
      linkLabel: {"@path": "/detail/d/more_label"},
    },
    {title: "Spring audit", url: "/requests/7", more: "#notes", more_label: "Go to notes"},
  );
  const links = [];
  const alert = deep(element, ".alert");
  for (const a of alert.querySelectorAll("a")) links.push([a.textContent.trim(), a.getAttribute("href")]);
  assert.deepEqual(links, [
    ["Spring audit", "/requests/7"],
    ["Go to notes", "#notes"],
  ]);
});

test("a literal message still draws as before", async () => {
  const element = await mountAlert({message: "Check the values before you go on."}, {});
  assert.equal(deep(element, ".alert-message").textContent.trim(), "Check the values before you go on.");
});
