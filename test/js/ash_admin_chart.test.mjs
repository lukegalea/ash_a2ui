// Admin catalog 3.13: the chart element. In happy-dom with a stand-in
// engine: the figure's accessible label, the captioned data table as a
// SIBLING of the role="img" figure (role="img" makes descendants
// presentational — the table is what assistive technology reads), the
// skeleton while the engine loads, the empty text before a run and on a
// zero-row result, and the band passed through to the engine.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook} from "./harness.mjs";

async function settle(rounds = 8) {
  for (let i = 0; i < rounds; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deep(root, selector) {
  const found = root.querySelector(selector);
  if (found) return found;
  for (const node of root.querySelectorAll("*")) {
    const inner = node.shadowRoot && deep(node.shadowRoot, selector);
    if (inner) return inner;
  }
  return null;
}

const SERIES = [
  {key: "length", label: "Length"},
  {key: "score", label: "Score"},
];

const POINTS = [
  {word: "w1", length: 1, score: 5, low: 0.5, high: 2.5},
  {word: "w2", length: 2, score: 4, low: 1, high: 3},
];

function surfaceMessages({points = [], band, params, paramValues, ...declared} = {}) {
  return [
    {
      version: "1.0",
      createSurface: {
        surfaceId: "s1",
        catalogId: admin.id,
        components: [
          {id: "root", component: "Column", children: ["chart_curve_chart"]},
          {
            id: "chart_curve_chart",
            component: "chart",
            type: "line",
            title: "Glucose curve",
            x: {key: "word", label: "Word"},
            series: SERIES,
            band: band,
            params: params,
            points: {"@path": "/chart/curve/points"},
            ...declared,
          },
        ],
        dataModel: {chart: {curve: {points, params: paramValues}}},
      },
    },
  ];
}

async function mountChart({engine, ...options} = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.processMessages(surfaceMessages(options));
  const element = document.createElement("a2ui-surface");
  document.body.replaceChildren(element);
  element.surface = hook.processor.getSurface("s1");
  await settle();
  const chart = deep(element, "ash-admin-chart");
  assert.ok(chart, "the chart renders");

  if (engine) {
    // The stand-in engine, handed to the element's load the way the host's
    // loadChart dependency would resolve it.
    globalThis.__testChartEngine = {render: (spec) => stubEngine(spec)};
    chart.load = () => {
      chart._spec = {
        type: chart.props.type,
        points: chart.props.points,
        x: chart.props.x,
        series: chart.props.series,
        band: chart.props.band,
      };
      chart.loads = (chart.loads ?? 0) + 1;
      chart._engine = "loading";
      return Promise.resolve()
        .then(() => engine())
        .then((resolved) => {
          chart._svg = resolved.render(chart._spec);
          chart._engine = "ready";
        })
        .catch(() => {
          chart._svg = null;
          chart._engine = "failed";
        });
    };
  }

  return {hook, element, chart};
}

const stubEngine = (spec) => {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.dataset.series = JSON.stringify(spec.series.map(({key}) => key));
  svg.dataset.band = JSON.stringify(spec.band ?? null);
  return svg;
};

test("empty before a run: the empty text, no engine load, no skeleton", async () => {
  let loads = 0;
  const {chart} = await mountChart({
    engine: () => {
      loads += 1;
      return Promise.reject(new Error("should not load"));
    },
  });

  assert.match(chart.renderRoot.textContent, /No data for this range\./);
  assert.equal(chart.renderRoot.querySelector(".skeleton"), null);
  assert.equal(loads, 0);
});

test("a declared param is an input bound to its reserved path", async () => {
  const params = [
    {key: "from", label: "From", path: "/chart/curve/params/from"},
    {key: "to", label: "To", path: "/chart/curve/params/to"},
  ];
  const {element, chart} = await mountChart({params, paramValues: {from: "2026-01-01"}});
  const [from, to] = chart.renderRoot.querySelectorAll(".param input");

  assert.equal(from.value, "2026-01-01");
  assert.equal(to.value, "", "a param without a value is empty");

  to.value = "2026-03-31";
  to.dispatchEvent(new window.Event("input", {bubbles: true}));
  assert.equal(element.surface.dataModel.get("/chart/curve/params/to"), "2026-03-31");
});

test("points: the engine loads on first use, the svg renders inside the figure", async () => {
  const {chart} = await mountChart({points: POINTS, engine: async () => ({render: stubEngine})});
  chart.load();
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));

  const figure = chart.renderRoot.querySelector("figure[role='img']");
  assert.ok(figure, "the figure");
  assert.equal(figure.getAttribute("aria-label"), "Glucose curve: 2 points, 2 series");
  assert.ok(figure.querySelector("svg"), "the svg");
  const svg = figure.querySelector("svg");
  assert.deepEqual(JSON.parse(svg.dataset.series), ["length", "score"]);
});

