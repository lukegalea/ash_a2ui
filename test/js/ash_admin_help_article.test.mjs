// The admin catalog's helpArticle (3.21), drawn from the en and fr fixtures
// (test/fixtures/help_article): an article over an ordered list, each figure
// a <figure> with its alt text and caption, each note an aside of its kind,
// and no word the server did not send. showMe sends its action as an
// ashAction and does nothing else.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, adminCatalog, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent, tick} from "./harness.mjs";
import {readJson} from "./support.mjs";
import {ASH_A2UI_CATALOG_ID} from "../../priv/js/ash_a2ui_protocol.js";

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

async function mount(article) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "guide",
        catalogId: admin.id,
        components: [article],
        dataModel: {page: {surface: "projects"}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface("guide");
  await settle();
  const element = deep(surface, "ash-admin-help-article");
  assert.ok(element, "the article renders");
  const root = element.renderRoot;
  assert.ok(root.querySelector("article"), "it draws an article");
  return {hook, element, root};
}

// The words the server sent: every string in the article but its addresses
// and action.
function words(article) {
  const out = [article.title, article.goal, article.outcome, article.proof, article.showMe?.label];
  for (const step of article.steps) {
    out.push(step.actor, ...step.text.flat().map((run) => run.text));
    for (const figure of step.figures || []) out.push(figure.caption);
    for (const note of step.notes || []) out.push(note.label, note.text);
  }
  return out.filter((word) => typeof word === "string");
}

// The text nodes the article draws, trimmed, blanks left out.
function drawnTexts(root) {
  const texts = [];
  const walk = (node) => {
    if (node.nodeType === Node.TEXT_NODE) {
      const text = node.textContent.trim();
      if (text) texts.push(text);
    }
    for (const child of [...(node.shadowRoot?.childNodes ?? []), ...node.childNodes]) walk(child);
  };
  walk(root);
  return texts;
}

const paragraphText = (p) => p.textContent.replace(/\s+/g, " ").trim();

// A host's list reset reaches an article drawn in light DOM, and a flex item is no
// list item: either one takes the step numbers away.
test("a step stays a list item under a list reset, so its number is drawn", async () => {
  const {element} = await mount(readJson("test/fixtures/help_article/en.json"));
  const css = [element.constructor.styles].flat(Infinity).map((sheet) => sheet.cssText ?? "").join("\n");

  assert.match(css, /\.help-steps\s*\{[^}]*list-style:\s*decimal/);
  assert.match(css, /\.help-step\s*\{[^}]*display:\s*list-item/);
});

