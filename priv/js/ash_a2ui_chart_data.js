/**
 * What a `chart` reads out of its rows, with no DOM and no drawing: the
 * element (`ash_admin_chart.js`) says in words what the engine
 * (`ash_a2ui_chart.js`) draws, so both ask here and cannot disagree about
 * which rows are on the plot.
 *
 * A value that is missing, forbidden or not a number is never read as 0.
 */

const DECIMAL = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i;

/** A number, or the text of one (a server sends decimals as text). Anything else is null. */
export function number(value) {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value === "string" && DECIMAL.test(value.trim())) return number(Number(value));
  return null;
}

const ISO = /^\d{4}-\d{2}(-\d{2}([T ]\d{2}:\d{2}.*)?)?$/;

/**
 * An ISO 8601 date or time as a Date, else null. `Date.parse` alone takes
 * "Week 1" and "5" for dates.
 */
export function instant(value) {
  if (value instanceof Date) return isNaN(value) ? null : value;
  if (typeof value !== "string" || !ISO.test(value) || isNaN(Date.parse(value))) return null;
  return new Date(value);
}

const present = (value) => value !== null && value !== undefined && value !== "";

const rowsOf = (points) => (Array.isArray(points) ? points.filter((row) => row && typeof row === "object") : []);

/**
 * The x axis the rows ask for: `{kind, of, domain}`. `of(value)` places a
 * value on it, or gives null. A row without an x has no say in the kind.
 *
 *   - `time` when every x is a date or time;
 *   - `linear` when every x is a number and `numeric` allows it (a line's
 *     numbers stay a category scale);
 *   - `category` in first-appearance order otherwise.
 */
export function xScale(points, key, {numeric = false} = {}) {
  const values = rowsOf(points).map((row) => row[key]).filter(present);

  if (values.length > 0 && values.every((value) => instant(value))) {
    const times = values.map((value) => instant(value).getTime());
    return {kind: "time", of: instant, domain: [Math.min(...times), Math.max(...times)]};
  }
  if (numeric && values.length > 0 && values.every((value) => number(value) !== null)) {
    const numbers = values.map(number);
    return {kind: "linear", of: number, domain: [Math.min(...numbers), Math.max(...numbers)]};
  }
  const domain = [...new Set(values.map(String))];
  const known = new Set(domain);
  return {kind: "category", of: (value) => (present(value) && known.has(String(value)) ? String(value) : null), domain};
}

/** Where `value` sits on the scale, from 0 (left) to 1 (right), or null when it is not between its ends. */
export function fraction(scale, value) {
  const at = scale.of(value);
  if (at === null) return null;
  if (scale.kind === "category") {
    const index = scale.domain.indexOf(at);
    return scale.domain.length === 1 ? 0.5 : index / (scale.domain.length - 1);
  }
  const [from, to] = scale.domain;
  const point = scale.kind === "time" ? at.getTime() : at;
  if (point < from || point > to) return null;
  return to === from ? 0.5 : (point - from) / (to - from);
}

/**
 * The events of a chart: the lists the rows hold under `key`, each event
 * once, in the order they appear. An event with neither a label nor a time
 * is left out.
 */
export function eventsOf(points, key) {
  if (!key) return [];
  const seen = new Map();
  for (const row of rowsOf(points)) {
    for (const event of Array.isArray(row[key]) ? row[key] : []) {
      if (!event || typeof event !== "object") continue;
      const text = (value) => (typeof value === "string" || typeof value === "number" ? String(value) : "");
      const each = {at: text(event.at), label: text(event.label), tone: text(event.tone)};
      if (each.at || each.label) seen.set(`${each.at}\n${each.label}`, each);
    }
  }
  return [...seen.values()];
}

/** The value of each rule: `[{key, label, values}]`. A rule whose rows hold no number has none. */
export function rulesOf(points, rules) {
  return (Array.isArray(rules) ? rules : []).map(({key, label}) => ({
    key,
    label: label ?? key,
    values: [...new Set(rowsOf(points).map((row) => number(row[key])).filter((value) => value !== null))],
  }));
}