test("the data table is a sibling of the figure, captioned, one column per series", async () => {
  const {chart} = await mountChart({points: POINTS, engine: async () => ({render: stubEngine})});
  chart.load();
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));

  const table = chart.renderRoot.querySelector("table");
  assert.ok(table, "the table");
  assert.ok(!table.closest("figure[role='img']"), "the table is not inside the role=img figure");
  assert.match(table.querySelector("caption").textContent, /Glucose curve/);
  const headers = [...table.querySelectorAll("thead th")].map((th) => th.textContent.trim());
  assert.deepEqual(headers, ["Word", "Length", "Score"]);
  const rows = [...table.querySelectorAll("tbody tr")].map((row) =>
    [...row.querySelectorAll("td")].map((td) => td.textContent.trim()),
  );
  assert.deepEqual(rows, [
    ["1", "5"],
    ["2", "4"],
  ]);
});

test("the band reaches the engine", async () => {
  const {chart} = await mountChart({
    points: POINTS,
    band: {lowKey: "low", highKey: "high"},
    engine: async () => ({render: stubEngine}),
  });
  chart.load();
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));

  const svg = chart.renderRoot.querySelector("svg");
  assert.deepEqual(JSON.parse(svg.dataset.band), {lowKey: "low", highKey: "high"});
});

test("a zero-row run clears to the empty text", async () => {
  const {hook, chart} = await mountChart({points: POINTS, engine: async () => ({render: stubEngine})});
  chart.load();
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));
  assert.ok(chart.renderRoot.querySelector("svg"), "drawn first");

  hook.processor.getSurface("s1").dataModel.set("/chart/curve/points", []);
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));

  assert.match(chart.renderRoot.textContent, /No data for this range\./);
  assert.equal(chart.renderRoot.querySelector("svg"), null);
});

test("without an engine the failed load says so, the table stays", async () => {
  const {chart} = await mountChart({points: POINTS, engine: () => Promise.reject(new Error("offline"))});
  chart.load();
  for (let i = 0; i < 12; i++) await new Promise((resolve) => setTimeout(resolve, 0));
  assert.match(chart.renderRoot.textContent, /The chart could not be drawn\./);
  assert.doesNotMatch(chart.renderRoot.textContent, /No data for this range\./, "there are rows, so it is not empty");
  assert.ok(chart.renderRoot.querySelector("table"), "the table stays for assistive technology");
});

// Admin catalog 3.51: calibration, dots, events, and the labels for rows that are not real ones.

const drawn = async (options) => {
  const mounted = await mountChart({engine: async () => ({render: stubEngine}), ...options});
  mounted.chart.load();
  await settle(10);
  return mounted;
};

const role = (chart, name) => chart.renderRoot.querySelector(`[data-role='${name}']`);

test("the title, the labels and the notes are outside the figure, which has its role only around a drawing", async () => {
  const {chart} = await drawn({points: POINTS, simulated: true, synthetic: true});
  const figure = chart.renderRoot.querySelector("figure");
  assert.equal(figure.getAttribute("role"), "img");
  assert.equal(figure.querySelector("figcaption"), null, "a figure with a caption may not be an image");
  for (const element of [chart.renderRoot.querySelector(".title"), role(chart, "simulated"), role(chart, "synthetic")]) {
    assert.ok(element);
    assert.equal(element.closest("figure"), null);
  }

  const empty = await mountChart({points: []});
  assert.equal(empty.chart.renderRoot.querySelector("[role='img']"), null);
});

