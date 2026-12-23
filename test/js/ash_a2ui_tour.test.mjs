// The tour player (priv/js/ash_a2ui_tour.js): anchors resolved through the
// manifest's locators (shadow flag included), Driver.js playing the steps, and
// the stop-with-a-marker cases. Driver.js itself runs here, under happy-dom;
// that it draws its stage around an element inside a Lit shadow root is
// measured in a browser by priv/js/probe/tour_probe.mjs.

import {register} from "node:module";
import "./dom.mjs";
import test from "node:test";
import assert from "node:assert/strict";

// priv/js imports `driver.js` as a host bundle would; it resolves from test/js.
register("./resolve_hooks.mjs", import.meta.url);

const {AshA2uiTour, playTour, resolveAnchor} = await import("../../priv/js/ash_a2ui_tour.js");

// A surface: a light-DOM button, a card with a shadow root holding a button and
// a nested shadow root holding another, and a list of rows (divs: happy-dom's table parsing is not under test).
function surface({rows = 2, hiddenRows = 0, duplicate = false} = {}) {
  document.body.replaceChildren();
  document.documentElement.lang = "en";

  const plain = document.createElement("button");
  plain.setAttribute("data-a2ui-action", "create");
  document.body.append(plain);

  const card = document.createElement("div");
  card.id = "card";
  const root = card.attachShadow({mode: "open"});
  root.innerHTML = `<button data-a2ui-field="/form/name">Name</button><div id="inner"></div>`;
  const inner = root.getElementById("inner").attachShadow({mode: "open"});
  inner.innerHTML = `<button data-a2ui-field="/form/deep">Deep</button>`;
  document.body.append(card);

  const table = document.createElement("div");
  const row = (id, hidden) => {
    const tr = document.createElement("div");
    tr.setAttribute("data-a2ui-row-id", id);
    if (hidden) tr.style.display = "none";
    tr.innerHTML = `<button data-a2ui-action="archive">x</button>`;
    table.append(tr);
  };
  for (let i = 0; i < hiddenRows; i++) row(`h${i}`, true);
  for (let i = 0; i < rows; i++) row(`r${i}`, false);
  document.body.append(table);

  if (duplicate) {
    const again = document.createElement("button");
    again.setAttribute("data-a2ui-action", "create");
    document.body.append(again);
  }
  return {plain, card, root, inner};
}

const anchor = (selector, extra = {}) => ({selector, shadow: false, row: null, ...extra});
const step = (name, a, extra = {}) => ({name, title: `Title ${name}`, body: [{type: "say", text: `Say ${name}`}], anchor: a, ...extra});
const tour = (steps, extra = {}) => ({journey: "j", surface: "s", locale: "en", steps, continues: null, ...extra});
const marker = () => document.querySelector("[data-a2ui-tour-error]");
const activeElement = () => document.querySelector(".driver-active-element") || deepActive();
function deepActive(root = document) {
  for (const node of root.querySelectorAll("*")) {
    if (node.classList.contains("driver-active-element")) return node;
    if (node.shadowRoot) {
      const found = deepActive(node.shadowRoot);
      if (found) return found;
    }
  }
  return null;
}
const deepActiveCount = (root = document) =>
  [...root.querySelectorAll("*")].reduce(
    (n, node) => n + (node.classList.contains("driver-active-element") ? 1 : 0) + (node.shadowRoot ? deepActiveCount(node.shadowRoot) : 0),
    0,
  );
const stop = (instance) => instance && instance.destroy();
// Identity checks: a failed assert.equal would try to print a happy-dom node.
// A resolution with its element replaced, so a failed deepEqual never prints a node.
const outcome = (anchor) => {
  const found = resolveAnchor(anchor);
  return found.element ? {...found, element: "an element"} : found;
};
const same = (actual, expected, note) => assert.ok(actual === expected, note || "not the same element");
// Driver.js hands the highlight over when its 400ms transition ends.
const settle = () => new Promise((resolve) => setTimeout(resolve, 450));

