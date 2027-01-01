// A board whose lanes do not fit its column: what `display :board` sends, in the room that a page at 1280 pixels leaves.

import {expect, waitFor} from "storybook/test";

import {basic, createSurface, deepElements, drawn, find, renderMessages} from "../../support/surface.js";

export default {title: "Surfaces/Board", parameters: {controls: {disable: true}}};

const LANES = ["New", "Triage", "In progress", "In review", "Done"];
const idOf = (name) => name.toLowerCase().replaceAll(" ", "_");

const lane = (name) => [
  basic(`lane_${idOf(name)}`, "Column", {children: [`lane_${idOf(name)}_header`, `card_${idOf(name)}`], weight: 1}),
  basic(`lane_${idOf(name)}_header`, "Text", {text: `### ${name}`}),
  basic(`card_${idOf(name)}`, "Card", {child: `card_${idOf(name)}_text`}),
  basic(`card_${idOf(name)}_text`, "Text", {text: `A task that is ${name.toLowerCase()}`}),
];

const board = (names, width) => ({
  render: () =>
    renderMessages(
      createSurface([
        {id: "root", component: "entityPage", title: "Tasks", children: ["board_tasks"]},
        basic("board_tasks", "Column", {children: ["board_tasks_lanes"]}),
        basic("board_tasks_lanes", "Row", {children: names.map((name) => `lane_${idOf(name)}`)}),
        ...names.flatMap(lane),
      ]),
      {width},
    ),
});

// The frame that scrolls the lanes, and what is drawn over the edge that has more lanes past it.
async function parts(canvasElement) {
  const surface = await drawn(canvasElement);
  const frame = await find(surface, ".board-lanes");
  const cue = (side) => getComputedStyle(frame.parentElement, side === "start" ? "::before" : "::after").opacity;
  return {frame, cue};
}

// A frame is measured when the browser draws it, which on a loaded machine is not at once.
const shadedBy = (cue) => (start, end) => waitFor(() => expect([cue("start"), cue("end")]).toEqual([start, end]), {timeout: 5000});

/** Five lanes in 976 pixels: the edge with more past it is shaded, and the shade follows the scroll. */
export const MoreThanFit = {
  ...board(LANES, 976),
  play: async ({canvasElement}) => {
    const {frame, cue} = await parts(canvasElement);
    const shaded = shadedBy(cue);
    await waitFor(() => expect(frame.scrollWidth).toBeGreaterThan(frame.clientWidth), {timeout: 5000});
    await shaded("0", "1");
    frame.scrollLeft = 200;
    await shaded("1", "1");
    frame.scrollLeft = frame.scrollWidth;
    await shaded("1", "0");
    frame.scrollLeft = 0;
    await shaded("0", "1");
    await expect(deepElements(canvasElement).filter((element) => element.matches(".board-lanes"))).toHaveLength(1);
  },
};

/** Lanes that fit have no shade. */
export const AllFit = {
  ...board(LANES.slice(0, 2), 976),
  play: async ({canvasElement}) => {
    const {frame, cue} = await parts(canvasElement);
    await expect(frame.scrollWidth).toBeLessThanOrEqual(frame.clientWidth + 1);
    await expect([cue("start"), cue("end")]).toEqual(["0", "0"]);
  },
};
