// The sign of a value that is a yes or a no, or that tells of one (`sign`, `AshA2ui.Sign`), and the host's own words for
// a mark (`mark_words`, `AshA2ui.Mark`): on a card, in a table and on a row.

import {expect, fn} from "storybook/test";

import {contrastOf} from "../../support/states.js";
import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

export default {
  title: "Surfaces/Signs",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};

const YES = {sign: "yes", label: "Yes"};
const NO = {sign: "no", label: "No"};
const UNKNOWN = {sign: "unknown", label: "Not known"};
const NONE = {sign: "none", label: ""};
const own = (sign) => ({...sign, own: true});
const mark = (name, label, more = {}) => ({mark: name, label, ...more});

const LONG =
  "Ana Whitfield, for the committee that met twice, with the note that the second reader left at " +
  "https://example.org/a/very/long/address/without/a/place/to/break/in/it-anywhere-at-all-1042";

// The label, what its record holds, and what is read: the signs, and the text of the whole.
const DECISIONS = [
  ["Confirmed", {value: "Ana Whitfield, 12 March", _sign: YES, _mark: mark("admitted", "Confirmed", {sign: "yes"})}, ["yes"], "Confirmed : Ana Whitfield, 12 March"],
  ["Rejected", {value: "Ben Okafor, 14 March", _sign: NO, _mark: mark("admitted", "Rejected", {sign: "no"})}, ["no"], "Rejected : Ben Okafor, 14 March"],
  ["Suggested", {value: "Rule 14", _sign: YES, _mark: mark("proposed", "Proposed: Rule")}, ["yes"], "Proposed: Rule : Yes : Rule 14"],
  ["Nobody said", {value: "Ben Okafor, 15 March", _sign: UNKNOWN, _mark: mark("admitted", "Admitted")}, ["unknown"], "Admitted : Not known : Ben Okafor, 15 March"],
  // An unknown mark says that the value is not known, so its sign is not drawn again: one question mark.
  ["Sealed", {value: "Hidden", _masked: "You do not have access to this value.", _sign: UNKNOWN, _mark: mark("unknown", "Unknown")}, [], "Unknown : Hidden"],
  ["Not settled", {value: "Ana Whitfield, 16 March", _sign: UNKNOWN, _mark: mark("unknown", "Unknown")}, [], "Unknown : Ana Whitfield, 16 March"],
  ["Open", {value: null, _sign: NONE, _mark: mark("unknown", "Unknown: no decision yet")}, [], "Unknown: no decision yet : Not decided"],
  ["Evidence", {value: "Ana Whitfield", _sign: NO, _mark: mark("admitted", "Accepted as evidence", {evidence: "accepted"})}, ["no"], "Accepted as evidence : No : Ana Whitfield"],
  ["A sign that nobody knows", {value: "Ana Whitfield", _sign: {sign: "maybe"}, _mark: mark("admitted", "Admitted")}, ["unknown"], "Admitted : Not known : Ana Whitfield"],
  ["Long text", {value: LONG, _sign: NO, _mark: mark("admitted", "Rejected", {sign: "no"})}, ["no"], `Rejected : ${LONG}`],
];
const ANSWERS = [
  ["Signed by both", {value: true, _sign: own(YES)}, ["yes"], "Yes"],
  ["Within the limit", {value: false, _sign: own(NO)}, ["no"], "No"],
  ["Dated", {value: false, _sign: own(NO), _mark: mark("admitted", "Admitted")}, ["no"], "Admitted : No"],
  ["Stamped", {value: null, _sign: own(NONE)}, [], "Not recorded"],
  ["Sealed", {value: "Hidden", _masked: "You do not have access to this value.", _sign: own(UNKNOWN)}, ["unknown"], "Not known : Hidden"],
];

const part = (surface, selector) => deepElements(surface).filter((element) => element.matches(selector) && element.checkVisibility());
const signsIn = (element) => [...element.querySelectorAll(".am-sign")].map(({dataset}) => dataset.sign);

const card = (entries, emptyText, width) => ({
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          basic("root", "Column", {children: entries.map((_entry, index) => `f${index}`)}),
          ...entries.map(([label, record], index) => ({
            id: `f${index}`,
            component: "fieldDisplay",
            label,
            emptyText,
            value: at(`/detail/f${index}/value`),
            sign: at(`/detail/f${index}/_sign`),
            ...(record._mark ? {mark: at(`/detail/f${index}/_mark`)} : {}),
            ...(record._masked ? {masked: at(`/detail/f${index}/_masked`)} : {}),
            ...(emptyText === "Not recorded" ? {format: "boolean"} : {}),
          })),
        ],
        {detail: Object.fromEntries(entries.map(([, record], index) => [`f${index}`, record]))},
      ),
      {onAction, width},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const values = part(surface, ".field-value");
    expect(values.map(textOf)).toEqual(entries.map(([, , , text]) => text));
    expect(values.map(signsIn)).toEqual(entries.map(([, , signs]) => signs));
    sound(surface);
  },
});