test("an anchor in the light DOM resolves to its one element", () => {
  const {plain} = surface();
  same(resolveAnchor(anchor("[data-a2ui-action='create']")).element, plain);
});

test("shadow: true finds elements inside nested shadow roots; shadow: false does not enter them", () => {
  const {root, inner} = surface();
  same(resolveAnchor(anchor("[data-a2ui-field='/form/name']", {shadow: true})).element, root.querySelector("button"));
  same(resolveAnchor(anchor("[data-a2ui-field='/form/deep']", {shadow: true})).element, inner.querySelector("button"));
  assert.deepEqual(outcome(anchor("[data-a2ui-field='/form/deep']", {shadow: false})), {error: "missing"});
});

test("no match is missing and several matches are ambiguous", () => {
  surface({duplicate: true});
  assert.deepEqual(outcome(anchor("[data-a2ui-action='nope']")), {error: "missing"});
  assert.deepEqual(outcome(anchor("[data-a2ui-action='create']")), {error: "ambiguous"});
});

test("a row anchor uses the first visible row that holds the control", () => {
  surface({rows: 2, hiddenRows: 1});
  const row = {selector: "[data-a2ui-row-id]", visible_only: true};
  const found = resolveAnchor(anchor("[data-a2ui-action='archive']", {row})).element;
  assert.equal(found.closest("[data-a2ui-row-id]").getAttribute("data-a2ui-row-id"), "r0");
  const rowItself = resolveAnchor(anchor(null, {row})).element;
  assert.equal(rowItself.getAttribute("data-a2ui-row-id"), "r0");
  const any = resolveAnchor(anchor(null, {row: {...row, visible_only: false}})).element;
  assert.equal(any.getAttribute("data-a2ui-row-id"), "h0");
});

test("a row anchor with no visible row is noRow; rows without the control are missing", () => {
  surface({rows: 0, hiddenRows: 1});
  const row = {selector: "[data-a2ui-row-id]", visible_only: true};
  assert.deepEqual(outcome(anchor("[data-a2ui-action='archive']", {row})), {noRow: true});
  surface({rows: 2});
  assert.deepEqual(outcome(anchor("[data-a2ui-action='other']", {row})), {error: "missing"});
});

test("two matches inside the chosen row are ambiguous", () => {
  surface({rows: 1});
  document.querySelector("[data-a2ui-row-id]").insertAdjacentHTML("beforeend", `<button data-a2ui-action="archive">y</button>`);
  const row = {selector: "[data-a2ui-row-id]", visible_only: true};
  assert.deepEqual(outcome(anchor("[data-a2ui-action='archive']", {row})), {error: "ambiguous"});
});

test("an absent anchor is a step with nothing to point at; a malformed one is invalid", () => {
  surface();
  assert.deepEqual(outcome(null), {element: null});
  for (const bad of [
    {},
    {selector: "", shadow: false, row: null},
    {selector: 3, shadow: false, row: null},
    {selector: "button", row: null},
    {selector: "button", shadow: "no", row: null},
    {selector: null, shadow: false, row: null},
    {selector: "button", shadow: false, row: "tr"},
    {selector: "button", shadow: false, row: {selector: "tr"}},
    {selector: "button", shadow: false, row: {selector: "", visible_only: true}},
    {selector: "button[", shadow: false, row: null},
    "button",
    [],
  ]) {
    assert.deepEqual(outcome(bad), {error: "invalid"}, JSON.stringify(bad));
  }
});

test("a tour highlights each anchor in order, light DOM and shadow roots alike", async () => {
  const {plain, root, inner} = surface();
  const instance = playTour(
    tour([
      step("one", anchor("[data-a2ui-action='create']")),
      step("two", anchor("[data-a2ui-field='/form/name']", {shadow: true})),
      step("three", anchor("[data-a2ui-field='/form/deep']", {shadow: true})),
    ]),
  );
  assert.ok(instance);
  assert.equal(marker(), null);
  same(activeElement(), plain);
  assert.equal(document.querySelector(".driver-popover-title").textContent, "Title one");
  await settle();
  instance.moveNext();
  await settle();
  same(activeElement(), root.querySelector("button"));
  instance.moveNext();
  await settle();
  same(activeElement(), inner.querySelector("button"));
  assert.equal(deepActiveCount(), 1);
  assert.equal(document.querySelector(".driver-popover-title").textContent, "Title three");
  stop(instance);
  // Driver.js's own cleanup cannot see into shadow roots; the player's can.
  assert.equal(deepActiveCount(), 0);
  assert.equal(inner.querySelector("button").hasAttribute("aria-haspopup"), false);
});

