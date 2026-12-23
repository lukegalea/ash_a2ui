// A value against its limit (`meter`, `AshA2ui.Meter`), as spent of a budget: within it, over it, with none, and not
// known, in every place that draws a value.

import {expect, fn} from "storybook/test";

import {differingPixels, inkOf} from "../../support/ink.js";
import {contrastOf} from "../../support/states.js";
import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

const load = (name) => import(`../../../priv/js/probe/fixtures/${name}_payload.json`).then((module) => module.default);
const number = (value) => new Intl.NumberFormat(undefined, {maximumFractionDigits: 4}).format(value);

const UNKNOWN = "Share of the limit: not known";
const within = (value, maximum, tone = "neutral") => ({state: "within", value, maximum, tone, words: "of {maximum}", text: "{value} of {maximum}"});
const over = (value, maximum, tone = "danger") => ({
  state: "over",
  value,
  maximum,
  over: value - maximum,
  tone,
  words: "over {maximum} by {over}",
  text: "{value}, over {maximum} by {over}",
});
const unlimited = (value) => ({state: "unlimited", value, tone: "neutral", words: "no limit", text: "{value}, no limit"});
const unknown = {state: "unknown", tone: "neutral", words: UNKNOWN, text: UNKNOWN};

/** id, the name of the record, its value, its meter, and the words that are drawn. */
const STATES = [
  ["within", "Harbour lease", "4,200", within(4200, 5000), `of ${number(5000)}`],
  ["near", "Elm Court", "4,990", within(4990, 5000, "warning"), `of ${number(5000)}`],
  ["all", "Maple Plaza", "5,000", within(5000, 5000), `of ${number(5000)}`],
  ["over", "North depot", "6,250", over(6250, 5000), `over ${number(5000)} by ${number(1250)}`],
  ["zero", "East depot", "0", within(0, 5000), `of ${number(5000)}`],
  ["little", "Quay house", "4", within(4, 5000), `of ${number(5000)}`],
  ["unlimited", "Mill yard", "4,200", unlimited(4200), "no limit"],
  ["unknown", "Weir cottage", "4,200", unknown, UNKNOWN],
  ["empty", "Lock house", "", unknown, UNKNOWN],
];
const DRAWN = STATES.map(([, , , {state}]) => state);

const meta = {
  title: "Surfaces/Meters",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};
export default meta;

const metersOf = (surface) => deepElements(surface).filter((element) => element.matches(".am-meter") && element.getClientRects().length > 0);
const part = (meter, name) => meter.querySelector(`.am-meter-${name}`);
const right = (element) => element.getBoundingClientRect().right;

/** What holds of every meter: its words, its semantics, and the drawing that its state has. */
const sound = (surface, states = DRAWN) => {
  const meters = metersOf(surface);
  expect(meters.map((meter) => meter.dataset.state)).toEqual(states);
  for (const meter of meters) {
    const {state} = meter.dataset;
    const drawing = part(meter, "drawing");
    const inline = meter.closest("[data-inline]") !== null;
    expect(textOf(meter)).not.toBe("");
    if (inline) expect(meter.title).toBe(textOf(meter));
    else expect(contrastOf(part(meter, "words"))).toBeGreaterThanOrEqual(4.5);

    // Only a value that is known has a share of a limit, and only one that has a limit.
    const limited = state === "within" || state === "over";
    expect(drawing.getAttribute("role")).toBe(limited ? "meter" : null);
    expect(drawing.getAttribute("aria-hidden")).toBe(limited ? null : "true");
    if (limited) {
      const [low, now, high] = ["min", "now", "max"].map((name) => Number(drawing.getAttribute(`aria-value${name}`)));
      // Only 0 is drawn empty, and only the limit full: the rest is 3px from both, in a dense row too.
      const bar = part(meter, "bar").clientWidth;
      const fill = part(meter, "fill")?.getBoundingClientRect().width ?? 0;
      if (now === 0) expect(fill).toBe(0);
      else if (now === high) expect(bar - fill).toBeLessThan(1);
      else for (const room of [fill, bar - fill]) expect(room).toBeGreaterThan(2.5);
      expect(low).toBe(0);
      expect(now).toBeGreaterThanOrEqual(low);
      expect(now).toBeLessThanOrEqual(high);
      expect(drawing.getAttribute("aria-label")).not.toBe("");
      expect(drawing.getAttribute("aria-valuetext")).toContain(textOf(meter));
    }

    // A hatch is what is not known, and nothing else has one.
    for (const element of [drawing, ...drawing.querySelectorAll("*")])
      expect(getComputedStyle(element).backgroundImage !== "none", `${state} hatched`).toBe(state === "unknown");
    expect(part(meter, "past") !== null).toBe(state === "over");
    expect(part(meter, "on") !== null).toBe(state === "unlimited");
    expect(part(meter, "bar") !== null).toBe(limited);
    expect(drawing.getBoundingClientRect().width).toBeGreaterThan(20);
    for (const element of drawing.querySelectorAll("*")) expect(right(element)).toBeLessThanOrEqual(right(drawing) + 1);
  }
};

