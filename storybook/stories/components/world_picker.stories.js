import {expect, fireEvent, fn, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

export default {title: "Catalog/worldPicker", ...componentMeta("worldPicker")};

const LIVE = {ref: "", label: "", live: true, refused: false, text: "You are looking at the live records."};
const other = (label) => ({
  ref: "sim:october",
  label,
  live: false,
  refused: false,
  text: `You are looking at ${label}, not at the live records.`,
});
const FORK = {forkAction: {name: "fork_world"}, forkLabel: "Plan from here"};

const story = (state, {args = {}, play, ...parameters} = {}) => ({
  args: {label: "World", world: at("/world"), liveAction: {name: "world", context: {live: true}}, ...args},
  parameters: {data: {world: state}, ...parameters},
  ...(play ? {play} : {}),
});
const says = (words, ...buttons) => async ({canvasElement}) => {
  await expect(textOf(await drawn(canvasElement))).toContain(words);
  const drawnButtons = deepElements(canvasElement).filter((element) => element.matches("button"));
  await expect(drawnButtons.map((button) => textOf(button))).toEqual(buttons);
};

/** Another world: a plan. */
export const Default = story(other("Plan for October"), {
  play: says("You are looking at Plan for October", "Show the live records"),
});

/** Where the surface can make a world from the one shown. */
export const WithFork = story(other("Plan for October"), {
  args: FORK,
  play: says("You are looking at Plan for October", "Show the live records", "Plan from here"),
});

/** The live records are only named where a world can be made from them. */
export const Live = story(LIVE, {args: FORK, play: says("the live records.", "Plan from here")});

/** The button waits for the answer: each click would make a world. */
export const Forking = {
  ...story(LIVE, {args: {...FORK, onAction: fn(() => new Promise(() => {}))}}),
  play: async ({canvasElement}) => {
    await drawn(canvasElement);
    const button = () => deepElements(canvasElement).find((element) => element.matches("button"));
    await fireEvent.click(button());
    await waitFor(() => expect(button()).toHaveAttribute("aria-busy", "true"));
  },
};

/** A world that could not be opened has no records, and nothing to make one from. */
export const Refused = story(
  {
    ref: "nope",
    label: "",
    live: false,
    refused: true,
    text: "This world could not be opened. No records are shown. There is no simulation of that name.",
  },
  {args: FORK, play: says("No records are shown.", "Show the live records")},
);

/** Nothing has been said of the world. It is never taken for the live one. */
export const Empty = story(null, {
  args: FORK,
  play: says("It is not known which records this page shows.", "Show the live records"),
});

const LONG =
  "the rerun of October with the second clinic closed, every referral of the last week moved to the first one, and Verkehrsinfrastrukturfinanzierungsgesellschaft_2026_10_final_final";

export const LongText = story(other(LONG), {args: {...FORK, forkLabel: "Make another plan that starts from this one"}});
export const Narrow = {...LongText, parameters: {...LongText.parameters, width: 360}};
