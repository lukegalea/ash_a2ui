import test from "node:test";
import assert from "node:assert/strict";

import {
  ASH_A2UI_CATALOG,
  ASH_A2UI_CATALOG_ID,
  ashActionCall,
  createAshFunctionCatalog,
  editedPromptFields,
  feedback,
  fieldsToTake,
  keepCellEdits,
  keepPromptEdits,
  LIVE_LINK_ATTRIBUTE,
  liveLinkOf,
  panelStateOf,
  pendingFeedback,
  quietAction,
  recordLists,
  replaceExistingSurfaces,
  rpcError,
  slowFeedback,
} from "../../priv/js/ash_a2ui_protocol.js";
import {readJson, webCore} from "./support.mjs";

test("the embedded catalog document is the shipped catalog.json", () => {
  assert.deepEqual(ASH_A2UI_CATALOG, readJson("priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json"));
  assert.equal(ASH_A2UI_CATALOG.catalogId, ASH_A2UI_CATALOG_ID);
});

test("createAshFunctionCatalog binds both functions with the document's callers", () => {
  const catalog = createAshFunctionCatalog(webCore.Catalog, {
    ashAction: () => "acted",
    downloadFile: () => undefined,
  });

  assert.equal(catalog.id, ASH_A2UI_CATALOG_ID);
  assert.equal(catalog.protocolVersion, "1.0");
  assert.deepEqual([...catalog.components.keys()], []);

  const ashAction = catalog.functions.get("ashAction");
  assert.equal(ashAction.requiresUserActivation, true);
  assert.equal(ashAction.allowedCallers, undefined);
  assert.equal(ashAction.execute(), "acted");

  assert.equal(catalog.functions.get("downloadFile").allowedCallers, "agentOnly");
});

test("createAshFunctionCatalog refuses a missing implementation", () => {
  assert.throws(
    () => createAshFunctionCatalog(webCore.Catalog, {ashAction: () => null}),
    /no implementation for downloadFile/,
  );
});

test("feedback maps are always whole", () => {
  assert.deepEqual(feedback(), {
    kind: "",
    message: "",
    code: "",
    functionCallId: "",
    result: {},
    resultText: "",
  });
  assert.deepEqual(pendingFeedback("Working…", "f1"), {
    ...feedback("pending", "Working…"),
    functionCallId: "f1",
  });
  assert.deepEqual(slowFeedback("Still working…", "f1"), {
    ...feedback("pending", "Still working…"),
    code: "TIMEOUT",
    functionCallId: "f1",
  });
});

test("quietAction names the actions that report no outcome of their own", () => {
  for (const name of ["query", "option_search", "context_search", "prompt", "wizard_next"]) {
    assert.equal(quietAction({name}), true, name);
  }
  for (const name of ["submit_form", "invoke", "edit_cell", "start_edit", "context_select"]) {
    assert.equal(quietAction({name}), false, name);
  }
  assert.equal(quietAction(undefined), false);
});

test("ashActionCall names the ash_a2ui catalog", () => {
  assert.deepEqual(ashActionCall({name: "submit_form"}), {
    "@call": "ashAction",
    catalogId: ASH_A2UI_CATALOG_ID,
    args: {name: "submit_form"},
  });
});

test("rpcError prefers the agent's own error over web_core's prefixed message", () => {
  const rejected = new webCore.A2uiRpcError("Not allowed", "FORBIDDEN", "f1", {
    code: "FORBIDDEN",
    message: "Not allowed",
  });
  assert.deepEqual(rpcError(rejected), {code: "FORBIDDEN", message: "Not allowed"});

  const timeout = new webCore.A2uiRpcError("timed out", "TIMEOUT", "f1");
  assert.deepEqual(rpcError(timeout), {code: "TIMEOUT", message: "[TIMEOUT] timed out"});

  assert.deepEqual(rpcError("boom"), {code: "UNKNOWN_ERROR", message: "boom"});
});

const create = (surfaceId) => ({version: "1.0", createSurface: {surfaceId, catalogId: "c"}});

test("replaceExistingSurfaces passes a new surface through", () => {
  const batch = [create("s1")];
  assert.deepEqual(
    replaceExistingSurfaces(batch, () => false),
    batch,
  );
});

test("replaceExistingSurfaces deletes a held surface before creating it again", () => {
  const batch = [create("s1")];
  assert.deepEqual(
    replaceExistingSurfaces(batch, (id) => id === "s1"),
    [{version: "1.0", deleteSurface: {surfaceId: "s1"}}, ...batch],
  );
});

test("replaceExistingSurfaces tracks creates and deletes within the batch", () => {
  assert.equal(replaceExistingSurfaces([create("s1"), create("s1")], () => false).length, 3);

  const batch = [{version: "1.0", deleteSurface: {surfaceId: "s1"}}, create("s1")];
  assert.deepEqual(
    replaceExistingSurfaces(batch, () => true),
    batch,
  );
});

