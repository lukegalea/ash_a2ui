// What each source says of a value that they disagree about (`claims`, `AshA2ui.Claims`): in the place of the value,
// in every place that draws one. The page picks none of them.

import {expect, fn} from "storybook/test";

import {contrastOf} from "../../support/states.js";
import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

const load = (name) => import(`../../../priv/js/probe/fixtures/${name}_payload.json`).then((module) => module.default);

const NAME = "What the sources say";
const CONFLICTING = {mark: "conflicting", evidence: "conflicting", label: "Conflicting"};
const claim = (value, source, when, iso = null) => ({value, text: value === null ? "No value" : String(value), source, at: iso, when});
const ROLL = claim("1,200", "Rent roll", "2026-11-03 09:00 UTC", "2026-11-03T09:00:00Z");
const LEASE = claim("1,250", "Signed lease", "2026-01-15", "2026-01-15");
const WITHHELD = "1 claim is withheld. You do not have access to it.";
const known = (items, summary, notices = []) => ({status: "known", items, notices, summary, label: "", name: NAME});
const NOT_KNOWN = {status: "unknown", items: [], notices: ["What the sources say is not known."], summary: "Claims: not known", label: "", name: NAME};

const LONG = "The annex to the amended and restated agreement of the fourteenth of March, as it was read from a scan";

/** id, the name of the record, its value, its mark, and what its sources say. */
const STATES = [
  ["two", "Harbour lease", null, CONFLICTING, known([ROLL, LEASE], "2 claims")],
  ["withheld", "Elm Court", null, CONFLICTING, known([ROLL, LEASE], "3 claims, 1 withheld", [WITHHELD])],
  ["hidden", "Maple Plaza", null, CONFLICTING, known([], "2 claims, 2 withheld", ["2 claims are withheld. You do not have access to them."])],
  ["bare", "North depot", null, CONFLICTING, known([claim("1,200", "Source not given", "Time not given"), claim(null, "Survey", "Time not given")], "2 claims")],
  ["masked", "East depot", null, CONFLICTING, known([claim("1,200", "Hidden", "2026-01-15", "2026-01-15"), LEASE], "2 claims")],
  ["none", "Quay house", null, CONFLICTING, known([], "No claims", ["No claims are recorded."])],
  ["broken", "Mill yard", null, CONFLICTING, known([LEASE], "2 claims", ["1 claim could not be read."])],
  ["unknown", "Weir cottage", null, CONFLICTING, NOT_KNOWN],
  ["settled", "Lock house", "900", {mark: "admitted", evidence: "established", label: "Established fact"}, {status: "none", items: [], notices: [], summary: "", label: "", name: ""}],
];
const DISPUTED = STATES.filter(([id]) => id !== "settled");

const meta = {
  title: "Surfaces/Claims",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};
export default meta;

const shown = (surface, selector) =>
  deepElements(surface).filter((element) => element.matches(selector) && element.getClientRects().length > 0);

/** What holds of every list: its claims are all alike, and nothing in it has a mark or is hatched. */
const alike = (surface) => {
  const claims = shown(surface, ".am-claim");
  for (const element of claims) {
    expect(element.closest("ul").getAttribute("aria-label")).toBe(NAME);
    expect(element.closest(".am-mark")).toBe(null);
    for (const part of element.querySelectorAll("span")) expect(contrastOf(part)).toBeGreaterThanOrEqual(4.5);
    expect(element.scrollWidth).toBeLessThanOrEqual(element.clientWidth + 1);
  }
  const look = (element) => {
    const {borderInlineStart, color, backgroundColor} = getComputedStyle(element);
    const value = getComputedStyle(element.querySelector(".am-claim-value"));
    return [borderInlineStart, color, backgroundColor, value.fontWeight, value.fontSize, value.color].join();
  };
  expect(new Set(claims.map(look)).size).toBeLessThanOrEqual(1);
  return claims;
};

const field = (id, more = {}) => ({
  id,
  component: "fieldDisplay",
  label: "Rent",
  value: at(`/detail/${id}/value`),
  mark: at(`/detail/${id}/_mark`),
  claims: at(`/detail/${id}/_claims`),
  hideWhenEmpty: true,
  emptyText: "Not entered",
  ...more,
});
const fields = (entries, records) =>
  createSurface([basic("root", "Column", {children: entries.map(({id}) => id)}), ...entries], {detail: records});
const RECORDS = Object.fromEntries(STATES.map(([id, , value, mark, claims]) => [id, {value, _mark: mark, _claims: claims}]));

