import {expect, fireEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

export default {title: "Catalog/presetTabs", ...componentMeta("presetTabs")};

const PRESETS = [
  {label: "Open", value: "open"},
  {label: "Mine", value: "mine"},
  {label: "Closed", value: "closed"},
];

const ACTION = {name: "query", context: {query: at("/query"), component: "tickets", page: 1}};

const story = (query, {args = {}, play, ...parameters} = {}) => ({
  args: {
    label: "View",
    options: PRESETS,
    value: at("/query/preset"),
    counts: at("/query/presetCounts"),
    action: ACTION,
    ...args,
  },
  parameters: {data: {query}, ...parameters},
  ...(play ? {play} : {}),
});

const tabs = (canvasElement) => deepElements(canvasElement).filter((element) => element.matches('[role="tab"]'));

/** One tab for each preset, with its count. The chosen one is marked. */
export const Default = story(
  {preset: "open", presetCounts: {open: 12, mine: 3, closed: 140}},
  {
    play: async ({canvasElement}) => {
      await drawn(canvasElement);
      await expect(tabs(canvasElement).map((tab) => textOf(tab))).toEqual(["Open 12", "Mine 3", "Closed 140"]);
      await expect(tabs(canvasElement)[0]).toHaveAttribute("aria-selected", "true");
    },
  },
);

/** Choosing a tab marks it and asks for its records. */
export const Choosing = story(
  {preset: "open", presetCounts: {open: 12, mine: 3, closed: 140}},
  {
    play: async ({canvasElement}) => {
      await drawn(canvasElement);
      await fireEvent.click(tabs(canvasElement)[2]);
      await waitFor(() => expect(tabs(canvasElement)[2]).toHaveAttribute("aria-selected", "true"));
    },
  },
);

/** Without counts, and with All for a query that has no preset of its own. */
export const WithoutCounts = story(
  {preset: ""},
  {args: {options: [{label: "All", value: ""}, ...PRESETS], counts: undefined}},
);

const LONG = [
  {label: "Waiting for the clinic to send the referral back", value: "waiting"},
  {label: "Verkehrsinfrastrukturfinanzierungsgesellschaft", value: "long"},
  ...PRESETS,
];

export const LongText = story(
  {preset: "long", presetCounts: {waiting: 1204, long: 7, open: 12, mine: 3, closed: 140}},
  {args: {options: LONG}},
);
export const Narrow = {...LongText, parameters: {...LongText.parameters, width: 360}};