for (const locale of ["en", "fr"]) {
  const article = readJson(`test/fixtures/help_article/${locale}.json`);

  test(`the ${locale} article draws its steps as an ordered list`, async () => {
    const {root} = await mount(article);

    assert.equal(root.querySelector("h2").textContent.trim(), article.title);
    assert.equal(root.querySelector(".help-goal").textContent.trim(), article.goal);

    const items = [...root.querySelectorAll("ol > li")];
    assert.deepEqual(
      items.map((li) => li.getAttribute("value")),
      article.steps.map((step) => String(step.number)),
    );

    items.forEach((li, index) => {
      const step = article.steps[index];
      assert.equal(li.querySelector(".help-actor").textContent.trim(), step.actor);
      const paragraphs = [...li.querySelectorAll(".help-text > p")];
      assert.deepEqual(
        paragraphs.map(paragraphText),
        step.text.map((runs) => runs.map((run) => run.text).join("").replace(/\s+/g, " ").trim()),
      );
      assert.deepEqual(
        [...li.querySelectorAll("strong")].filter((s) => s.closest(".help-text")).map((s) => s.textContent),
        step.text.flat().filter((run) => run.strong).map((run) => run.text),
      );
    });

    const [figure] = article.steps[0].figures;
    const drawn = items[0].querySelector("figure");
    const img = drawn.querySelector("img");
    assert.equal(img.getAttribute("src"), figure.src);
    assert.equal(img.getAttribute("alt"), figure.alt);
    assert.equal(img.getAttribute("width"), String(figure.width));
    assert.equal(img.getAttribute("height"), String(figure.height));
    assert.equal(drawn.querySelector("figcaption").textContent.trim(), figure.caption);

    const notes = [...items[1].querySelectorAll("aside")];
    assert.deepEqual(
      notes.map((aside) => aside.getAttribute("data-kind")),
      article.steps[1].notes.map((note) => note.kind),
    );
    notes.forEach((aside, index) => {
      const note = article.steps[1].notes[index];
      assert.equal(aside.getAttribute("role"), "note");
      assert.equal(aside.querySelector("strong")?.textContent ?? null, note.label ?? null);
      assert.ok(aside.textContent.includes(note.text));
    });

    assert.equal(root.querySelector(".help-outcome").textContent.trim(), article.outcome);
    assert.equal(root.querySelector(".help-proof").textContent.trim(), article.proof);
    const button = root.querySelector("[data-a2ui-action=show_tour] button");
    assert.equal(button.textContent.trim(), article.showMe.label);
  });

  test(`the ${locale} article draws no word the server did not send`, async () => {
    const {root} = await mount(article);
    // A paragraph's runs are text nodes of their own: each is one the server sent.
    const sentWords = new Set(words(article).map((word) => word.trim()));
    const drawn = drawnTexts(root);
    assert.ok(drawn.length > 0);
    for (const text of drawn) assert.ok(sentWords.has(text), `drew "${text}"`);
  });
}

test("showMe sends its action as an ashAction and does nothing else", async () => {
  const article = readJson("test/fixtures/help_article/en.json");
  const {hook, root} = await mount(article);
  const opened = [];
  const onOpen = (event) => opened.push(event);
  window.addEventListener(adminCatalog.OPEN_SURFACE_EVENT, onOpen);
  const before = root.querySelector("article").outerHTML;
  const page = structuredClone(hook.processor.getSurface("guide").dataModel.get("/page"));
  const href = window.location.href;

  root.querySelector("[data-a2ui-action=show_tour] button").click();
  await tick();
  await settle();
  window.removeEventListener(adminCatalog.OPEN_SURFACE_EVENT, onOpen);

  const messages = sent(hook);
  assert.equal(messages.length, 1, "one message");
  assert.deepEqual(messages[0].callAgentFunction.callFunction, {
    "@call": "ashAction",
    catalogId: ASH_A2UI_CATALOG_ID,
    args: {
      name: "show_tour",
      sourceComponentId: "root",
      context: {guide: "archive_project", surface: "projects"},
    },
  });
  assert.deepEqual(opened, [], "no surface is opened");
  assert.equal(window.location.href, href, "no navigation");
  assert.deepEqual(hook.processor.getSurface("guide").dataModel.get("/page"), page, "the page data is untouched");
  assert.equal(root.querySelector("article").outerHTML, before, "the article is drawn as it was");
});

test("without showMe there is no button", async () => {
  const {showMe: _showMe, ...article} = readJson("test/fixtures/help_article/en.json");
  const {hook, root} = await mount(article);
  assert.equal(root.querySelector("button"), null);
  assert.equal(root.querySelector("[data-a2ui-action]"), null);
  assert.deepEqual(sent(hook), []);
});

test("a figure without alt text and a note of an unknown kind are not drawn", async () => {
  const article = readJson("test/fixtures/help_article/en.json");
  delete article.steps[0].figures[0].alt;
  article.steps[1].notes[0].kind = "danger";
  const {root} = await mount(article);

  assert.equal(root.querySelector("img"), null, "no image without its alt text");
  assert.equal(root.querySelector("figure"), null);
  assert.deepEqual(
    [...root.querySelectorAll("aside")].map((aside) => aside.getAttribute("data-kind")),
    ["tip", "info"],
  );
});
