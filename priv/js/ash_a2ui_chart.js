/**
 * The chart engine for AshA2ui `:chart` components, as its own bundle.
 *
 * Observable Plot (ISC) draws SVG with marks and axes that default to
 * `currentColor`; series colours arrive resolved in `spec.colors`. The
 * admin catalog's `chart` element loads it only when a chart appears on a
 * surface, through the `loadChart` dependency of `createAshAdminCatalog`.
 * This file is the module that loader imports: it is the one place
 * `@observablehq/plot` is imported, so the host bundles it separately
 * from app.js.
 *
 * The host owns the `@observablehq/plot` npm dependency (like `mermaid`
 * and `lit`, nothing is bundled here). Wire it as a second esbuild entry
 * point (an IIFE bundle has no exports, so the engine also publishes
 * itself on `window.AshA2uiChart`):
 *
 *   loadChart: () => import("/assets/js/ash_a2ui_chart.js")
 *     .then(() => window.AshA2uiChart)
 *
 * `render(spec)` returns a node (a `figure`-shaped div holding the SVG and,
 * for several series, the legend) for
 * `{type, points, x: {key, label}, series: [{key, label}], band, colors}`,
 * and from 3.51 `rules`, `count`, `events` and `muted`:
 *
 *   - `:line` — one line per series over x (a time scale when every x
 *     parses as a date or time, else a category scale in
 *     first-appearance order), a horizontal grid, and the optional band
 *     drawn behind the lines (`band.low`/`high` numbers, a rectangle;
 *     `band.lowKey`/`highKey`, a per-x area) with a line at each edge.
 *   - `:stacked_bar` — one stacked bar per x value, series in declared
 *     order, with a legend.
 *   - `:dots` — one dot per row and series. Many rows may share an x (a
 *     distribution), and x is a number scale when every x is a number.
 *   - `:calibration` — predicted against observed, both from 0 to 1, over
 *     the line where they are equal. A dot's area follows its bucket's
 *     count. `rules` (`[{label, values}]`) are upright lines at a predicted
 *     value. A bucket whose count is 0 is the word for it and no dot.
 *
 * `events` (`[{at, label, color}]`, on `:line` and `:dots`) are upright
 * lines with their label above the plot. The element lists every event in
 * words, so one that has no place on the x axis is not lost.
 *
 * A point whose x, series (or band key) value is missing or not a number is
 * left out of the plot; the element keeps it in the data table. Which rows
 * those are is decided in `ash_a2ui_chart_data.js`, for both.
 */

import * as Plot from "@observablehq/plot";

import {buckets, cut, dotsOf, fraction, number, packLabels, xScale} from "./ash_a2ui_chart_data.js";

const LABEL_LINE = 14;
const STYLE = {background: "transparent", fontFamily: "inherit"};

// Upright lines with their labels on lines of their own above the plot. `items` are `{x, fraction, label, color}`;
// `top` is the room the axis label keeps at the top.
function uprights(items, {width, marginLeft, marginRight}) {
  const placed = packLabels(items, {width: width - marginLeft - marginRight});
  const lines = Math.max(0, ...placed.map(({line}) => (line === null ? 0 : line + 1)));
  const marks = placed.flatMap(({x, label, end, line, color, title}) => [
    Plot.ruleX([x], {stroke: color, strokeWidth: 1.5, insetTop: line === null ? 0 : -(line * LABEL_LINE + 10), title: () => title}),
    ...(line === null
      ? []
      : [
          Plot.text([x], {
            x: (value) => value,
            text: () => label,
            frameAnchor: "top",
            textAnchor: end ? "end" : "start",
            dx: end ? -4 : 4,
            dy: -(line * LABEL_LINE + 8),
            lineAnchor: "bottom",
            fill: "currentColor",
            fontSize: 11,
          }),
        ]),
  ]);
  return {marks, room: lines * LABEL_LINE};
}

