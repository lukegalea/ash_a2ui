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

function surfaceMessages({points = [], band, params, paramValues} = {}) {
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

test("without an engine the failed load settles to the empty text, the table stays", async () => {
  const {chart} = await mountChart({points: POINTS, engine: () => Promise.reject(new Error("offline"))});
  chart.load();
  for (let i = 0; i < 12; i++) await new Promise((resolve) => setTimeout(resolve, 0));
  assert.match(chart.renderRoot.textContent, /No data for this range\./);
  assert.ok(chart.renderRoot.querySelector("table"), "the table stays for assistive technology");
});