/** The count is inside the mark of the value, and every claim under it. Once they are settled there is the value alone. */
export const Field = {
  render: ({onAction}) => renderMessages(fields(STATES.map(([id]) => field(id)), RECORDS), {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const claims = alike(surface);
    expect(claims.length).toBe(STATES.flatMap(([, , , , {items}]) => items).length);

    const marks = shown(surface, ".am-mark");
    expect(marks.map((mark) => mark.dataset.mark)).toEqual(STATES.map(([, , , {mark}]) => mark));
    expect(shown(surface, ".am-claims-count").map(textOf)).toEqual(DISPUTED.map(([, , , , {summary}]) => summary));
    for (const [, , , , {notices}] of DISPUTED) for (const notice of notices) expect(textOf(surface)).toContain(notice);

    // A field that hides where it is empty, or has words for that, is neither.
    expect(textOf(surface)).not.toContain("Not entered");
    expect(textOf(marks.at(-1))).toContain("900");
    expect(textOf(claims[0])).toMatch(/1,200.*Rent roll/s);
    expect(claims[0].querySelector("time").getAttribute("datetime")).toBe("2026-11-03T09:00:00Z");
  },
};
export const Narrow = {...Field, render: ({onAction}) => renderMessages(fields(STATES.map(([id]) => field(id)), RECORDS), {onAction, width: 280})};

/** A claim is drawn as the field draws its value. */
export const Formatted = {
  render: ({onAction}) =>
    renderMessages(
      fields(
        [field("number", {format: "number"}), field("flag", {format: "boolean", label: "Furnished"})],
        {
          number: {value: null, _mark: CONFLICTING, _claims: known([claim(1200.5, "Rent roll", "Time not given"), claim(0, "Letter", "Time not given")], "2 claims")},
          flag: {value: null, _mark: CONFLICTING, _claims: known([claim(true, "Inventory", "Time not given"), claim(false, "Survey", "Time not given")], "2 claims")},
        },
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const values = shown(await drawn(canvasElement), ".am-claim-value").map(textOf);
    expect(values).toEqual([new Intl.NumberFormat().format(1200.5), "0", "Yes", "No"]);
  },
};

/** Long words wrap, and the mark stays as wide as its own. */
export const LongText = {
  render: ({onAction}) =>
    renderMessages(
      fields([field("long", {label: "Permitted use of the premises and of the yard behind them"})], {
        long: {
          value: null,
          _mark: CONFLICTING,
          _claims: known(
            [claim(`${LONG}. ${LONG}.`, LONG, "Time not given"), claim("W".repeat(90), "https://example.com/".padEnd(90, "x"), "2026-01-15", "2026-01-15")],
            "3 claims, 1 withheld",
            [WITHHELD],
          ),
        },
      }),
      {onAction, width: 360},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    alike(surface);
    const page = surface.getBoundingClientRect();
    for (const element of shown(surface, ".am-claims, .am-mark")) expect(element.getBoundingClientRect().right).toBeLessThanOrEqual(page.right + 1);
  },
};

const BROKEN = [{}, [], "x", {...known([ROLL], "1 claim"), items: [ROLL, null]}, {...known([ROLL], "1 claim"), status: "fine"}];
/** What cannot be read is not known, and never the claims that could. */
export const Unreadable = {
  render: ({onAction}) =>
    renderMessages(
      fields(
        BROKEN.map((_claims, index) => field(`b${index}`)),
        Object.fromEntries(BROKEN.map((claims, index) => [`b${index}`, {value: "4,321", _mark: CONFLICTING, _claims: claims}])),
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(shown(surface, ".am-claim").length).toBe(0);
    expect(shown(surface, ".am-claims-count").map(textOf)).toEqual(BROKEN.map(() => "Claims: not known"));
    expect(textOf(surface)).not.toContain("4,321");
  },
};

const ROWS = STATES.map(([id, name, rent, mark, claims]) => ({id, name, rent, _mark_rent: mark, _claims_rent: claims}));
const gridStory = (props, {width, play} = {}) => ({
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Leases", children: ["grid"]},
          {
            id: "grid",
            component: "dataGrid",
            label: "Leases",
            rows: at("/records"),
            rowId: "id",
            rowActions: [],
            columns: [
              {label: "Lease", path: "name"},
              {label: "Rent", path: "rent", emptyText: "Not entered", mark: {path: "_mark_rent"}, claims: {path: "_claims_rent"}},
            ],
            children: [],
            ...props,
          },
        ],
        {records: ROWS},
      ),
      {onAction, width},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    // A cell says how many there are, and has no list.
    expect(shown(surface, ".am-claims-count").map(textOf)).toEqual(DISPUTED.map(([, , , , {summary}]) => summary));
    expect(shown(surface, ".am-claim, .am-claims").length).toBe(0);
    expect(shown(surface, ".am-mark").map((mark) => mark.dataset.mark)).toEqual(STATES.map(([, , , {mark}]) => mark));
    expect(textOf(surface)).not.toContain("Not entered");
    play?.(surface);
  },
});
export const GridCell = gridStory({});
export const GridCompact = gridStory(
  {layout: "compact"},
  {
    play: (surface) => {
      for (const row of shown(surface, "tbody tr")) expect(row.getBoundingClientRect().height).toBeLessThanOrEqual(33);
    },
  },
);
export const RowCard = gridStory({layout: "cards"}, {width: 360});
export const NarrowGrid = gridStory({}, {width: 360});

/** A surface as the encoder sends it, for a reader who may not read one of the claims. */
export const Recorded = {
  loaders: [() => load("claims_admin")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const claims = alike(surface);
    expect(claims.map((element) => textOf(element.querySelector(".am-claim-value")))).toEqual([1200, 1250.5].map((rent) => new Intl.NumberFormat().format(rent)));
    expect(textOf(surface)).toContain(WITHHELD);
    // Neither what is withheld nor, of a value in conflict, which one the record holds.
    expect(textOf(surface)).not.toContain("7777");
    expect(textOf(surface)).not.toContain("Private letter");
  },
};

/** The basic catalog says them in words beside the value, which is empty. */
export const BasicFallback = {
  loaders: [() => load("claims_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => {
    const text = textOf(await drawn(canvasElement));
    expect(text).toContain("1200 (Rent roll, 2026-11-03 09:00 UTC); 1250.50 (Signed lease, 2026-01-15 14:30 UTC)");
    expect(text).toContain(WITHHELD);
  },
};
