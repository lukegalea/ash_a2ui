import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

export default {title: "Catalog/diffView", ...componentMeta("diffView")};

const SAID = {context: "The same", added: "Added", removed: "Removed", unknown: "Not known whether it differs"};
const line = (kind, left, right, more = {}) => ({kind, said: SAID[kind], left, right, notes: [], receipt: [], ...more});
const same = (words) => line("context", words, words);
const removed = (words, more) => line("removed", words, null, more);
const added = (words, more) => line("added", null, words, more);
const hunk = (header, lines, notes = []) => ({key: header, header, lines, notes: notes.map((text) => ({text}))});

const DIFF = {
  status: "ok",
  notices: [],
  title: "Fuel pump, revision 14",
  left: {label: "As fitted", link: [{href: "#before", text: "Open page"}]},
  right: {label: "As proposed", link: []},
  counts: "Lines added: 2, removed: 2, not known: 1",
  id: "pump",
  fingerprint: "MQ==",
  opened: "MQ==",
  hunks: [
    hunk("Settings", [
      same("pump:"),
      removed("  pressure: 4 bar"),
      added("  pressure: 6 bar", {receipt: [{address: "pressure"}]}),
      same("  inlet: lower"),
      removed("  owner: Ana Reyes"),
    ]),
    hunk("Documents", [line("unknown", "certificate: 2026-10", null), added("drawing: FP-2201-C")]),
  ],
};

const story = (state, {args = {}, play, ...parameters} = {}) => ({
  args: {
    label: "What changes",
    diff: at("/diff/comparison"),
    receiptAction: {
      label: "Where this line came from",
      action: "context_select",
      context: {context: "receipt"},
    },
    ...args,
  },
  parameters: {data: {diff: {comparison: state}}, ...parameters},
  ...(play ? {play} : {}),
});

const says = (...words) => async ({canvasElement}) => {
  const text = textOf(await drawn(canvasElement));
  for (const each of words) await expect(text).toContain(each);
};
const button = (root, name) =>
  deepElements(root).find((element) => element.matches("button") && (textOf(element) === name || element.ariaLabel === name));

/** A line that could not be compared says so, and is neither the same nor a change. */
export const Default = story(DIFF, {play: says("Not known whether it differs", "Lines added: 2")});

export const Unified = story(DIFF, {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(button(surface, "One below the other"));
    await waitFor(() => expect(button(surface, "One below the other")).toHaveAttribute("aria-pressed", "true"));
    await expect(deepElements(surface).filter((element) => element.matches("thead th"))).toHaveLength(1);
  },
});

export const Receipt = {
  ...story(DIFF, {args: {onAction: fn()}}),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(button(surface, "Where this line came from"));
    await waitFor(() => expect(args.onAction).toHaveBeenCalled());
  },
};

export const Changed = story(
  {...DIFF, opened: "Mg==", notices: [{text: "This changed since you opened it. What you see is how it is now."}]},
  {play: says("This changed since you opened it.")},
);

export const Same = story(
  {
    ...DIFF,
    status: "same",
    counts: "Lines added: 0, removed: 0, not known: 0",
    notices: [{text: "There are no differences."}],
    hunks: [],
  },
  {play: says("There are no differences.")},
);

const BLANK = {...DIFF, title: "", counts: "", hunks: [], left: {label: "", link: []}, right: {label: "", link: []}};

/** Nothing is selected. */
export const Empty = story(
  {...BLANK, status: "none", notices: [{text: "Choose something to compare."}]},
  {play: says("Choose something to compare.")},
);

export const Failed = story(
  {
    ...BLANK,
    status: "failed",
    notices: [{text: "This could not be compared."}, {text: "The first version was erased."}],
  },
  {play: says("This could not be compared.", "The first version was erased.")},
);

/** A state that is not one is not drawn as no differences. */
export const Unreadable = story("nothing", {play: says("This could not be compared.")});

const WORDS = "Reinforced stainless mounting bracket for the secondary fuel pump, as fitted after the refit. ".repeat(6);
const LONG = {
  ...DIFF,
  title: WORDS.slice(0, 180),
  left: {label: `As fitted/${"0123456789abcdef".repeat(6)}`, link: DIFF.left.link},
  notices: [{text: "Only the first 2000 of 2012 lines are shown."}],
  hunks: [
    hunk(WORDS.slice(0, 120), [
      same(`        ${"0123456789abcdef".repeat(20)}`),
      removed(WORDS),
      added(WORDS.toUpperCase(), {
        notes: [{text: "Only the first 2000 characters of this line are shown."}],
        receipt: [{address: "x"}],
      }),
      line("unknown", WORDS, WORDS),
    ]),
    hunk("Documents", [line("unknown", null, null)], ["This part could not be read."]),
    ...DIFF.hunks,
  ],
};

const fits = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  await expect(surface.scrollWidth).toBeLessThanOrEqual(surface.clientWidth);
  for (const cell of deepElements(surface).filter((element) => element.matches("pre")))
    await expect(cell.scrollWidth).toBeLessThanOrEqual(cell.clientWidth + 1);
};

export const LongText = story(LONG, {play: fits});

export const Narrow = story(LONG, {
  width: 360,
  play: async (context) => {
    await fits(context);
    // Too narrow for two columns.
    await waitFor(() => expect(button(context.canvasElement, "One below the other")).toHaveAttribute("aria-pressed", "true"));
  },
});
