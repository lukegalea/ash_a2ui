// Admin catalog 3.55: the worldPicker element. What it says of a bound state,
// also a malformed one, and what its buttons send. How it looks is in
// storybook/stories/components/world_picker.stories.js.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";
import {readWorld} from "../../priv/js/ash_admin_world_picker.js";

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

const LIVE = {ref: "", label: "", live: true, refused: false, text: "You are looking at the live records."};
const PLAN = {ref: "sim:a", label: "Plan a", live: false, refused: false, text: "You are looking at *Plan* a."};
const REFUSED = {ref: "x", label: "", live: false, refused: true, text: "This world could not be opened."};

test("readWorld says live only of a state that says so", () => {
  for (const value of [undefined, null, "x", 3, [], {}, {live: true}, {...LIVE, text: " "}, {...LIVE, text: 4}]) {
    assert.equal(readWorld(value), null, JSON.stringify(value));
  }
  assert.equal(readWorld(LIVE).kind, "live");
  assert.equal(readWorld(PLAN).kind, "other");
  assert.equal(readWorld(REFUSED).kind, "refused");
  for (const live of [undefined, "true", 1]) assert.equal(readWorld({...LIVE, live}).kind, "other");
  assert.equal(readWorld({...LIVE, refused: true}).kind, "refused");
});

const FORK = {forkAction: {name: "fork_world"}, forkLabel: "Plan from here"};

async function mount(world, props = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["world"]},
          {
            id: "world",
            component: "worldPicker",
            world: {"@path": "/world"},
            liveAction: {name: "world", context: {live: true}},
            ...props,
          },
        ],
        dataModel: {world},
      },
    },
  ]);
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const picker = deep(element, "ash-admin-world-picker");
  const sent = [];
  // What the element asks the agent, answered by the test.
  let answer = () => {};
  picker.context.dataContext.resolveAction = ({functionCall}) => {
    sent.push(functionCall.args);
    return new Promise((resolve, reject) => (answer = {resolve, reject}));
  };
  return {hook, root: picker.renderRoot, sent, answer: () => answer};
}

const words = (element) => element.textContent.replace(/\s+/g, " ").trim();
const buttons = (root) => [...root.querySelectorAll("button")];
const labels = (root) => buttons(root).map(words);

test("what it says is text, and a state it cannot read is not said to be live", async () => {
  const {root} = await mount(PLAN);
  assert.equal(words(root.querySelector(".text")), "You are looking at *Plan* a.");
  for (const value of [null, "live", {live: true}]) {
    const {root: odd} = await mount(value, FORK);
    assert.match(words(odd), /It is not known which records this page shows\./);
    assert.equal(odd.querySelector("section").dataset.kind, "unknown");
    assert.deepEqual(labels(odd), ["Show the live records"]);
  }
});

test("the buttons are those that can do something", async () => {
  assert.deepEqual(labels((await mount(PLAN)).root), ["Show the live records"]);
  assert.deepEqual(labels((await mount(PLAN, FORK)).root), ["Show the live records", "Plan from here"]);
  assert.deepEqual(labels((await mount(LIVE, FORK)).root), ["Plan from here"]);
  assert.deepEqual(labels((await mount(LIVE)).root), []);
  assert.deepEqual(labels((await mount(REFUSED, FORK)).root), ["Show the live records"]);
});

test("they say what is wanted, and name no world", async () => {
  const {root, sent} = await mount(PLAN, FORK);
  for (const button of buttons(root)) button.click();
  await settle();
  assert.deepEqual(
    sent.map(({name, context}) => ({name, context})),
    [
      {name: "world", context: {live: true}},
      {name: "fork_world", context: {}},
    ],
  );
});

test("a second world is not made before the first is answered, also when that fails", async () => {
  const {root, sent, answer} = await mount(LIVE, FORK);
  buttons(root)[0].click();
  buttons(root)[0].click();
  await settle();
  assert.equal(sent.length, 1);
  assert.equal(buttons(root)[0].disabled, true);
  answer().reject(new Error("refused"));
  await settle();
  assert.equal(buttons(root)[0].disabled, false);
  buttons(root)[0].click();
  assert.equal(sent.length, 2);
});

test("a refresh that finds the world gone says so in its place", async () => {
  const {hook, root} = await mount(PLAN, FORK);
  hook.processMessages([{version: "1.0", updateDataModel: {surfaceId: "s1", path: "/world", value: REFUSED}}]);
  await settle();
  assert.match(words(root), /could not be opened/);
  assert.deepEqual(labels(root), ["Show the live records"]);
});
