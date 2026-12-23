import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/chart", ...componentMeta("chart")};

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

// The plot is drawn by an engine that loads on first use, and there is no figure until there is a drawing.
const plotted = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  return waitFor(
    async () => {
      const figure = await find(surface, "figure[role='img']");
      expect(figure.querySelector("svg")).toBeTruthy();
      return figure;
    },
    {timeout: 12000},
  );
};

/** Two lines on a time scale, with a shaded range per week behind them. */
export const Line = {
  args: {...LINE, band: {lowKey: "low", highKey: "high"}},
  parameters: {data: {chart: {weekly: {points: weekly}}}},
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
  parameters: {data: {chart: {weekly: {points: weekly}}}},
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
  parameters: {data: {chart: {weekly: {points: []}}}},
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
  parameters: {data: {chart: {weekly: {points: [], params: {from: "2026-01-05"}}}}},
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
    // The data table behind the chart has long words too, and must not make the page wider.
    await expect(document.documentElement.scrollWidth).toBeLessThanOrEqual(document.documentElement.clientWidth);
  },
};

export const Narrow = {
  args: {...LINE, band: {lowKey: "low", highKey: "high"}},
  parameters: {data: {chart: {weekly: {points: weekly}}}, width: 360},
  play: Line.play,
};

const BUCKETS = [
  [0.05, 0.04, 61],
  [0.15, 0.18, 44],
  [0.25, 0.22, 30],
  [0.35, 0.41, 22],
  [0.45, 0.43, 18],
  [0.55, 0.52, 21],
  [0.65, 0.7, 26],
  [0.75, 0.71, 37],
  [0.85, 0.88, 52],
  [0.95, 0.96, 90],
];
const THRESHOLDS = {lambda_low: 0.55, lambda: 0.72, band_source: "401 labelled replies", band_age: "12 days"};
const buckets = (rows, facts = THRESHOLDS) => rows.map(([predicted, observed, count]) => ({predicted, observed, count, ...facts}));

const CALIBRATION = {
  type: "calibration",
  title: "How often the answer was right",
  x: {key: "predicted", label: "Predicted"},
  series: [{key: "observed", label: "Observed"}],
  count: {key: "count", label: "Replies"},
  rules: [
    {key: "lambda_low", label: "Review from"},
    {key: "lambda", label: "Accept from"},
  ],
  bandSource: {key: "band_source", label: "Set from"},
  bandAge: {key: "band_age", label: "Age"},
  points: at("/chart/calibration/points"),
};
const calibrationData = (points) => ({data: {chart: {calibration: {points}}}});

const part = (surface, name) => find(surface, `[data-role='${name}']`);
// The dots of the plot itself, not of a legend.
const dots = (figure) => [...figure.querySelectorAll("circle")];

/** Predicted against observed. A dot on the diagonal is a bucket that was as right as it said. */
export const Calibration = {
  args: CALIBRATION,
  parameters: calibrationData(buckets(BUCKETS)),
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    await expect(dots(figure).length).toBe(10);
    // Both axes run from 0 to 1: the first bucket is low on the left, the last high on the right.
    const boxes = dots(figure).map((dot) => dot.getBoundingClientRect());
    const left = Math.min(...boxes.map((box) => box.left));
    const right = Math.max(...boxes.map((box) => box.right));
    await expect(boxes.find((box) => box.left === left).top).toBeGreaterThan(boxes.find((box) => box.right === right).top);
    await expect(figure.textContent).toContain("Accept from 0.72");
    await expect(await part(surface, "thresholds")).toHaveTextContent("Set from: 401 labelled replies");
    await expect(await part(surface, "thresholds")).toHaveTextContent("Age: 12 days");
  },
};

/** A bucket with a count of 0 has no dot, even when its row claims a perfect value; a bucket that cannot be read is counted. */
export const CalibrationMissingBuckets = {
  args: CALIBRATION,
  parameters: calibrationData([
    ...buckets(BUCKETS.slice(0, 4)),
    ...buckets([
      [0.45, 0.45, 0],
      [0.55, null, 0],
      [0.65, 0.7, null],
      [0.75, "n/a", 12],
    ]),
    {predicted: 0.85, observed: null, count: 52, ...THRESHOLDS, _masked: {observed: true}},
    ...buckets(BUCKETS.slice(9)),
  ]),
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    await expect(dots(figure).length).toBe(5);
    const words = [...figure.querySelectorAll("text")].filter((text) => text.textContent === "No data");
    await expect(words.length).toBe(2);
    await expect(await part(surface, "no-data")).toHaveTextContent("No data (Predicted): 0.45, 0.55");
    await expect(await part(surface, "not-drawn")).toHaveTextContent(/: 3$/);
    await expect(textOf(await find(surface, "table"))).toContain("Hidden");
  },
};

/** Every bucket has a count of 0: there is no plot, so no diagonal that looks like a perfect calibration. */
export const CalibrationNoData = {
  args: CALIBRATION,
  parameters: calibrationData(buckets(BUCKETS.map(([predicted]) => [predicted, predicted, 0]))),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toContain("No data for this range."));
    await expect(surface.querySelectorAll("figure svg").length).toBe(0);
  },
};

/** The thresholds without a source, and one that the reader may not see. */
export const CalibrationUnknownThresholds = {
  args: CALIBRATION,
  parameters: calibrationData(
    buckets(BUCKETS, {lambda_low: null, lambda: null, band_source: null, band_age: null, _masked: {lambda: true}}),
  ),
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    const facts = await part(surface, "thresholds");
    await expect(facts).toHaveTextContent("Review from: not recorded");
    await expect(facts).toHaveTextContent("Accept from: Hidden");
    await expect(facts).toHaveTextContent("Set from: not recorded");
  },
};