const probability = (value) => value !== null && value >= 0 && value <= 1;

/**
 * The buckets of a calibration chart. A bucket is drawn only when its two
 * values are probabilities and its count is above 0.
 *
 *   - `drawn`: `[{x, y, count}]`;
 *   - `noData`: the x of each bucket whose count is 0, whatever its other
 *     values say;
 *   - `unreadable`: how many buckets have a value that is missing,
 *     forbidden, not a number or outside 0 to 1.
 */
export function buckets(points, {x, y, count}) {
  const found = {drawn: [], noData: [], unreadable: 0};
  for (const row of rowsOf(points)) {
    const bucket = {x: number(row[x]), y: number(row[y]), count: number(row[count])};
    if (bucket.count === 0) found.noData.push(bucket.x ?? row[x]);
    else if (bucket.count > 0 && probability(bucket.x) && probability(bucket.y)) found.drawn.push(bucket);
    else found.unreadable += 1;
  }
  return found;
}

/**
 * The dots of a dots chart, one per row and series: `{drawn: [{x, y,
 * series}], unreadable}`, where `unreadable` counts the pairs that have no
 * place on the plot.
 */
export function dotsOf(points, xKey, series, scale) {
  const found = {drawn: [], unreadable: 0};
  for (const row of rowsOf(points)) {
    (Array.isArray(series) ? series : []).forEach(({key}, index) => {
      const x = scale.of(row[xKey]);
      const y = number(row[key]);
      if (x === null || y === null) found.unreadable += 1;
      else found.drawn.push({x, y, series: index});
    });
  }
  return found;
}

/**
 * Puts labels on lines above the plot so that none covers another, and none
 * is crossed by the upright line of another. Each item has its place
 * (`fraction`, 0 to 1) and its `label`; a label starts at its place, or ends
 * there when it would run off the right. Returns the items with `line` (0 is
 * nearest the plot, null when there is no line left for it), `end` and the
 * label cut to `most` characters.
 */
export function packLabels(items, {width, letter = 6, most = 26, lines = 4}) {
  const waiting = items
    .map((item) => {
      const label = cut(item.label, most);
      const at = item.fraction * width;
      const long = label.length * letter + 8;
      const end = at + long > width;
      const [from, to] = end ? [at - long, at] : [at, at + long];
      return {...item, label, end, at, from, to, line: undefined};
    })
    .sort((a, b) => a.at - b.at);
  const placed = [...waiting];
  // An upright line goes up to its own label, so a label is above the labels of the lines it reaches over.
  const under = (item) => placed.filter((other) => other !== item && other.at > item.from && other.at < item.to);

  while (waiting.length > 0) {
    let ready = waiting.findIndex((item) => under(item).every((other) => other.line !== undefined));
    if (ready === -1) {
      // Two labels reach over each other's line. One that has room on its other side ends at its place instead.
      ready = waiting.findIndex((item) => !item.end && item.at - (item.to - item.from) >= 0);
      if (ready !== -1) {
        const item = waiting[ready];
        Object.assign(item, {end: true, from: item.at - (item.to - item.from), to: item.at});
        if (!under(item).every((other) => other.line !== undefined)) continue;
      }
    }
    const [item] = waiting.splice(Math.max(ready, 0), 1);
    let line = Math.max(-1, ...under(item).map((other) => other.line ?? -1)) + 1;
    while (placed.some((other) => other.line === line && item.to > other.from && item.from < other.to)) line += 1;
    item.line = line < lines ? line : null;
  }
  return placed.map(({at, from, to, ...item}) => item);
}

/** `text` cut to `most` characters. */
export const cut = (text, most) => (text.length > most ? `${text.slice(0, Math.max(most - 1, 1)).trimEnd()}…` : text);
