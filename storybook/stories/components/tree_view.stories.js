import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

export default {title: "Catalog/treeView", ...componentMeta("treeView")};

const node = (path, label, more = {}) => ({
  key: JSON.stringify(path),
  path,
  label,
  badge: {text: "", tone: "neutral"},
  assurance: "",
  stale: "",
  meta: [],
  state: "closed",
  notes: [],
  toggle: [{to: "open", text: "Open", path}],
  select: [{id: path.at(-1)}],
  link: [],
  nodes: [],
  ...more,
});
const open = (path, label, nodes, more = {}) =>
  node(path, label, {state: "open", toggle: [{to: "closed", text: "Close", path}], nodes, ...more});
const note = (text) => ({notes: [{text}]});

const ENGINE = open(
  ["engine"],
  "Engine",
  [
    node(["engine", "pump"], "Fuel pump", {
      badge: {text: "Late", tone: "warning"},
      assurance: "Assurance: 2 of 5",
      stale: "Out of date",
      meta: [
        {label: "Owner", text: "Ana Reyes"},
        {label: "Serial", text: "FP-2201"},
      ],
      link: [{href: "#pump", text: "Open page"}],
    }),
    node(["engine", "seal"], "Seal", {state: "leaf", toggle: [], ...note("There is nothing below this.")}),
  ],
  {badge: {text: "In service", tone: "success"}, assurance: "Assurance: 4 of 5"},
);
const HULL = node(["hull"], "Hull", {
  state: "failed",
  ...note("What is below this could not be read."),
  toggle: [{to: "open", text: "Try again", path: ["hull"]}],
});
const TREE = {
  status: "ok",
  notices: [],
  open: [["engine"], ["hull"]],
  nodes: [ENGINE, HULL, node(["mast"], "Mast"), node(["spares"], "Spare parts", {select: []})],
};

const story = (state, {args = {}, selected = "", play, ...parameters} = {}) => ({
  args: {
    label: "Parts of the ship",
    tree: at("/tree/parts"),
    selected: at("/context/part/value"),
    openAction: {action: "tree", context: {tree: "parts"}},
    selectAction: {action: "context_select", context: {context: "part"}},
    ...args,
  },
  parameters: {data: {tree: {parts: state}, context: {part: {value: selected}}}, ...parameters},
  ...(play ? {play} : {}),
});

const items = (root) => deepElements(root).filter((element) => element.matches("[role=treeitem]"));
const item = (root, label) =>
  items(root).find((element) => textOf(element.querySelector(".label")) === label);
const says = (...words) => async ({canvasElement}) => {
  const text = textOf(await drawn(canvasElement));
  for (const each of words) await expect(text).toContain(each);
};

/** An entry that was not opened has an arrow, since nobody has looked. An end has none, and says so. */
export const Default = story(TREE, {
  selected: "pump",
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(item(surface, "Fuel pump")).toHaveAttribute("aria-selected", "true");
    await expect(item(surface, "Seal")).not.toHaveAttribute("aria-expanded");
    await expect(item(surface, "Mast")).toHaveAttribute("aria-expanded", "false");
  },
});

/** What could not be read is said at the entry, and can be tried again. */
export const Unread = {
  ...story({...TREE, nodes: [HULL]}, {selected: "hull", args: {onAction: fn()}}),
  play: async (context) => {
    await says("What is below this could not be read.", "Try again")(context);
    await userEvent.click(deepElements(context.canvasElement).find((element) => element.matches("button")));
    await waitFor(() => expect(context.args.onAction).toHaveBeenCalled());
  },
};

/** The arrows move, open and close. Enter chooses. */
export const Keyboard = {
  ...story(TREE, {args: {onAction: fn()}}),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const focused = () => items(surface).find((element) => element.matches(":focus"));
    const at = (label) => waitFor(() => expect(textOf(focused().querySelector(".label"))).toBe(label));
    item(surface, "Engine").focus();
    await userEvent.keyboard("{ArrowDown}");
    await at("Fuel pump");
    await userEvent.keyboard("{Enter}");
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    await userEvent.keyboard("{ArrowLeft}");
    await at("Engine");
    await userEvent.keyboard("{ArrowLeft}");
    await waitFor(() => expect(item(surface, "Fuel pump")).toBeUndefined());
    await userEvent.keyboard("{End}");
    await at("Spare parts");
    await userEvent.keyboard("m");
    await at("Mast");
  },
};

/** While what is below an entry is being read. */
export const Reading = {
  ...story(TREE, {args: {onAction: fn(() => new Promise(() => {}))}}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(item(surface, "Mast").querySelector(".twist"));
    await waitFor(() => expect(item(surface, "Mast")).toHaveAttribute("aria-busy", "true"));
    await expect(textOf(item(surface, "Mast"))).toContain("Reading");
  },
};

/** An entry that is also above itself, and an id that two neighbours have. */
export const CycleAndDuplicate = story(
  {
    ...TREE,
    nodes: [
      open(["a"], "Assembly", [
        open(["a", "b"], "Bracket", [
          node(["a", "b", "a"], "Assembly", {
            state: "shut",
            toggle: [],
            ...note("This entry is also above, so it is not opened again here."),
          }),
        ]),
        node(["a", "b"], "Bolt", {
          key: '["a","b"]#1',
          state: "shut",
          toggle: [],
          select: [],
          ...note("Another entry here has the same id, so this one cannot be opened or chosen."),
        }),
      ]),
    ],
  },
  {play: says("is also above", "has the same id")},
);

export const Empty = story(
  {status: "empty", notices: [{text: "There is nothing here."}], open: [], nodes: []},
  {play: says("There is nothing here.")},
);

export const Failed = story(
  {status: "failed", notices: [{text: "This tree could not be read."}], open: [], nodes: []},
  {play: says("This tree could not be read.")},
);

/** A state that is not one is not drawn as an empty tree. */
export const Unreadable = story("nothing", {play: says("This tree could not be read.")});

const LONG = "Reinforced stainless mounting bracket for the secondary fuel pump, revision 14, as fitted after the refit";
const deep = (path, level) =>
  level === 0
    ? [node([...path, "end"], `${LONG}/${"0123456789abcdef".repeat(5)}`, {badge: {text: "Waiting for the supplier", tone: "info"}})]
    : [open([...path, `l${level}`], level % 2 ? LONG : `Level ${level}`, deep([...path, `l${level}`], level - 1))];
const DEEP = {...TREE, notices: [{text: "Only the first 500 of 812 entries are shown."}], nodes: [...deep([], 9), ...TREE.nodes]};

const fits = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  for (const said of deepElements(surface).filter((element) => element.matches(".said")))
    await expect(said.getBoundingClientRect().width).toBeGreaterThan(120);
  await expect(surface.scrollWidth).toBeLessThanOrEqual(surface.clientWidth);
};

export const LongText = story(DEEP, {selected: "end", play: fits});

export const Narrow = story(DEEP, {width: 360, selected: "end", play: fits});