const field = (id, more = {}) => ({
  id,
  component: "fieldDisplay",
  label: "Spent",
  value: at(`/detail/${id}/value`),
  meter: at(`/detail/${id}/_meter`),
  ...more,
});
const fields = (entries, records) =>
  createSurface([basic("root", "Column", {children: entries.map(({id}) => id)}), ...entries], {detail: records});
const RECORDS = Object.fromEntries(STATES.map(([id, , value, meter]) => [id, {value, _meter: meter}]));

const filledShare = (meter) => {
  const fill = part(meter, "fill");
  return fill ? fill.getBoundingClientRect().width / part(meter, "bar").clientWidth : 0;
};

export const Field = {
  render: ({onAction}) => renderMessages(fields(STATES.map(([id]) => field(id)), RECORDS), {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface);
    const meters = metersOf(surface);
    expect(meters.map(textOf)).toEqual(STATES.map(([, , , , words]) => words));
    const share = Object.fromEntries(meters.map((meter, index) => [STATES[index][0], filledShare(meter)]));
    expect(share.within).toBeCloseTo(0.84, 1);
    expect(share.zero).toBe(0);
    for (const full of [share.all, share.over]) expect(full).toBeGreaterThan(0.99);
    expect(part(meters[0], "drawing").getAttribute("aria-valuetext")).toBe(`${number(4200)} of ${number(5000)}`);
    expect(part(meters[0], "drawing").getAttribute("aria-label")).toBe("Spent");
  },
};
export const Narrow = {...Field, render: ({onAction}) => renderMessages(fields(STATES.map(([id]) => field(id)), RECORDS), {onAction, width: 320})};

const ROWS = STATES.map(([id, name, amount, meter]) => ({
  id,
  name,
  amount,
  _meter_amount: meter,
  _mark_amount: id === "unknown" ? {mark: "unknown", label: "Unknown"} : {mark: "observed", label: "Observed"},
}));
const columns = (more = {}) => [
  {label: "Project", path: "name"},
  {label: "Spent", path: "amount", align: "end", meter: {path: "_meter_amount"}, ...more},
];
const gridStory = (props, {width, play, rows = ROWS, states = DRAWN} = {}) => ({
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Budgets", children: ["grid"]},
          {id: "grid", component: "dataGrid", label: "Budgets", rows: at("/records"), rowId: "id", rowActions: [], columns: columns(), children: [], ...props},
        ],
        {records: rows},
      ),
      {onAction, width},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface, states);
    play?.(surface);
  },
});