/** A yes and a no differ in their shape, neither is the colour of an error, and nothing is wider than its place. */
const sound = (surface) => {
  for (const sign of part(surface, ".am-sign")) expect(contrastOf(sign)).toBeGreaterThanOrEqual(3);
  for (const word of part(surface, ".am-mark-word")) expect(contrastOf(word), textOf(word)).toBeGreaterThanOrEqual(4.5);
  for (const box of part(surface, ".field-value, .am-mark, .am-signed")) expect(box.scrollWidth, textOf(box)).toBeLessThanOrEqual(box.clientWidth + 1);
  const shapes = new Map(part(surface, ".am-sign").map((sign) => [sign.dataset.sign, sign.querySelector("path").getAttribute("d")]));
  expect(new Set(shapes.values()).size).toBe(shapes.size);
};

/** Who decided, and which way. The word of the mark says it where the host has one for it, and else the sign does. */
export const Decisions = card(DECISIONS, "Not decided");
/** Where the value is itself the yes or the no, the sign has its word. */
export const YesOrNo = card(ANSWERS, "Not recorded");
export const Narrow = card(DECISIONS, "Not decided", 320);

const rows = DECISIONS.map(([name, record], index) => ({
  id: `r${index}`,
  name,
  by: record.value ?? "",
  holds: index % 2 === 0,
  _sign_by: record._sign,
  _mark_by: record._mark,
  _masked: record._masked ? {by: record._masked} : {},
  _sign_holds: own(index % 2 === 0 ? YES : NO),
}));
const columns = [
  {label: "Request", path: "name"},
  {label: "Decision", path: "by", sign: {path: "_sign_by"}, mark: {path: "_mark_by"}, masked: {path: "_masked/by"}},
  {label: "Holds", path: "holds", format: "boolean", sign: {path: "_sign_holds"}},
];
const table = (props = {}, {data = rows, width, tokens = {}, play} = {}) => ({
  render: ({onAction}) => {
    const host = renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Requests", children: ["grid"]},
          {id: "grid", component: "dataGrid", label: "Requests", rows: at("/records"), rowId: "id", rowActions: [], columns, children: [], ...props},
        ],
        {records: data},
      ),
      {onAction, width},
    );
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(part(surface, ".am-sign").length).toBeGreaterThan(0);
    sound(surface);
    await play?.(surface);
  },
});

export const InTable = table({}, {
  play: (surface) => {
    expect(part(surface, "tbody td[data-col='2']").map(textOf)).toEqual(rows.map(({holds}) => (holds ? "Yes" : "No")));
    for (const word of part(surface, ".am-sign-word")) expect(word.getClientRects().length, "a short word stays whole").toBe(1);
  },
});
/** A dense row stays one line. The word of the mark is its name and its tooltip. */
export const InCompactTable = table({layout: "compact"}, {
  data: rows.slice(0, -1),
  play: (surface) => {
    for (const row of part(surface, "tbody tr")) expect(row.getBoundingClientRect().height).toBeLessThanOrEqual(33);
  },
});
/** On a row, whose title is the value. */
export const OnARow = table({layout: "rows", columns: [columns[1], columns[0], {...columns[2], placement: "trailing"}]});
export const OnACard = table({layout: "cards", columns: [columns[1], columns[0], columns[2]]});
export const Empty = {
  ...table({}, {data: []}),
  play: async ({canvasElement}) => expect(part(await drawn(canvasElement), ".am-sign")).toEqual([]),
};

const INKS = ["rgb(120, 30, 90)", "rgb(250, 190, 225)"];
/** A theme may set a no apart. Its outline, which is how it is known, stays what it is. */
export const NoSetApart = table({}, {
  tokens: {
    "--ash-admin-mark-no-ink": `light-dark(${INKS.join(", ")})`,
    "--ash-admin-mark-no-ground": "light-dark(rgb(255, 240, 250), rgb(60, 10, 40))",
  },
  play: (surface) => {
    const apart = (element) => INKS.includes(getComputedStyle(element).color);
    for (const element of part(surface, ".am-mark"))
      expect(apart(element.querySelector(".am-mark-word")), textOf(element)).toBe(element.dataset.answer === "no");
    for (const sign of part(surface, "td[data-col='2'] .am-sign")) expect(apart(sign)).toBe(sign.dataset.sign === "no");
  },
});
