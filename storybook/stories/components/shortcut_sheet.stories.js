import {expect, userEvent, waitFor} from "storybook/test";

import {componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

const strings = {
  open: "Keyboard shortcuts",
  title: "Keyboard shortcuts",
  where: "A key works while its button is shown and can be pressed, and not while you type.",
  use: "Use single keys",
  off: "They are off. The buttons still work.",
  close: "Close",
};
const groups = [
  {
    label: "On the row that has the focus",
    keys: [
      {key: "r", label: "Remind"},
      {key: "h", label: "Hold"},
    ],
  },
  {label: "On the chosen record", keys: [{key: "v", label: "Approve"}]},
];

export default {
  title: "Catalog/shortcutSheet",
  ...componentMeta("shortcutSheet", {parameters: {wrap: "page"}}),
  args: {groups, strings},
};

const all = (surface, selector) => deepElements(surface).filter((element) => element.matches(selector));

/** Opens the sheet with its button and leaves it open, for the picture. `lines` are the entries that it has. */
const opened = (lines) => async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  await waitFor(() => expect(all(surface, "button").length).toBeGreaterThan(0));
  await userEvent.click(all(surface, "button")[0]);
  const [dialog] = all(surface, "dialog");
  await waitFor(() => expect(dialog.open).toBe(true));
  expect(all(dialog, "li").map(textOf)).toEqual(lines);
  expect(dialog.scrollWidth, "nothing is cut off at its side").toBeLessThanOrEqual(dialog.clientWidth);
};

/** The keys of the acts that the page has, under where each one works. */
export const Open = {play: opened(["R Remind", "H Hold", "V Approve"])};

/** An act that has a long name takes more lines, beside its key. */
export const LongText = {
  args: {
    groups: [
      {
        label: "On the chosen record",
        keys: [
          {key: "v", label: "Approve the invoice for payment with the next run of the week, and tell the one who sent it"},
          {key: "b", label: "Zurückweisungsbestätigungsschreibenversandvorbereitung"},
        ],
      },
    ],
  },
  play: opened([
    "V Approve the invoice for payment with the next run of the week, and tell the one who sent it",
    "B Zurückweisungsbestätigungsschreibenversandvorbereitung",
  ]),
};

/** In a narrow place. */
export const Narrow = {parameters: {width: 360}, play: opened(["R Remind", "H Hold", "V Approve"])};

/** A page without a key has no list, and no button for one. */
export const Nothing = {
  args: {groups: []},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(all(surface, "button, dialog")).toEqual([]);
  },
};