test("simulated and synthetic are said in every state, and nothing sent takes them away", async () => {
  const says = (chart, words = ["Simulated", "Synthetic set"]) => {
    assert.equal(role(chart, "simulated").textContent.trim(), words[0]);
    assert.ok(role(chart, "synthetic").textContent.includes(words[1]));
  };
  const both = {simulated: true, synthetic: true};

  says((await mountChart({points: [], ...both})).chart);
  says((await mountChart({points: POINTS, ...both})).chart);
  says((await drawn({points: POINTS, ...both})).chart);
  const failed = await mountChart({points: POINTS, ...both, engine: () => Promise.reject(new Error("offline"))});
  await failed.chart.load();
  await settle();
  says(failed.chart);

  for (const strings of [{}, {simulated: "", synthetic: "  "}, {simulated: null, synthetic: 3}]) {
    says((await mountChart({points: [], ...both, strings})).chart);
  }
  says((await mountChart({points: [], ...both, strings: {simulated: "Simulé", synthetic: "Jeu fictif"}})).chart, ["Simulé", "Jeu fictif"]);
  // Anything but an explicit no is a yes.
  says((await mountChart({points: [], simulated: "yes", synthetic: 0})).chart);
});

test("a chart that declares neither says neither", async () => {
  for (const options of [{}, {simulated: false, synthetic: false}]) {
    const {chart} = await mountChart({points: POINTS, ...options});
    assert.equal(role(chart, "simulated"), null);
    assert.equal(role(chart, "synthetic"), null);
  }
});

const CALIBRATION = {
  type: "calibration",
  title: "Calibration",
  x: {key: "predicted", label: "Predicted"},
  series: [{key: "observed", label: "Observed"}],
  count: {key: "count", label: "Replies"},
  rules: [
    {key: "lambda_low", label: "Review from"},
    {key: "lambda", label: "Accept from"},
  ],
  bandSource: {key: "band_source", label: "Source"},
  bandAge: {key: "band_age", label: "Age"},
};
const FACTS = {lambda_low: 0.55, lambda: "0.72", band_source: "240 labelled replies", band_age: "12 days"};

const texts = (chart, selector) =>
  [...chart.renderRoot.querySelectorAll(selector)].map((node) => node.textContent.replace(/\s+/g, " ").trim());

test("a calibration says its thresholds, their source and age, and which buckets have no data", async () => {
  const points = [
    {predicted: 0.1, observed: 0.12, count: 30, ...FACTS},
    {predicted: 0.5, observed: 0.5, count: 0, ...FACTS},
    {predicted: 0.9, observed: null, count: 12, ...FACTS},
  ];
  const {chart} = await drawn({points, ...CALIBRATION});

  assert.deepEqual(texts(chart, "[data-role='thresholds'] span"), [
    "Review from: 0.55",
    "Accept from: 0.72",
    "Source: 240 labelled replies",
    "Age: 12 days",
  ]);
  assert.deepEqual(texts(chart, "[data-role='no-data']"), ["No data (Predicted): 0.5"]);
  assert.match(texts(chart, "[data-role='not-drawn']")[0], /: 1$/);
  assert.deepEqual(texts(chart, "thead th"), ["Predicted", "Observed", "Replies"]);
  // The bucket with nothing in it is not read out as a perfect one.
  assert.deepEqual(texts(chart, "tbody tr:nth-child(2) td"), ["No data", "0"]);
  assert.equal(chart.renderRoot.querySelector("figure").getAttribute("aria-label"), "Calibration: 1 points, 1 series");
});