test("replaceExistingSurfaces leaves its input alone", () => {
  const batch = [create("s1")];
  const copy = structuredClone(batch);
  replaceExistingSurfaces(batch, () => true);
  assert.deepEqual(batch, copy);
});

test("panelStateOf reads the bootstrap data model", () => {
  const surface = (visible) => ({
    version: "1.0",
    createSurface: {surfaceId: "s1", dataModel: {ui: {panel: {visible}}}},
  });
  assert.equal(panelStateOf(surface([1])), true);
  assert.equal(panelStateOf(surface([])), false);
  assert.equal(panelStateOf({createSurface: {surfaceId: "s1"}}), null);
});

test("panelStateOf reads a /ui/panel write and a whole-model write", () => {
  const write = (path, value) => ({updateDataModel: {surfaceId: "s1", path, value}});
  assert.equal(panelStateOf(write("/ui/panel", {visible: [1]})), true);
  assert.equal(panelStateOf(write("/ui/panel", {visible: []})), false);
  assert.equal(panelStateOf(write(undefined, {ui: {panel: {visible: [1]}}})), true);
  assert.equal(panelStateOf(write("/", {ui: {panel: {visible: []}}})), false);
  assert.equal(panelStateOf(write("/name", "Ada")), null);
  assert.equal(panelStateOf(null), null);
});

test("editedPromptFields names the fields whose value changed, nested values compared by value", () => {
  assert.deepEqual(
    editedPromptFields(
      {note: "", hours: 2, tags: ["a"], owner: null},
      {note: "typed", hours: 2, tags: ["a"], owner: null, added: "x"},
    ),
    ["note", "added"],
  );
  assert.deepEqual(editedPromptFields(undefined, {note: ""}), ["note"]);
  assert.deepEqual(editedPromptFields({note: ""}, {note: ""}), []);
});

test("keepPromptEdits overlays the edited fields on that prompt's whole-map writes only", () => {
  const write = (surfaceId, path, value) => ({version: "1.0", updateDataModel: {surfaceId, path, value}});
  const messages = [
    write("s1", "/prompt/values/complete", {note: "", hours: 2}),
    write("s1", "/prompt/select/complete", {owner: {search: "", label: "Grace"}}),
    write("s1", "/prompt/values/complete/note", ""),
    write("s1", "/prompt/values/delegate", {note: ""}),
    write("s2", "/prompt/values/complete", {note: ""}),
    write("s1", "/errors", {}),
  ];
  const prompts = [
    {
      surfaceId: "s1",
      action: "complete",
      values: {note: "typed", owner: "u9", gone: undefined},
      selects: {owner: {search: "", label: "Alan"}},
    },
  ];

  const out = keepPromptEdits(messages, prompts);

  assert.deepEqual(out[0].updateDataModel.value, {note: "typed", hours: 2, owner: "u9"});
  assert.deepEqual(out[1].updateDataModel.value, {owner: {search: "", label: "Alan"}});
  assert.deepEqual(out.slice(2), messages.slice(2), "other writes pass through");
  assert.deepEqual(messages[0].updateDataModel.value, {note: "", hours: 2}, "input not modified");
  assert.equal(keepPromptEdits(messages, [{...prompts[0], values: {}}]), messages);
});

// A node of a click's composed path: attributes, and an href property when
// it has one (an anchor's is absolute).
function node(attributes = {}, href) {
  return {
    href,
    getAttribute: (name) => (name in attributes ? attributes[name] : null),
  };
}

test("liveLinkOf finds the live link in the composed path, through elements without one", () => {
  const location = {origin: "https://app.test", href: "https://app.test/orders/7"};
  const container = node();
  const inner = node({href: "/orders"}, "https://app.test/orders");
  const item = node({[LIVE_LINK_ATTRIBUTE]: "navigate", href: "/orders?q=late"});
  const path = [node(), inner, item, container];

  // An element's own href property wins (a custom element resolving it), else the attribute.
  assert.deepEqual(liveLinkOf({button: 0}, path, {container, location}), {
    kind: "navigate",
    href: "https://app.test/orders?q=late",
  });
  const patch = node({[LIVE_LINK_ATTRIBUTE]: "patch"}, "https://app.test/orders/7?tab=notes");
  assert.deepEqual(liveLinkOf({button: 0}, [patch, container], {container, location}), {
    kind: "patch",
    href: "https://app.test/orders/7?tab=notes",
  });
});