test("a missing anchor stops the tour before anything is shown, naming the step", () => {
  surface();
  const instance = playTour(
    tour([step("one", anchor("[data-a2ui-action='create']")), step("gone", anchor("[data-a2ui-action='nope']"))]),
  );
  assert.equal(instance, null);
  assert.equal(marker().getAttribute("data-a2ui-tour-error"), "missing");
  assert.equal(marker().getAttribute("data-a2ui-tour-step"), "gone");
  assert.match(marker().textContent, /Title gone/);
  assert.equal(marker().getAttribute("role"), "alert");
  assert.equal(document.querySelector(".driver-popover"), null);
  assert.equal(activeElement(), null);
});

test("an ambiguous anchor stops the tour with its own marker", () => {
  surface({duplicate: true});
  const instance = playTour(tour([step("both", anchor("[data-a2ui-action='create']"))]));
  assert.equal(instance, null);
  assert.equal(marker().getAttribute("data-a2ui-tour-error"), "ambiguous");
  assert.equal(marker().getAttribute("data-a2ui-tour-step"), "both");
  assert.equal(document.querySelector(".driver-popover"), null);
});

test("an anchor in a shadow root the locator says is in the document stops the tour", () => {
  surface();
  const instance = playTour(tour([step("deep", anchor("[data-a2ui-field='/form/deep']", {shadow: false}))]));
  assert.equal(instance, null);
  assert.equal(marker().getAttribute("data-a2ui-tour-error"), "missing");
});

test("malformed tour data is refused with an invalid marker, never played", () => {
  surface();
  for (const bad of [
    undefined,
    null,
    "tour",
    [],
    {},
    {steps: []},
    {steps: "x"},
    {steps: [{}]},
    {steps: [{name: ""}]},
    {steps: [null]},
    tour([step("ok", anchor("[data-a2ui-action='create']")), {name: "bad", anchor: {selector: ""}}]),
  ]) {
    assert.equal(playTour(bad), null, JSON.stringify(bad));
    assert.equal(marker().getAttribute("data-a2ui-tour-error"), "invalid", JSON.stringify(bad));
    assert.equal(document.querySelector(".driver-popover"), null);
  }
});

test("a step with no anchor shows its words without a highlight", () => {
  surface();
  const instance = playTour(tour([step("look", null)]));
  assert.ok(instance);
  assert.equal(activeElement().id, "driver-dummy-element");
  assert.match(document.querySelector(".driver-popover-description").textContent, /Say look/);
  stop(instance);
});

test("a row step on a table with no visible rows shows a note instead of stopping", () => {
  surface({rows: 0});
  const row = {selector: "[data-a2ui-row-id]", visible_only: true};
  const instance = playTour(tour([step("archive", anchor("[data-a2ui-action='archive']", {row}))]));
  assert.ok(instance);
  assert.equal(marker(), null);
  assert.match(document.querySelector(".driver-popover-description").textContent, /no row to point at/);
  stop(instance);
});

test("the last step says where the journey continues", () => {
  surface();
  const instance = playTour(
    tour([step("one", anchor("[data-a2ui-action='create']"))], {continues: {step: "next", surface: "people", title: "Sign in as the leaver"}}),
  );
  assert.match(document.querySelector(".driver-popover-description").textContent, /The journey continues: Sign in as the leaver/);
  stop(instance);
});

