import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/chart", ...componentMeta("chart")};

// https://github.com/lukegalea/ash_a2ui/issues/244
const FIGURE_ROLE = {a11y: {test: "todo"}};

const WEEKS = ["2026-09-07", "2026-09-14", "2026-09-21", "2026-09-28", "2026-10-05", "2026-10-12", "2026-10-19"];
const OPENED = [18, 22, 19, 27, 24, 31, 28];
const CLOSED = [15, 20, 21, 22, 25, 26, 30];

const weekly = WEEKS.map((week, index) => ({
  week,
  opened: OPENED[index],
  closed: CLOSED[index],
  low: OPENED[index] - 4,
  high: OPENED[index] + 5,
}));

const SERIES = [
  {key: "opened", label: "Opened"},
  {key: "closed", label: "Closed"},
];

const LINE = {
  type: "line",
  title: "Cases per week",
  x: {key: "week", label: "Week of"},
  series: SERIES,
  points: at("/chart/weekly/points"),
};

// The plot is drawn by an engine that loads on first use, so a story waits for its svg.
const plotted = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  const figure = await find(surface, "figure[role='img']");
  await waitFor(() => expect(figure.querySelector("svg")).toBeTruthy(), {timeout: 8000});
  return figure;
};

/** Two lines on a time scale, with a shaded range per week behind them. */
export const Line = {
  args: {...LINE, band: {lowKey: "low", highKey: "high"}},
  parameters: {data: {chart: {weekly: {points: weekly}}}, ...FIGURE_ROLE},
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    await expect(figure).toHaveAttribute("aria-label", "Cases per week: 7 points, 2 series");
    // The y axis is a scale of numbers that grows upwards. Its labels are the ones set to end at the axis.
    const ends = [...figure.querySelectorAll('g[text-anchor="end"] text')];
    const ticks = ends.filter((text) => /^[0-9]+$/.test(text.textContent));
    const values = ticks.map((tick) => Number(tick.textContent));
    const tops = ticks.map((tick) => tick.getBoundingClientRect().top);
    await expect(ends.map((text) => text.textContent)).toContain("Week of →");
    await expect(values.length).toBeGreaterThan(2);
    await expect(values).toEqual([...values].sort((a, b) => a - b));
    await expect(tops).toEqual([...tops].sort((a, b) => b - a));
  },
};

/** A band with fixed numbers marks a range that holds for every week. */
export const ConstantBand = {
  args: {...LINE, series: [SERIES[0]], title: "Opened cases against the target range", band: {low: 20, high: 30}},
  parameters: {data: {chart: {weekly: {points: weekly}}}, ...FIGURE_ROLE},
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
  },
};

export const StackedBar = {
  args: {
    type: "stacked_bar",
    title: "Reviews by team and outcome",
    x: {key: "team", label: "Team"},
    series: [
      {key: "approved", label: "Approved"},
      {key: "returned", label: "Returned"},
      {key: "escalated", label: "Escalated"},
    ],
    points: at("/chart/reviews/points"),
  },
  parameters: {
    ...FIGURE_ROLE,
    data: {
      chart: {
        reviews: {
          points: [
            {team: "Intake", approved: 40, returned: 8, escalated: 2},
            {team: "Billing", approved: 31, returned: 12, escalated: 5},
            {team: "Records", approved: 52, returned: 4, escalated: 1},
            {team: "Scheduling", approved: 27, returned: 9, escalated: 3},
          ],
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
  },
};

/** More series than tone tokens: the colours repeat after the seventh. */
export const ManySeries = {
  args: {
    type: "stacked_bar",
    title: "Cases by queue",
    x: {key: "month", label: "Month"},
    series: ["A", "B", "C", "D", "E", "F", "G", "H"].map((name) => ({key: `q${name}`, label: `Queue ${name}`})),
    points: at("/chart/queues/points"),
  },
  parameters: {
    ...FIGURE_ROLE,
    data: {
      chart: {
        queues: {
          points: ["Aug", "Sep", "Oct"].map((month, row) => ({
            month,
            ...Object.fromEntries(["A", "B", "C", "D", "E", "F", "G", "H"].map((name, i) => [`q${name}`, 4 + ((i * 3 + row * 5) % 9)])),
          })),
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
  },
};

/** Before a run, or a run that found nothing: one line of text, no plot. */
export const Empty = {
  args: LINE,
  parameters: {data: {chart: {weekly: {points: []}}}, ...FIGURE_ROLE},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("No data for this range.");
  },
};

/** The reader fills in the declared params and presses Run: the chart action goes to the server. */
export const WithRun = {
  args: {
    ...LINE,
    params: [
      {key: "from", label: "From", path: "/chart/weekly/params/from"},
      {key: "to", label: "To", path: "/chart/weekly/params/to"},
    ],
    points: at("/chart/weekly/points"),
    runAction: {name: "chart", context: {component: "weekly", params: {}}},
  },
  parameters: {data: {chart: {weekly: {points: [], params: {from: "2026-01-05"}}}}, ...FIGURE_ROLE},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await expect(await find(surface, ".param input")).toHaveValue("2026-01-05");
    const run = await find(surface, "button");
    await expect(run).toHaveTextContent("Run");
    await userEvent.click(run);
    await waitFor(() => expect(args.onAction).toHaveBeenCalled());
    await expect(args.onAction.mock.calls[0][0].name).toBe("chart");
  },
};

export const LongText = {
  args: {
    type: "stacked_bar",
    title:
      "Reviews finished by each team during the quarter, counted by the outcome the second reviewer recorded and not by the first",
    x: {key: "team", label: "The team that owned the case when the review finished"},
    series: [
      {key: "approved", label: "Approved after the supplier sent the corrected certificate"},
      {key: "returned", label: "Returned to the requester for a missing signature"},
    ],
    points: at("/chart/long/points"),
  },
  parameters: {
    ...FIGURE_ROLE,
    data: {
      chart: {
        long: {
          points: [
            {team: "Intake and first contact desk", approved: 40, returned: 8},
            {team: "Averyveryverylongunbrokenteamnamewithoutanyspaces-0000000000000001042", approved: 31, returned: 12},
            {team: "Records", approved: 52, returned: 4},
          ],
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
  },
};

export const Narrow = {
  args: {...LINE, band: {lowKey: "low", highKey: "high"}},
  parameters: {data: {chart: {weekly: {points: weekly}}}, width: 360, ...FIGURE_ROLE},
  play: Line.play,
};