test("liveLinkOf leaves the link to the browser unless it is a plain click on this origin", () => {
  const location = {origin: "https://app.test", href: "https://app.test/orders/7"};
  const container = node();
  const live = (attributes = {}) => [node({[LIVE_LINK_ATTRIBUTE]: "navigate", href: "/orders", ...attributes}), container];
  const at = (click, path = live()) => liveLinkOf(click, path, {container, location});

  assert.ok(at({button: 0}));
  for (const click of [
    {button: 1},
    {button: 0, metaKey: true},
    {button: 0, ctrlKey: true},
    {button: 0, shiftKey: true},
    {button: 0, altKey: true},
    {button: 0, defaultPrevented: true},
  ]) {
    assert.equal(at(click), null, JSON.stringify(click));
  }
  assert.equal(at({button: 0}, live({target: "_blank"})), null);
  assert.ok(at({button: 0}, live({target: "_self"})));
  assert.equal(at({button: 0}, live({download: ""})), null);
  assert.equal(at({button: 0}, live({href: "https://elsewhere.test/orders"})), null);
  assert.equal(at({button: 0}, live({href: null})), null);
  assert.equal(at({button: 0}, live({[LIVE_LINK_ATTRIBUTE]: "reload"})), null);
  // Not live, or live only outside the surface: LiveView's own handling.
  assert.equal(at({button: 0}, [node({href: "/orders"}), container]), null);
  assert.equal(at({button: 0}, [node(), container, node({[LIVE_LINK_ATTRIBUTE]: "navigate", href: "/x"})]), null);
  assert.equal(liveLinkOf({button: 0}, live(), {container}), null);
});


test("fieldsToTake gives the new value to the fields that the person left as they were opened", () => {
  const opened = {title: "Roof", due_on: "2026-03-02", note: null, person_id: "ann", steps: [{body: "Tiles"}]};
  const form = {title: "Roof and gutters", due_on: "2026-03-02", note: "", person_id: "ann", steps: [{body: "Tiles"}]};
  const latest = {title: "Roof, north", due_on: "2026-04-01", note: "Ask first", person_id: "bob", steps: []};

  // Typed over: theirs. A blank left blank is as it was opened.
  assert.deepEqual(fieldsToTake(opened, form, latest), ["due_on", "note", "person_id", "steps"]);
  // The field that has the focus waits.
  assert.deepEqual(fieldsToTake(opened, form, latest, (field) => field === "due_on"), ["note", "person_id", "steps"]);
  // A field that is already the new value, or that the person cleared, is left alone.
  assert.deepEqual(fieldsToTake(opened, {...form, due_on: "2026-04-01", person_id: null}, latest), ["note", "steps"]);
  assert.deepEqual(fieldsToTake(opened, form, undefined), []);
});

test("recordLists finds the rows of a list in a write, and nothing elsewhere", () => {
  const rows = [{id: 1}];
  assert.deepEqual(recordLists("/records", rows), [["/records", rows]]);
  assert.deepEqual(recordLists("/records/steps", rows), [["/records/steps", rows]]);
  assert.deepEqual(recordLists("/records", {steps: rows, notes: "x"}), [["/records/steps", rows]]);
  assert.deepEqual(recordLists("/form/steps", rows), []);
  assert.deepEqual(recordLists("/records/steps/0", {id: 1}), [[ "/records/steps/0", {id: 1}]]);
  assert.deepEqual(recordLists("/records/3", {id: 1}), [["/records/3", {id: 1}]]);
});

test("keepCellEdits puts what was typed into a cell back on its record, wherever the record is now", () => {
  const sent = [{id: "a", title: "Roof"}, {id: "b", title: "Boiler"}];
  const current = [{id: "a", title: "Roof and gutters"}, {id: "b", title: "Boiler"}];
  const rows = [{id: "new", title: "Access"}, {id: "b", title: "Boiler, east"}, {id: "a", title: "Roof, north"}];

  assert.deepEqual(keepCellEdits(rows, sent, current), [
    {id: "new", title: "Access"},
    {id: "b", title: "Boiler, east"},
    {id: "a", title: "Roof and gutters"},
  ]);
  // A value that may no longer be read is not put back.
  const masked = [{id: "a", title: null, _masked: {title: "hidden"}}];
  assert.deepEqual(keepCellEdits(masked, sent, current), masked);
  // A record that left the list takes nothing with it.
  assert.deepEqual(keepCellEdits([{id: "b", title: "Boiler"}], sent, current), [{id: "b", title: "Boiler"}]);
});

test("keepCellEdits keeps what the server said of a typed value with it", () => {
  const sent = [{id: "a", title: "Roof"}];
  const current = [{id: "a", title: "", _error_title: "must be present"}];
  assert.deepEqual(keepCellEdits([{id: "a", title: "Roof, north"}], sent, current), [
    {id: "a", title: "", _error_title: "must be present"},
  ]);
});
