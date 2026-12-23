import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/calendarView", ...componentMeta("calendarView")};

const WINDOW_ACTION = {name: "query", context: {component: "appointments", query: at("/query")}};

const GRID = {
  id: "grid",
  component: "dataGrid",
  label: "Appointments",
  rowId: "id",
  rows: at("/records"),
  rowActions: [],
  columns: [
    {label: "Title", path: "title"},
    {label: "Starts on", path: "starts_on", format: "datetime"},
  ],
  children: ["empty"],
};
const EMPTY = {id: "empty", component: "emptyState", message: "No appointments in this window.", children: []};

const CHILDREN = [GRID, EMPTY];

const records = [
  {id: "a1", title: "Intake visit", starts_on: "2026-10-03"},
  {id: "a2", title: "Follow-up call", starts_on: "2026-10-16"},
  {id: "a3", title: "Records review", starts_on: "2026-10-16"},
  {id: "a4", title: "Care plan meeting", starts_on: "2026-10-21"},
];

const marks = [
  {date: "2026-10-03", count: 1, label: "2026-10-03 (1)"},
  {date: "2026-10-16", count: 2, label: "2026-10-16 (2)"},
  {date: "2026-10-21", count: 1, label: "2026-10-21 (1)"},
];

const month = {granularity: "month", anchor: "2026-10-01", from: "2026-10-01", to: "2026-10-31", label: "2026-10", scopeLabel: "2026-10", selected: "", marks};

const state = (window, rows = records) => ({query: {window}, records: rows});

const BASE = {
  label: "Appointments",
  granularity: "month",
  window: at("/query/window"),
  windowAction: WINDOW_ACTION,
  children: ["grid"],
};

const parameters = (data, extra = {}) => ({data, children: CHILDREN, ...extra});

/** The month grid marks the days that hold records; the table lists the whole month. */
export const Month = {
  args: BASE,
  parameters: parameters(state(month)),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const text = textOf(surface);
    await expect(text).toContain("October 2026");
    await expect(text).toContain("Care plan meeting");
  },
};

/** Picking a day tells the server which day; the server then answers with the window state. */
export const PickDay = {
  args: BASE,
  parameters: parameters(state(month)),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const day = await find(surface, 'button.day[data-date="2026-10-16"]');
    await userEvent.click(day);
    await waitFor(() => expect(args.onAction).toHaveBeenCalled());
    await expect(args.onAction.mock.calls.at(-1)[0].name).toBe("query");
    await expect(args.onAction.mock.calls.at(-1)[0].context.date).toBe("2026-10-16");
  },
};

/** A day is picked: the list holds that day only, and "All days" clears the pick. */
export const DayPicked = {
  args: BASE,
  parameters: parameters(state({...month, selected: "2026-10-16", scopeLabel: "2026-10-16"}, records.slice(1, 3))),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Records review");
    await expect(textOf(surface)).not.toContain("Care plan meeting");
    await userEvent.click(await findByText(surface, "All days"));
    await waitFor(() => expect(args.onAction).toHaveBeenCalled());
    await expect(args.onAction.mock.calls.at(-1)[0].context.date).toBe("");
  },
};

async function findByText(root, text) {
  let match;
  await waitFor(() => {
    match = deepElements(root).find((element) => element.matches("button") && element.textContent.trim() === text);
    expect(match, `no button ${text}`).toBeTruthy();
  });
  return match;
}

/** A window with no records: no marks, and the table says so in words. */
export const Empty = {
  args: BASE,
  parameters: parameters(state({...month, marks: []}, [])),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("No appointments in this window.");
  },
};

/** The calendar offers a switch between the window sizes it was given. */
export const SwitchSize = {
  args: {...BASE, granularities: ["month", "week", "day"]},
  parameters: parameters(state(month)),
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const week = await findByText(surface, "Week");
    await userEvent.click(week);
    await waitFor(() => expect(args.onAction).toHaveBeenCalled());
    await expect(args.onAction.mock.calls.at(-1)[0].context.granularity).toBe("week");
  },
};

/** The size shown is told by its edge. The sizes to press are words alone, and underlined. */
export const Week = {
  args: {...BASE, granularity: "week", granularities: ["month", "week", "day"]},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const line = async (label) => getComputedStyle(await findByText(surface, label)).textDecorationLine;
    const edge = async (label) => getComputedStyle(await findByText(surface, label)).borderTopColor;
    await expect(await line("Week")).toBe("none");
    await expect(await edge("Week")).not.toBe(await edge("Month"));
    await expect(await edge("Week")).not.toBe("rgba(0, 0, 0, 0)");
  },
  parameters: parameters(
    state(
      {
        granularity: "week",
        anchor: "2026-10-12",
        from: "2026-10-12",
        to: "2026-10-18",
        label: "2026-W42",
        scopeLabel: "2026-W42",
        selected: "",
        marks: marks.slice(1, 2),
      },
      records.slice(1, 3),
    ),
  ),
};

export const Day = {
  args: {...BASE, granularity: "day", granularities: ["month", "week", "day"]},
  parameters: parameters(
    state(
      {
        granularity: "day",
        anchor: "2026-10-16",
        from: "2026-10-16",
        to: "2026-10-16",
        label: "2026-10-16",
        scopeLabel: "2026-10-16",
        selected: "2026-10-16",
        marks: marks.slice(1, 2),
      },
      records.slice(1, 3),
    ),
  ),
};

export const LongText = {
  args: {...BASE, label: "Appointments that the second reviewer asked to be moved after the supplier answered"},
  parameters: parameters(
    state(month, [
      {
        id: "a1",
        title:
          "Follow-up call about the certificate that names a different legal entity from the one on the contract, Averyveryverylongunbrokenreferencenumber-0000000000000001042",
        starts_on: "2026-10-03",
      },
      {id: "a2", title: "Records review", starts_on: "2026-10-16"},
    ]),
  ),
};

export const Narrow = {
  args: BASE,
  parameters: parameters(state(month), {width: 360}),
};