test("French words follow the tour's locale, for the buttons and for a stop", () => {
  surface();
  const instance = playTour(tour([step("one", anchor("[data-a2ui-action='create']"))], {locale: "fr-CA"}));
  assert.equal(document.querySelector(".driver-popover-next-btn, .driver-popover-done-btn").textContent, "Terminé");
  stop(instance);
  assert.equal(playTour(tour([step("gone", anchor("[data-a2ui-action='nope']"))], {locale: "fr"})), null);
  assert.match(marker().textContent, /La visite s'est arrêtée/);
  assert.equal(marker().querySelector("button").textContent, "Fermer");
});

test("Driver.js options pass through and override the defaults", () => {
  surface();
  const instance = playTour(tour([step("one", anchor("[data-a2ui-action='create']"))]), {stagePadding: 3, doneBtnText: "Got it", showProgress: false});
  assert.equal(instance.getConfig().stagePadding, 3);
  assert.equal(instance.getConfig().showProgress, false);
  assert.equal(typeof instance.getConfig().onDestroyed, "function");
  assert.equal(document.querySelector(".driver-popover-next-btn, .driver-popover-done-btn").textContent, "Got it");
  stop(instance);
});

test("a caller's onDestroyed still runs when the tour ends", async () => {
  surface();
  let ended = 0;
  const instance = playTour(tour([step("one", anchor("[data-a2ui-action='create']"))]), {onDestroyed: () => (ended += 1)});
  await settle();
  stop(instance);
  assert.equal(ended, 1);
  assert.equal(deepActiveCount(), 0);
});

test("a tour replaced before its first transition ends leaves no highlight behind", () => {
  const {root} = surface();
  playTour(tour([step("one", anchor("[data-a2ui-field='/form/name']", {shadow: true}))]));
  assert.equal(deepActiveCount(), 1);
  assert.equal(playTour(tour([step("gone", anchor("[data-a2ui-action='nope']"))])), null);
  assert.equal(deepActiveCount(), 0);
  assert.equal(root.querySelector("button").hasAttribute("aria-expanded"), false);
});

test("the tour's words are text, never markup", () => {
  surface();
  const hostile = tour([
    step("one", anchor("[data-a2ui-action='create']"), {
      title: "<img src=x onerror=alert(1)>",
      body: [{type: "say", text: "<b>bold</b>"}, {type: "note", kind: 'tip"><i>', text: "<script>1</script>"}],
    }),
  ]);
  const instance = playTour(hostile);
  const popover = document.querySelector(".driver-popover");
  assert.equal(popover.querySelector("img, b, i, script"), null);
  assert.equal(popover.querySelector(".driver-popover-title").textContent, "<img src=x onerror=alert(1)>");
  stop(instance);
});

test("a new tour replaces the one playing and clears a stop message", () => {
  surface();
  assert.equal(playTour(tour([step("gone", anchor("[data-a2ui-action='nope']"))])), null);
  assert.ok(marker());
  const first = playTour(tour([step("one", anchor("[data-a2ui-action='create']"))]));
  assert.equal(marker(), null);
  const second = playTour(tour([step("two", anchor("[data-a2ui-action='create']"))], {steps: undefined}));
  assert.equal(second, null);
  assert.equal(marker().getAttribute("data-a2ui-tour-error"), "invalid");
  assert.equal(document.querySelector(".driver-popover"), null);
  stop(first);
});

test("the hook plays the tour a host pushes with a2ui:tour", () => {
  surface();
  const handlers = {};
  const hook = {...AshA2uiTour, handleEvent: (name, fn) => (handlers[name] = fn)};
  hook.mounted();
  assert.deepEqual(Object.keys(handlers), ["a2ui:tour"]);
  handlers["a2ui:tour"]({tour: tour([step("one", anchor("[data-a2ui-action='create']"))]), options: {stagePadding: 4}});
  assert.equal(document.querySelector(".driver-popover-title").textContent, "Title one");
  handlers["a2ui:tour"]({tour: tour([step("gone", anchor("[data-a2ui-action='nope']"))])});
  assert.equal(marker().getAttribute("data-a2ui-tour-error"), "missing");
  assert.equal(document.querySelector(".driver-popover"), null);
  hook.destroyed();
  assert.equal(marker(), null);
});