export const CalibrationNarrow = {
  args: {...CALIBRATION, synthetic: true, title: "How often the answer was right (synthetic set)"},
  parameters: {...calibrationData(buckets(BUCKETS)), width: 360},
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
  },
};

// The same numbers on every run: a story is compared by eye.
const spread = (seed) => (Math.sin(seed * 12.9898) * 43758.5453) % 1;
const SAMPLES = WEEKS.flatMap((week, at) =>
  Array.from({length: 24}, (_, path) => ({
    week,
    balance: Math.round(60 + at * 3 + spread(at * 31 + path + 1) * (4 + at * 5)),
  })),
);
const HAPPENED = [
  {at: "2026-09-16", label: "New intake form", tone: "info"},
  {at: "2026-09-18", label: "Office closed", tone: "warning"},
  {at: "2026-10-15", label: "Rates change", tone: "danger"},
];

const DOTS = {
  type: "dots",
  title: "Balance in each simulated week",
  x: {key: "week", label: "Week of"},
  series: [{key: "balance", label: "Balance (simulated)"}],
  simulated: true,
  points: at("/chart/samples/points"),
};
const samplesData = (points) => ({data: {chart: {samples: {points}}}});

/** One dot for each sample: the spread is what there is to see. The label says that no week of it happened. */
export const Dots = {
  args: DOTS,
  parameters: samplesData(SAMPLES),
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    await expect(dots(figure).length).toBe(SAMPLES.length);
    const label = await part(surface, "simulated");
    await expect(label).toHaveTextContent("Simulated");
    await expect(label).toBeVisible();
    await expect(label.closest("figure")).toBeNull();
  },
};

/** Two series of dots over a scale of numbers. A value that is missing, hidden or not a number has no dot. */
export const DotsByNumber = {
  args: {
    type: "dots",
    title: "Days to close, by the size of the case",
    x: {key: "pages", label: "Pages"},
    series: [
      {key: "first", label: "First review"},
      {key: "second", label: "Second review"},
    ],
    points: at("/chart/samples/points"),
  },
  parameters: samplesData([
    ...Array.from({length: 18}, (_, at) => ({
      pages: 4 + at * 5,
      first: Math.round(6 + at * 0.8 + spread(at + 3) * 4),
      second: Math.round(3 + at * 0.4 + spread(at + 40) * 3),
    })),
    {pages: 40, first: null, second: "n/a", _masked: {first: true}},
    {pages: null, first: 8, second: 4},
  ]),
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    await expect(dots(figure).length).toBe(36);
    await expect(await part(surface, "not-drawn")).toHaveTextContent(/: 4$/);
  },
};

/** What happened, over the weeks: a line and a label each, and the same in words below. One is after the last week. */
export const Events = {
  args: {...LINE, events: {key: "x_events"}},
  parameters: {
    data: {
      chart: {
        weekly: {
          points: weekly.map((row) => ({...row, x_events: [...HAPPENED, {at: "2026-11-02", label: "Next review", tone: "gray"}]})),
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    const labels = HAPPENED.map(({label}) => [...figure.querySelectorAll("text")].find((text) => text.textContent.startsWith(label)));
    const boxes = labels.map((label) => label.getBoundingClientRect());
    // Labels that are close in time are on lines of their own.
    await expect(boxes[0].bottom <= boxes[1].top || boxes[1].bottom <= boxes[0].top).toBe(true);
    const items = [...(await part(surface, "events")).querySelectorAll("li")];
    await expect(items.length).toBe(4);
    await expect(items[3]).toHaveTextContent("not on the chart");
    await expect(figure.textContent).not.toContain("Next review");
  },
};

/** Rows that were made up say so above the plot, and before there is one. */
export const Synthetic = {
  args: {...LINE, title: "Cases per week (synthetic set)", synthetic: true},
  parameters: {data: {chart: {weekly: {points: weekly}}}},
  play: async ({canvasElement}) => {
    const figure = await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    const banner = await part(surface, "synthetic");
    await expect(banner).toBeVisible();
    await expect(banner).toHaveTextContent("Synthetic set.");
    await expect(banner.getBoundingClientRect().bottom).toBeLessThanOrEqual(figure.getBoundingClientRect().top);
  },
};

/** Both labels, with empty words sent for them and no rows: they are drawn in English. */
export const LabelsStayWhenEmpty = {
  args: {...DOTS, synthetic: true, strings: {simulated: "", synthetic: ""}},
  parameters: samplesData([]),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(await part(surface, "simulated")).toHaveTextContent("Simulated");
    await expect(await part(surface, "synthetic")).toHaveTextContent("Synthetic set.");
    await expect(textOf(surface)).toContain("No data for this range.");
  },
};

export const EventsNarrowLongText = {
  args: {
    ...DOTS,
    synthetic: true,
    title: "Balance in each simulated week, counted from the day the first supplier changed its rates (synthetic set)",
    events: {key: "x_events"},
  },
  parameters: {
    ...samplesData(
      SAMPLES.map((row, at) =>
        at === 0
          ? {
              ...row,
              x_events: [
                ...HAPPENED,
                {at: "2026-09-17", label: "The intake desk moved to the second floor of the other building", tone: "pending"},
                {at: "2026-10-18", label: "Averyveryverylongunbrokeneventnamewithoutanyspaces-00000000001042", tone: "success"},
              ],
            }
          : row,
      ),
    ),
    width: 360,
  },
  play: async ({canvasElement}) => {
    await plotted(canvasElement);
    const surface = await drawn(canvasElement);
    await expect((await part(surface, "events")).querySelectorAll("li").length).toBe(5);
  },
};
