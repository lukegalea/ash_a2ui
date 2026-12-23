// The keys of acts (`key`, `AshA2ui.Keys`): a letter presses the button of its act, where that is shown and can be
// pressed, and the sheet lists them and turns them off.

import {expect, fn, userEvent, waitFor} from "storybook/test";

import {turnKeysOff} from "../../../priv/js/ash_admin_keys.js";
import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

export default {
  title: "Surfaces/Act keys",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  beforeEach: () => {
    turnKeysOff(false);
    return () => turnKeysOff(false);
  },
  play: ({canvasElement}) => drawn(canvasElement),
};

const LONG = "Send it back to the office that it came from, with the reasons that were given for it on page 14";
const REFUSAL = {label: "Not available now:", unknown: "Whether this can be done now is not known."};
const EFFECTS = {
  title: "Pay this record?",
  cancelLabel: "Cancel",
  label: "What this does:",
  reading: "Reading what this does…",
  none: "Nothing besides the act itself.",
  unknown: "What this does is not known.",
};

const pinned = (name, label, key, more = {}) => ({
  name,
  label,
  ...(key ? {key} : {}),
  variant: "secondary",
  visible: `_pinned_act_${name}`,
  action: {label, action: "page_action", context: {action: name, place: "pinned_acts", recordId: at("/detail/invoice/id")}},
  ...more,
});
const onRow = (name, label, key, more = {}) => ({
  label,
  ...(key ? {key} : {}),
  action: "invoke",
  context: {action: name, recordId: {"@path": "id"}, component: "table"},
  ...more,
});

const ACTS = [
  pinned("send_back", "Send back", "b", {refusal: {...REFUSAL, path: "_refused_send_back"}}),
  pinned("pay", "Pay", "y", {effects: EFFECTS}),
  pinned("approve", "Approve", "v", {variant: "primary"}),
  {name: "file", label: "Open the file", key: "o", variant: "quiet", href: "file"},
];
const ROW_ACTS = [
  onRow("check", "Check", "c"),
  onRow("hold", "Hold", "h", {visiblePath: "_visible_hold"}),
  onRow("remind", "Remind", "r"),
  onRow("drop", "Drop", "d", {refusal: {...REFUSAL, path: "_refused_drop"}}),
];
const RECORD = {
  id: "i7",
  number: "INV-2041",
  file: "#file",
  _pinned_act_send_back: true,
  _pinned_act_approve: true,
  _pinned_act_pay: true,
  _refused_send_back: ["The supplier has been paid."],
};
const ROWS = [
  {id: "r1", name: "Line 1", _visible_hold: [], _refused_drop: []},
  {id: "r2", name: "Line 2", _visible_hold: ["Hold"], _refused_drop: ["It is on a receipt."]},
];

const WORDS = {
  open: "Keyboard shortcuts",
  title: "Keyboard shortcuts",
  where: "A key works while its button is shown and can be pressed, and not while you type.",
  use: "Use single keys",
  off: "They are off. The buttons still work.",
  close: "Close",
};
const keysOf = (entries) => entries.filter(({key}) => key).map(({key, label}) => ({key, label}));

const note = basic("note", "TextField", {label: "Note", value: at("/form/note")});
delete note["@catalogId"];

