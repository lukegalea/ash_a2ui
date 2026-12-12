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
 * `{type, points, x: {key, label}, series: [{key, label}], band, colors}`:
 *
 *   - `:line` — one line per series over x (a time scale when every x
 *     parses as a date or time, else a category scale in
 *     first-appearance order), a horizontal grid, and the optional band
 *     drawn behind the lines (`band.low`/`high` numbers, a rectangle;
 *     `band.lowKey`/`highKey`, a per-x area) with a line at each edge.
 *   - `:stacked_bar` — one stacked bar per x value, series in declared
 *     order, with a legend.
 *
 * A point whose series (or band key) value is not a number is left out of
 * the plot; the element keeps it in the data table.
 */

import * as Plot from "@observablehq/plot";

function parseDate(value) {
  return value instanceof Date ? value : typeof value === "string" && !isNaN(Date.parse(value)) ? new Date(value) : null;
}

export function render(spec) {
  const {type, points, x, series, band, colors} = spec;
  const xKey = x.key;

  const dates = points.every((point) => parseDate(point[xKey]));
  const toX = (point) => (dates ? parseDate(point[xKey]) : String(point[xKey]));

  const figure = document.createElement("div");

  if (points.length === 0) {
    return figure;
  }

  const marks = [];

  // The band behind the lines: a rectangle when the band is two numbers, a
  // per-x area when it is two row keys, a rule at each edge.
  if (band && type === "line") {
    const color = colors[0];

    if (band.low !== undefined && band.high !== undefined) {
      marks.push(
        Plot.rectY([band], {y1: "low", y2: "high", fill: color, fillOpacity: 0.12}),
        Plot.ruleY([band.low], {stroke: color, strokeOpacity: 0.5}),
        Plot.ruleY([band.high], {stroke: color, strokeOpacity: 0.5}),
      );
    } else {
      const rows = points
        .map((point) => ({
          x: toX(point),
          low: typeof point[band.lowKey] === "number" ? point[band.lowKey] : null,
          high: typeof point[band.highKey] === "number" ? point[band.highKey] : null,
        }))
        .filter((row) => row.low !== null && row.high !== null);

      marks.push(
        Plot.areaY(rows, {x: "x", y1: "low", y2: "high", fill: color, fillOpacity: 0.12}),
        // The edges follow the rows. A rule at the key's name would make the
        // whole y axis a list of words, in the order they first appear.
        Plot.lineY(rows, {x: "x", y: "low", stroke: color, strokeOpacity: 0.5}),
        Plot.lineY(rows, {x: "x", y: "high", stroke: color, strokeOpacity: 0.5}),
      );
    }
  }

  if (type === "stacked_bar") {
    // Long form: one row per (x, series), so the bar stacks in declared
    // order and the legend names the series.
    const long = points.flatMap((point) =>
      series.map(({key, label}, index) => ({
        x: toX(point),
        value: typeof point[key] === "number" ? point[key] : null,
        series: label,
        color: colors[index % colors.length],
      })),
    );

    marks.push(
      Plot.barY(
        long.filter((row) => row.value !== null),
        {x: "x", y: "value", fill: "series", xDomain: [...new Set(long.map((row) => row.x))]},
      ),
    );
    marks.push(Plot.ruleY([0]));
  } else {
    for (const [index, {key}] of series.entries()) {
      const rows = points.map((point) => ({
        x: toX(point),
        value: typeof point[key] === "number" ? point[key] : null,
      }));

      marks.push(
        Plot.line(
          rows.filter((row) => row.value !== null),
          {x: "x", y: "value", stroke: colors[index % colors.length], curve: "linear"},
        ),
      );
    }
    marks.push(Plot.ruleY([0]));
  }

  const plot = Plot.plot({
    marks,
    // Bars sit on a band scale (one band per x value); lines take the time
    // scale when the x parses as dates, else the point scale.
    // Without a label Plot writes the name of our own field ("x", "value").
    x: {type: type === "stacked_bar" ? "band" : dates ? "time" : "point", label: x.label ?? null},
    y: {grid: true, label: null},
    color: series.length > 1 ? {legend: true, domain: series.map(({label}) => label), range: colors} : undefined,
    style: {background: "transparent", fontFamily: "inherit"},
  });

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