function calibration({points, x, series, count, rules = [], colors, muted, noData = "No data", width = 640}) {
  const wide = Math.min(width, 520);
  const size = {width: wide, height: Math.round(wide * 0.85), marginLeft: 44, marginRight: 20};
  const found = buckets(points, {x: x.key, y: series[0].key, count: count.key});
  const most = Math.max(...found.drawn.map((bucket) => bucket.count));
  const upright = uprights(
    rules.flatMap(({label, values}) =>
      values
        .filter((value) => value >= 0 && value <= 1)
        .map((value) => ({x: value, fraction: value, label: `${label} ${value}`, color: muted, title: `${label} ${value}`})),
    ),
    size,
  );

  return Plot.plot({
    ...size,
    marginTop: 28 + upright.room,
    height: size.height + upright.room,
    marks: [
      Plot.line([[0, 0], [1, 1]], {stroke: muted, strokeWidth: 1}),
      ...upright.marks,
      // Words, not a mark: anything drawn at a height would read as an observed value.
      Plot.text(found.noData.filter((value) => typeof value === "number"), {
        x: (value) => value,
        text: () => noData,
        frameAnchor: "bottom",
        rotate: -90,
        textAnchor: "start",
        lineAnchor: "bottom",
        dx: -2,
        dy: -6,
        fill: muted,
        stroke: "var(--am-chart-surface, transparent)",
        strokeWidth: 3,
        fontSize: 11,
      }),
      Plot.dot(found.drawn, {
        x: "x",
        y: "y",
        // The area follows the count, and the smallest is still easy to see.
        r: (bucket) => 4 + 10 * Math.sqrt(bucket.count / most),
        fill: colors[0],
        fillOpacity: 0.85,
        stroke: "var(--am-chart-surface, transparent)",
        strokeWidth: 2,
        title: (bucket) => `${x.label} ${bucket.x}\n${series[0].label} ${bucket.y}\n${count.label} ${bucket.count}`,
      }),
    ],
    x: {type: "linear", domain: [0, 1], ticks: 5, label: x.label ?? null},
    y: {type: "linear", domain: [0, 1], ticks: 5, grid: true, label: series[0].label ?? null},
    r: {type: "identity"},
    style: STYLE,
  });
}

// The band behind the lines: a rectangle when the band is two numbers, a per-x area when it is two row keys, a line at
// each edge.
function bandMarks(points, band, color, placeX) {
  if (band.low !== undefined && band.high !== undefined) {
    return [
      Plot.rectY([band], {y1: "low", y2: "high", fill: color, fillOpacity: 0.12}),
      Plot.ruleY([band.low], {stroke: color, strokeOpacity: 0.5}),
      Plot.ruleY([band.high], {stroke: color, strokeOpacity: 0.5}),
    ];
  }
  const rows = points
    .map((point) => ({x: placeX(point), low: number(point[band.lowKey]), high: number(point[band.highKey])}))
    .filter((row) => row.x !== null && row.low !== null && row.high !== null);

  return [
    Plot.areaY(rows, {x: "x", y1: "low", y2: "high", fill: color, fillOpacity: 0.12}),
    // The edges follow the rows. A rule at the key's name would make the
    // whole y axis a list of words, in the order they first appear.
    Plot.lineY(rows, {x: "x", y: "low", stroke: color, strokeOpacity: 0.5}),
    Plot.lineY(rows, {x: "x", y: "high", stroke: color, strokeOpacity: 0.5}),
  ];
}

// The words of a category axis, cut to the room each has. When that is less than a short word, only every nth is named;
// the data table has them all.
function ticksThatFit(domain, width) {
  const every = Math.ceil(36 / (width / domain.length));
  const most = Math.max(3, Math.floor((width / domain.length) * every / 6.5));
  return {tickFormat: (value, index) => (index % every === 0 ? cut(String(value), most) : "")};
}