const page = ({acts = ACTS, rowActs = ROW_ACTS, record = RECORD, chosen = "i7", name = "Acts"} = {}) => {
  const groups = [
    {label: "On the row that has the focus", keys: keysOf(rowActs)},
    {label: "On the chosen record", keys: keysOf(acts)},
  ].filter(({keys}) => keys.length > 0);
  return createSurface(
    [
      {id: "root", component: "entityPage", title: "Invoice to approve", pinned: "pinned_acts", shortcuts: "shortcuts", children: ["grid", "note"]},
      {
        id: "grid",
        component: "dataGrid",
        label: "Lines",
        rows: at("/records"),
        rowId: "id",
        rowActions: rowActs,
        rowClick: {label: "Open", action: "context_select", context: {context: "line", value: {"@path": "id"}}},
        columns: [{label: "Name", path: "name"}],
        children: [],
      },
      note,
      {
        id: "pinned_acts",
        component: "pinnedActs",
        record: at("/detail/invoice"),
        chosen: at("/context/invoice/value"),
        label: "number",
        actions: acts,
        strings: {name, on: "Acts on %{record}", idle: "No act is offered on %{record}", unnamed: "Its name is not known.", none: "No invoice is chosen.", unread: "It could not be read."},
      },
      {id: "shortcuts", component: "shortcutSheet", groups, strings: WORDS},
    ],
    {records: ROWS, context: {invoice: {value: chosen}, line: {value: null}}, detail: {invoice: record}, form: {note: ""}, ui: {edits: {}, selected: {}}},
  );
};

const story = (options, play, {width} = {}) => ({
  render: ({onAction}) => renderMessages(page(options), {onAction, width}),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await play({surface, canvasElement, sent: () => args.onAction.mock.calls.map(([action]) => [action.name, action.context.action, action.context.recordId])});
  },
});

const all = (surface, selector) => deepElements(surface).filter((element) => element.matches(selector));
const act = (surface, name) => all(surface, `[data-a2ui-action="${name}"] :is(button, a)`)[0];
const row = (surface, id) => all(surface, `tr[data-a2ui-row-id="${id}"]`)[0];
const openerOf = (surface) => all(surface, "ash-admin-shortcut-sheet button:not(dialog *)")[0] ?? null;
const closeSheet = (surface) => userEvent.click(all(surface, "[data-a2ui-shortcuts] .close button")[0]);
const sheetOf = (surface) => all(surface, "[data-a2ui-shortcuts]")[0];
const press = (keys) => userEvent.keyboard(keys);
/** A key that must do nothing has had the time that one which does something needs. */
const still = () => new Promise((resolve) => setTimeout(resolve, 150));

/** A pinned act's key works wherever the focus is, and the button says it. */
export const PinnedAct = story({}, async ({surface, sent}) => {
  expect(act(surface, "approve").getAttribute("aria-keyshortcuts")).toBe("V");
  expect(act(surface, "approve").querySelector("kbd").textContent).toBe("V");
  await press("v");
  await waitFor(() => expect(sent()).toEqual([["page_action", "approve", "i7"]]));
  // It is running, so its button cannot be pressed, nor can its key.
  await press("v");
  await still();
  expect(sent()).toHaveLength(1);
});

/** A row's key is for the row that has the focus, and for none while no row has it. */
export const RowAct = story({}, async ({surface, sent}) => {
  await press("c");
  await still();
  expect(sent()).toEqual([]);
  row(surface, "r2").focus();
  await press("c");
  await waitFor(() => expect(sent()).toEqual([["invoke", "check", "r2"]]));
  // Also from a button of the row.
  act(row(surface, "r1"), "check").focus();
  await press("c");
  await waitFor(() => expect(sent()[1]).toEqual(["invoke", "check", "r1"]));
});

/** An act that this row does not offer has no key here. */
export const NotOffered = story({}, async ({surface, sent}) => {
  row(surface, "r1").focus();
  await press("h");
  await still();
  expect(sent()).toEqual([]);
  expect(all(surface, "[role=menu]"), "nor is its menu opened for it").toEqual([]);
  row(surface, "r2").focus();
  await press("h");
  await waitFor(() => expect(sent()).toEqual([["invoke", "hold", "r2"]]));
});

/** An act in the row's menu is pressed there. */
export const InTheMenu = story({}, async ({surface, sent}) => {
  row(surface, "r2").focus();
  expect(act(row(surface, "r2"), "remind")).toBe(undefined);
  await press("r");
  await waitFor(() => expect(sent()).toEqual([["invoke", "remind", "r2"]]));
  expect(all(surface, "[role=menu]")).toEqual([]);
});