test("a calibration with nothing to draw has no plot, so no line of a perfect one", async () => {
  const perfect = {predicted: 0.5, observed: 0.5};
  for (const points of [
    [],
    [{...perfect, count: 0}],
    [{...perfect, count: null}],
    [{...perfect}],
    [{...perfect, count: "many"}],
    [{...perfect, count: -1}],
    [{predicted: null, observed: 0.5, count: 4}],
    [{predicted: 0.5, observed: null, count: 4, _masked: {observed: true}}],
    [{predicted: 0.5, observed: "n/a", count: 4}],
    [{predicted: 50, observed: 48, count: 4}],
    [null, "row", 3],
  ]) {
    const {chart} = await mountChart({points, ...CALIBRATION, engine: async () => ({render: stubEngine})});
    await settle();
    assert.match(chart.renderRoot.querySelector(".plot").textContent, /No data for this range\./, JSON.stringify(points));
    assert.equal(chart.renderRoot.querySelector("svg"), null);
    assert.equal(chart.renderRoot.querySelector("[role='img']"), null);
    assert.equal(chart.loads, undefined, "the engine is not asked");
  }
});

test("a threshold, source or age that is missing or forbidden is said to be", async () => {
  const bucket = {predicted: 0.4, observed: 0.5, count: 4, lambda: null, band_source: null, band_age: ""};
  const missing = await drawn({points: [bucket], ...CALIBRATION});
  assert.deepEqual(texts(missing.chart, "[data-role='thresholds'] strong"), Array(4).fill("not recorded"));

  const masked = await drawn({points: [{...bucket, _masked: {lambda: true, band_source: true}}], ...CALIBRATION});
  assert.deepEqual(texts(masked.chart, "[data-role='thresholds'] strong"), ["not recorded", "Hidden", "Hidden", "not recorded"]);
});

test("dots: a value that has no place is counted, a forbidden one reads Hidden in the table", async () => {
  const points = [
    {word: 1, length: 3},
    {word: 1, length: null, _masked: {length: true}},
    {word: 2, length: "n/a"},
    {word: null, length: 4},
  ];
  const {chart} = await drawn({type: "dots", points, series: [SERIES[0]]});
  assert.match(texts(chart, "[data-role='not-drawn']")[0], /: 3$/);
  assert.deepEqual(texts(chart, "tbody td"), ["3", "Hidden", "n/a", "4"]);
});

test("events: each once, in words, with the ones that have no place said to be", async () => {
  const opened = {at: "2026-03-02", label: "New intake form", tone: "info"};
  const points = [
    {week: "2026-03-01", length: 1, x_events: [opened]},
    {week: "2026-03-08", length: 2, x_events: [opened, {at: "2026-05-01", label: "Later", tone: "nope"}, {at: null, label: "Undated"}, null, 4, {}]},
    {week: "2026-03-15", length: 3, x_events: "not a list"},
  ];
  const {chart} = await drawn({points, x: {key: "week", label: "Week"}, events: {key: "x_events", label: "Events"}});
  const items = texts(chart, "[data-role='events'] li");
  assert.equal(items.length, 3);
  assert.match(items[0], /^New intake form/);
  assert.doesNotMatch(items[0], /not on the chart/);
  assert.match(items[1], /not on the chart/);
  assert.equal(items[2], "Undated not recorded (not on the chart)");

  const masked = await drawn({points: [{word: "w1", length: 1, x_events: null, _masked: {x_events: "no"}}], events: {key: "x_events"}});
  assert.deepEqual(texts(masked.chart, "[data-role='events']"), ["Events: Hidden"]);
  const none = await drawn({points: POINTS, events: {key: "x_events"}});
  assert.equal(role(none.chart, "events"), null);
});

test("rows that change are drawn again, and a run after an empty one is drawn", async () => {
  const {hook, chart} = await mountChart({points: POINTS, engine: async () => ({render: stubEngine})});
  const write = async (points) => {
    hook.processor.getSurface("s1").dataModel.set("/chart/curve/points", points);
    await settle(10);
  };
  const before = chart.loads ?? 0;
  await write([{word: "w1", length: 9, score: 1}]);
  assert.equal(chart.loads, before + 1, "one draw for the new rows");
  await write([]);
  assert.equal(chart.renderRoot.querySelector("svg"), null);
  await write(POINTS);
  assert.equal(chart.loads, before + 2);
  assert.ok(chart.renderRoot.querySelector("svg"), "no skeleton left behind");
});