/** In a column that is aligned at its end the bars are under each other, and can be compared. */
export const GridCell = gridStory(
  {},
  {
    play: (surface) => {
      const ends = metersOf(surface).map((meter) => right(part(meter, "drawing")));
      expect(Math.max(...ends) - Math.min(...ends)).toBeLessThanOrEqual(1);
    },
  },
);
/** A dense row stays one line: the words are the name and the tooltip. */
export const GridCompact = gridStory(
  {layout: "compact"},
  {
    play: (surface) => {
      for (const row of deepElements(surface).filter((element) => element.matches("tbody tr")))
        expect(row.getBoundingClientRect().height).toBeLessThanOrEqual(33);
    },
  },
);
export const RowCard = gridStory({layout: "cards"}, {width: 360});
export const NarrowGrid = gridStory({}, {width: 360});
export const WithMark = gridStory({columns: columns({mark: {path: "_mark_amount"}})});
export const WithMarkCompact = gridStory({columns: columns({mark: {path: "_mark_amount"}}), layout: "compact"});

const CONTRADICTIONS = [
  undefined,
  null,
  {...within(4200, 5000), value: null},
  {...within(0, 5000), maximum: null},
  {...within(6000, 5000)},
  {...over(6250, 5000), value: 4000},
  {...unlimited(4200), maximum: 5000},
  {...within(4200, 5000), state: "full"},
  {...within(4200, 5000), value: "4200"},
];
/** A row whose numbers do not come to what it says, or that brings nothing, has its share not known. */
export const Contradictions = gridStory(
  {},
  {
    rows: CONTRADICTIONS.map((meter, index) => ({id: `r${index}`, name: `Row ${index}`, amount: "4,200", _meter_amount: meter})),
    states: CONTRADICTIONS.map(() => "unknown"),
    play: (surface) => expect([...new Set(metersOf(surface).map(textOf))]).toEqual([UNKNOWN]),
  },
);

const TONES = ["neutral", "info", "success", "warning", "danger", "accent", "pending", "gray"];
/** The tone is the colour of the bar. One over its limit says so in any of them. */
export const Tones = gridStory(
  {},
  {
    rows: TONES.flatMap((tone) => [within(3000, 5000, tone), over(6250, 5000, tone)]).map((meter, index) => ({
      id: `r${index}`,
      name: meter.tone,
      amount: number(meter.value),
      _meter_amount: meter,
    })),
    states: TONES.flatMap(() => ["within", "over"]),
  },
);

/** A change that is not saved has its share not known, in the reader's words. */
export const Unsaved = {
  render: ({onAction}) => {
    const changed = field("changed", {
      meterUnsaved: "Teil des Limits: nicht bekannt",
      edit: {component: "facts", field: "changed", recordId: "l1", input: "text"},
      editValue: at("/detail/changed/value"),
      editVisible: at("/detail/changed/_edit"),
      editDraft: at("/ui/edits/facts/values/changed"),
    });
    const messages = fields([field("saved"), changed], {
      saved: {value: "4,200", _meter: within(4200, 5000)},
      changed: {value: "4,200", _meter: within(4200, 5000), _edit: true},
    });
    messages[0].createSurface.dataModel.ui = {...messages[0].createSurface.dataModel.ui, edits: {facts: {recordId: "l1", values: {changed: "9,000"}}}};
    return renderMessages(messages, {onAction});
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface, ["within", "unknown"]);
    expect(textOf(metersOf(surface)[1])).toBe("Teil des Limits: nicht bekannt");
  },
};

/** From right to left the bar fills from the right, and what is past the end is to its left. */
export const RightToLeft = {
  ...Field,
  render: (args) => Object.assign(Field.render(args), {dir: "rtl"}),
  play: async ({canvasElement}) => {
    const meters = metersOf(await drawn(canvasElement));
    const [bar, fill] = ["bar", "fill"].map((name) => part(meters[0], name).getBoundingClientRect());
    expect(Math.abs(bar.right - fill.right)).toBeLessThanOrEqual(1.5);
    // And what points past the end, or on, points to the left.
    for (const arrow of [part(meters[3], "past"), part(meters[6], "on")]) expect(getComputedStyle(arrow).transform).toBe("matrix(-1, 0, 0, 1, 0, 0)");
    expect(part(meters[3], "past").getBoundingClientRect().right).toBeLessThanOrEqual(part(meters[3], "bar").getBoundingClientRect().left);
  },
};