const reasons = (surface) => all(surface, ".am-why:popover-open").map(textOf);

/** A key of an act that is refused gives the reasons, as a press on its button does, and sends nothing. */
export const Refused = story({}, async ({surface, sent}) => {
  await press("b");
  await waitFor(() => expect(reasons(surface)).toEqual(["Not available now: The supplier has been paid."]));
  expect(act(surface, "send_back").matches(":focus")).toBe(true);
  await press("{Escape}");
  await waitFor(() => expect(reasons(surface)).toEqual([]));
  row(surface, "r2").focus();
  await press("d");
  await waitFor(() => expect(reasons(surface)).toEqual(["Not available now: It is on a receipt."]));
  expect(sent()).toEqual([]);
});

/** An act that asks first does so, and while its dialog is open no key does anything. */
export const AsksFirst = story({}, async ({surface, canvasElement, sent}) => {
  await press("y");
  const dialog = await waitFor(() => {
    const found = deepElements(canvasElement.ownerDocument.body).find((element) => element.matches("[role=dialog]") && element.checkVisibility());
    expect(found).toBeTruthy();
    return found;
  });
  expect(textOf(dialog)).toContain("Pay this record?");
  const before = sent().length;
  await press("v?");
  await still();
  expect(sent().slice(before)).toEqual([]);
  expect(sheetOf(surface).open).toBe(false);
  expect(sent().some(([name]) => name === "page_action")).toBe(false);
});

/** The key of a link follows it. */
export const Link = story({}, async ({surface}) => {
  const followed = fn((event) => event.preventDefault());
  act(surface, "file").addEventListener("click", followed);
  await press("o");
  await waitFor(() => expect(followed).toHaveBeenCalledTimes(1));
});

/** A letter that is typed is a letter. */
export const WhileTyping = story({}, async ({surface, sent}) => {
  const [input] = all(surface, "input[type=text], textarea");
  input.focus();
  await press("very busy?");
  await still();
  expect(input.value).toBe("very busy?");
  expect(sheetOf(surface).open).toBe(false);
  expect(sent().filter(([name]) => name === "page_action" || name === "invoke")).toEqual([]);
});

/** With a modifier, or held down, it is somebody else's key. Caps Lock changes nothing, nor does a keyboard of another script. */
export const OtherKeys = story({}, async ({surface, sent}) => {
  const key = (init) => surface.dispatchEvent(new KeyboardEvent("keydown", {bubbles: true, composed: true, cancelable: true, code: "KeyV", key: "v", ...init}));
  for (const init of [{ctrlKey: true}, {metaKey: true}, {altKey: true}, {shiftKey: true, key: "V"}, {repeat: true}, {isComposing: true}]) key(init);
  const used = (event) => event.preventDefault();
  surface.addEventListener("keydown", used);
  key({});
  surface.removeEventListener("keydown", used);
  await still();
  expect(sent()).toEqual([]);
  expect(key({key: "V"})).toBe(false);
  await waitFor(() => expect(sent()).toHaveLength(1));
});
export const AnotherScript = story({}, async ({surface, sent}) => {
  surface.dispatchEvent(new KeyboardEvent("keydown", {bubbles: true, composed: true, cancelable: true, code: "KeyV", key: "\u043c"}));
  await waitFor(() => expect(sent()).toEqual([["page_action", "approve", "i7"]]));
});

/** A surface that is hidden, or that the page has made inert, cannot be pressed with a key either. */
export const NotShown = story({}, async ({surface, sent}) => {
  surface.style.display = "none";
  await press("v");
  surface.style.display = "";
  surface.inert = true;
  await press("v");
  await still();
  expect(sent()).toEqual([]);
  surface.inert = false;
  await press("v");
  await waitFor(() => expect(sent()).toHaveLength(1));
});

/** Without a record the bar has no acts, and no keys. */
export const NothingChosen = story({chosen: null}, async ({surface, sent}) => {
  expect(act(surface, "approve")).toBe(undefined);
  await press("v");
  await still();
  expect(sent()).toEqual([]);
});