function overX({type, points, x, series, band, events = [], colors, muted, width = 640}) {
  const scale = xScale(points, x.key, {numeric: type === "dots"});
  const placeX = (point) => scale.of(point[x.key]);
  const size = {width, marginLeft: 44, marginRight: 20};
  const height = Math.round(Math.max(width * 0.625, 240));
  const marks = [];

  if (band && type === "line") marks.push(...bandMarks(points, band, colors[0], placeX));

  if (type === "stacked_bar") {
    // Long form: one row per (x, series), so the bar stacks in declared
    // order and the legend names the series.
    const long = points.flatMap((point) =>
      series.map(({key, label}) => ({x: placeX(point), value: number(point[key]), series: label})),
    );
    marks.push(
      Plot.barY(long.filter((row) => row.x !== null && row.value !== null), {x: "x", y: "value", fill: "series"}),
      Plot.ruleY([0]),
    );
  } else if (type === "dots") {
    const {drawn} = dotsOf(points, x.key, series, scale);
    const crowded = drawn.length > 60;
    marks.push(
      Plot.dot(drawn, {
        x: "x",
        y: "y",
        r: crowded ? 3 : 4,
        fill: (dot) => colors[dot.series % colors.length],
        fillOpacity: crowded ? 0.45 : 0.85,
        title: (dot) => `${series[dot.series].label} ${dot.y}`,
      }),
    );
  } else {
    for (const [index, {key}] of series.entries()) {
      marks.push(
        Plot.line(
          points.map((point) => ({x: placeX(point), value: number(point[key])})).filter((row) => row.x !== null && row.value !== null),
          {x: "x", y: "value", stroke: colors[index % colors.length], curve: "linear"},
        ),
      );
    }
    marks.push(Plot.ruleY([0]));
  }

  const upright = uprights(
    events
      .map((event) => ({
        x: scale.of(event.at),
        fraction: fraction(scale, event.at),
        label: event.label,
        color: event.color ?? muted,
        title: `${event.label} ${event.at}`.trim(),
      }))
      .filter((event) => event.fraction !== null),
    size,
  );
  marks.push(...upright.marks);

  const kind = type === "stacked_bar" ? "band" : {time: "time", linear: "linear", category: "point"}[scale.kind];
  return Plot.plot({
    ...size,
    marginTop: 20 + upright.room,
    height: height + upright.room,
    marks,
    // Bars sit on a band scale (one band per x value); lines and dots take
    // the time scale when the x parses as dates, else the point scale.
    // Without a label Plot writes the name of our own field ("x", "value").
    x: {
      type: kind,
      // Room for a whole dot at each end.
      ...(type === "dots" ? {inset: 8} : {}),
      label: x.label ?? null,
      // A category scale keeps the rows' order; Plot sorts the words itself.
      ...(scale.kind === "category" ? {domain: scale.domain, ...ticksThatFit(scale.domain, width - 64)} : {}),
    },
    y: {grid: true, label: null, ...(type === "dots" ? {insetBottom: 6} : {})},
    color: series.length > 1 ? {legend: true, domain: series.map(({label}) => label), range: colors} : undefined,
    style: STYLE,
  });
}

export function render(spec) {
  const figure = document.createElement("div");
  if (spec.points.length === 0) return figure;

  const plot = spec.type === "calibration" ? calibration(spec) : overX(spec);

  // Plot labels its mark groups (aria-label="bar", "rule", ...) — attributes
  // axe reads as prohibited on those SVG elements, and redundant here: the
  // figure carries role="img" with its own label and the data table speaks
  // for the rows. The marks keep everything else.
  plot.querySelectorAll("[aria-label]").forEach((node) => node.removeAttribute("aria-label"));
  figure.append(plot);
  return figure;
}

// An IIFE bundle has no exports, so the engine publishes itself for the
// loader (`loadChart` in the host's app.js resolves to this).
Object.assign(globalThis, {AshA2uiChart: {render}});