/** Where its words do not fit on one line beside the bar, they take two there, and do not go under it. */
export const NarrowUnknown = {
  render: ({onAction}) => renderMessages(fields([field("unknown")], RECORDS), {onAction, width: 260}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface, ["unknown"]);
    const [bar, words] = ["drawing", "words"].map((name) => part(metersOf(surface)[0], name).getBoundingClientRect());
    expect(words.left).toBeGreaterThanOrEqual(bar.right);
    expect(words.top).toBeLessThan(bar.bottom);
  },
};

/** No two states look the same in black and white. */
const withoutColour = (story) => ({
  ...story,
  play: async ({canvasElement}) => {
    const drawings = [];
    for (const meter of metersOf(await drawn(canvasElement))) {
      for (const element of [meter, ...meter.querySelectorAll("*")]) element.style.transition = "none";
      for (const name of ["ink", "tone"]) meter.style.setProperty(`--meter-${name}`, "black");
      drawings.push(await inkOf(part(meter, "drawing"), {width: 100, height: 20}));
      meter.removeAttribute("style");
    }
    expect(drawings.length).toBe(STATES.length);
    for (const [index, drawing] of drawings.entries())
      for (const [offset, rest] of drawings.slice(index + 1).entries()) {
        const [one, other] = [STATES[index][0], STATES[index + 1 + offset][0]];
        if (one !== "unknown") expect(differingPixels(drawing, rest), `${one} and ${other}`).toBeGreaterThan(6);
      }
  },
});
export const WithoutColour = withoutColour(Field);
export const WithoutColourCompact = withoutColour(GridCompact);

/** Each token at a value of a theme's own. */
export const Themed = {
  ...Field,
  render: (args) => {
    const host = Field.render(args);
    for (const [name, value] of [["meter-ink", "currentColor"], ["meter-width", "140px"], ["gauge-transform", "uppercase"], ["gauge-tracking", "1px"], ["gauge-weight", "700"]])
      host.style.setProperty(`--ash-admin-${name}`, value);
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(metersOf(surface).map((meter) => meter.dataset.state)).toEqual(DRAWN);
    for (const meter of metersOf(surface)) {
      expect(part(meter, "drawing").offsetWidth).toBe(140);
      const {color, textTransform, letterSpacing, fontWeight} = getComputedStyle(part(meter, "words"));
      // The ink of the value, where the stock one is muted.
      expect([color, textTransform, letterSpacing, fontWeight]).toEqual([getComputedStyle(meter.parentElement).color, "uppercase", "1px", "700"]);
    }
    const [first] = metersOf(surface);
    expect(getComputedStyle(part(first, "fill")).backgroundColor).toBe(getComputedStyle(first.parentElement).color);
  },
};

/** A surface as the encoder sends it, for a reader who may not see the numbers of the last record. */
export const Recorded = {
  loaders: [() => load("meters_admin")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => {
    const meters = metersOf(await drawn(canvasElement));
    const spent = meters.filter((meter) => meter.closest("td[data-col='1']")).map((meter) => meter.dataset.state);
    expect(spent.sort()).toEqual(["over", "unknown", "unknown", "unlimited", "within", "within"]);
  },
};

/** The basic catalog has no meter, and says it in words under the value. */
export const BasicFallback = {
  loaders: [() => load("meters_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    for (const words of ["of 5000", "over 5000 by 1250", "no limit", UNKNOWN]) expect(textOf(surface)).toContain(words);
  },
};