/** The list is made from the acts that were sent. `?` opens it, and the focus goes back to where it was. */
export const Sheet = story({}, async ({surface}) => {
  const dialog = sheetOf(surface);
  row(surface, "r1").focus();
  await press("?");
  await waitFor(() => expect(dialog.open).toBe(true));
  expect(all(dialog, "li").map(textOf)).toEqual(["C Check", "H Hold", "R Remind", "D Drop", "B Send back", "Y Pay", "V Approve", "O Open the file"]);
  expect(all(dialog, "ul").map((list) => dialog.querySelector(`#${list.getAttribute("aria-labelledby")}`).textContent)).toEqual([
    "On the row that has the focus",
    "On the chosen record",
  ]);
  await closeSheet(surface);
  await waitFor(() => expect(dialog.open).toBe(false));
  expect(row(surface, "r1").matches(":focus")).toBe(true);
  await userEvent.click(openerOf(surface));
  await waitFor(() => expect(dialog.open).toBe(true));
});

/** A person turns single keys off, which takes `?` too, and on again at the same place. The buttons work all the time. */
export const TurnedOff = story({}, async ({surface, sent}) => {
  const open = () => userEvent.click(openerOf(surface));
  const toggle = () => userEvent.click(all(surface, "[data-a2ui-shortcuts] input")[0]);
  await open();
  await toggle();
  await waitFor(() => expect(textOf(sheetOf(surface))).toContain("They are off."));
  expect(localStorage.getItem("ash_a2ui:keys")).toBe("off");
  await closeSheet(surface);
  expect(all(surface, "[aria-keyshortcuts]")).toEqual([]);
  expect(all(surface, "[data-a2ui-pinned-acts] kbd")).toEqual([]);
  await press("v?");
  await still();
  expect(sent()).toEqual([]);
  expect(sheetOf(surface).open).toBe(false);
  await open();
  await toggle();
  await closeSheet(surface);
  await press("v");
  await waitFor(() => expect(sent()).toHaveLength(1));
  expect(localStorage.getItem("ash_a2ui:keys")).toBe(null);
});

/** Two surfaces of one page that both have the key: nobody can tell which it would be, so it is neither. */
export const TwoSurfaces = {
  render: ({onAction}) => {
    const both = document.createElement("div");
    for (const name of ["Acts of the first", "Acts of the second"]) {
      const part = document.createElement("section");
      part.append(renderMessages(page({rowActs: [], name}), {onAction}));
      both.append(part);
    }
    return both;
  },
  play: async ({canvasElement, args}) => {
    for (const surface of canvasElement.querySelectorAll("a2ui-surface")) await drawn(surface.parentElement);
    await press("v");
    await still();
    expect(args.onAction).not.toHaveBeenCalled();
  },
};

const opened = async ({surface}) => {
  await press("?");
  const dialog = sheetOf(surface);
  await waitFor(() => expect(dialog.open).toBe(true));
  expect(dialog.scrollWidth).toBeLessThanOrEqual(dialog.clientWidth);
};
const LONG_ACTS = {acts: [pinned("approve", LONG, "v"), pinned("send_back", "https://example.org/a/very/long/address/without/a/place/to/break-1042", "b")]};
export const LongText = story(LONG_ACTS, opened);
export const LongTextNarrow = {...story(LONG_ACTS, opened, {width: 320}), globals: {viewport: {value: "mobile1"}}};

/** Without a key there is no list, no button for it, and nothing that `?` opens. */
export const Empty = story({acts: [pinned("approve", "Approve")], rowActs: [onRow("check", "Check")]}, async ({surface, sent}) => {
  expect(openerOf(surface)).toBe(null);
  expect(sheetOf(surface)).toBe(undefined);
  row(surface, "r1").focus();
  await press("vc?");
  await still();
  expect(sent()).toEqual([]);
});
