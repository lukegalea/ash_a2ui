// A list whose rows are quiet: an icon in place of "Open" on every row, or a button that is seen only while it has the
// focus; the edge of the open row; the gauge of the title at the foot of its row; and a title that has no mark.

import {expect, fn, userEvent, waitFor} from "storybook/test";

import {contrastOf} from "../../support/states.js";
import {at, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

export default {
  title: "Surfaces/Quiet rows",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};

const LONG =
  "The certificate covers every instrument that was installed at the address on page 1 before the visit, and those in " +
  "https://example.org/a/very/long/address/without/a/place/to/break/in/it-anywhere-at-all-1042";

const split = (value) => ({value, label: value === null ? "Disagreement: not known" : `Disagreement: ${Math.round(value * 100)}%`});
const mark = (name, label) => ({mark: name, label});
const rows = [
  {id: "r1", name: "Case 1042", asks: "Does the certificate cover the gauge?", _mark_name: mark("stale", "Stale"), _disagreement_name: split(0.67)},
  {id: "r2", name: "Case 1041", asks: "Was it read on the day?", _mark_name: mark("none", ""), _disagreement_name: split(0.64)},
  {id: "r3", name: "Case 1029", asks: "Is it in annex B?", _mark_name: mark("none", ""), _disagreement_name: split(null)},
  {id: "r4", name: "Hidden", asks: "Hidden", _mark_name: mark("unknown", "Unknown"), _disagreement_name: split(null), _masked: {name: "You do not have access to this value.", asks: "You do not have access to this value."}},
  {id: "r5", name: "Case 1019", asks: "Nobody answered.", _disagreement_name: split(0)},
];
const long = [{id: "l1", name: LONG, asks: LONG, _mark_name: mark("stale", "Stale"), _disagreement_name: split(1)}, rows[1]];

const masked = (path) => ({masked: {path: `_masked/${path}`}});
const TITLE = {label: "Case", path: "name", mark: {path: "_mark_name"}, disagreement: {path: "_disagreement_name"}, ...masked("name")};
const COLUMNS = [{...TITLE, gaugePlace: "foot"}, {label: "Question", path: "asks", ...masked("asks")}];

const OPEN = {label: "Open", action: "context_select", context: {context: "case", value: {"@path": "id"}}, inline: true};
const CHEVRON = {...OPEN, icon: "chevron_right", iconPosition: "only"};
const ON_FOCUS = {...OPEN, label: "Show its history", shown: "focus"};

const part = (surface, selector) => deepElements(surface).filter((element) => element.matches(selector) && element.checkVisibility());
const buttons = (surface) => part(surface, "[data-primary-action]");

const list = ({rowClick = CHEVRON, data = rows, layout = "rows", columns = COLUMNS, width, dir, open = null, tokens = {}, play}) => ({
  render: ({onAction}) => {
    const host = renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Cases", children: ["grid"]},
          {id: "grid", component: "dataGrid", label: "Cases", rows: at("/records"), rowId: "id", rowActions: [], rowClick, columns, children: [], ...(layout ? {layout} : {})},
        ],
        {records: data, context: {case: {value: open}}},
      ),
      {onAction, width},
    );
    if (dir) host.dir = dir;
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    for (const box of part(surface, ".list-row, .card, .row-gauges")) expect(box.scrollWidth, textOf(box)).toBeLessThanOrEqual(box.clientWidth + 1);
    await play?.({surface, args});
  },
});

/** The label is the button's name and its tooltip, so it is read as it was. */
const named = async ({surface, args}) => {
  const [first] = buttons(surface);
  for (const button of buttons(surface)) {
    expect(button.getAttribute("aria-label")).toBe("Open");
    expect(button.title).toBe("Open");
    expect(button.textContent.trim()).toBe("");
    const {width, height} = button.getBoundingClientRect();
    expect(Math.min(width, height)).toBeGreaterThanOrEqual(24);
    expect(contrastOf(button)).toBeGreaterThanOrEqual(3);
  }
  first.focus();
  await userEvent.keyboard("{Enter}");
  await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
};

export const Icon = list({play: named});
export const IconInDirectionOfReading = list({
  dir: "rtl",
  play: async ({surface}) => expect(getComputedStyle(buttons(surface)[0].querySelector("svg")).transform).toBe("matrix(-1, 0, 0, 1, 0, 0)"),
});
export const QuietIcon = list({rowClick: {...CHEVRON, variantPath: "_variant"}, data: rows.map((row) => ({...row, _variant: "borderless"})), play: named});
const RAISED = {"--ash-admin-button-shadow": "0 3px 0 rgb(30, 20, 40)", "--ash-admin-button-press-transform": "translateY(3px)", "--ash-admin-button-disabled-shadow": "0 3px 0 rgb(30, 20, 40)"};
const FLAT = {
  "--ash-admin-button-icon-background": "transparent",
  "--ash-admin-button-icon-border": "transparent",
  "--ash-admin-button-icon-shadow": "none",
  "--ash-admin-button-icon-press-transform": "none",
};
const CLEAR = "rgba(0, 0, 0, 0)";
/** 3.80: a theme lays an icon alone flat, and the other buttons stay raised. It keeps its size and its ring of focus. */
export const FlatIcon = list({
  tokens: {...RAISED, ...FLAT},
  data: rows.map((row, index) => ({...row, _icon: index === 2 ? "" : "chevron_right"})),
  rowClick: {...CHEVRON, iconPath: "_icon"},
  play: async ({surface}) => {
    for (const button of buttons(surface)) {
      const alone = button.textContent.trim() === "";
      const {backgroundColor, borderTopColor, boxShadow} = getComputedStyle(button);
      if (alone) expect([backgroundColor, borderTopColor, boxShadow]).toEqual([CLEAR, CLEAR, "none"]);
      else expect(boxShadow, "one with words").not.toBe("none");
      const {width, height} = button.getBoundingClientRect();
      expect(Math.min(width, height)).toBeGreaterThanOrEqual(24);
      expect(contrastOf(button)).toBeGreaterThanOrEqual(3);
    }
    const [first] = buttons(surface);
    await userEvent.tab();
    first.focus();
    const {outlineStyle, outlineWidth} = getComputedStyle(first);
    expect([outlineStyle, outlineWidth], "its ring of focus").toEqual(["solid", "2px"]);
  },
});
/** A quiet one the same. */
export const FlatQuietIcon = list({
  tokens: {"--ash-admin-button-quiet-background": "rgb(255, 240, 200)", "--ash-admin-button-quiet-shadow": "0 3px 0 rgb(30, 20, 40)", ...FLAT},
  rowClick: {...CHEVRON, variantPath: "_variant"},
  data: rows.map((row) => ({...row, _variant: "borderless"})),
  play: ({surface}) => {
    for (const button of buttons(surface)) {
      const {backgroundColor, borderTopColor, boxShadow} = getComputedStyle(button);
      expect([backgroundColor, borderTopColor, boxShadow]).toEqual([CLEAR, CLEAR, "none"]);
    }
  },
});

/**
 * 3.81: the mark of a title is beside it: its sign in its outline, with its word as its name and its tooltip. A mark that
 * has no sign has its word there, and a value that has no mark is as it was.
 */
const KINDS = [["proposed", "Proposed"], ["observed", "Observed"], ["admitted", "Admitted"], ["authorized", "Authorized"], ["unknown", "Unknown"], ["conflicting", "Conflicting"], ["stale", "Stale"]];
const UNMARKED = {id: "none", name: "Case none", asks: "Is it in annex B?", _mark_name: mark("none", ""), _disagreement_name: split(0.2)};
const everyMark = [...KINDS.map(([kind, label]) => ({...UNMARKED, id: kind, name: `Case ${kind}`, _mark_name: mark(kind, label)})), UNMARKED];
const BESIDE = [{...COLUMNS[0], markPlace: "beside"}, COLUMNS[1]];
const sizes = (element, ...names) => names.reduce((sum, name) => sum + parseFloat(getComputedStyle(element)[name]), 0);
const besideTitle = ({surface}) => {
  const plain = part(surface, "[data-a2ui-row-id='none']")[0].getBoundingClientRect().height;
  const marks = part(surface, ".am-mark");
  expect(marks.map((element) => element.title)).toEqual(KINDS.map(([, label]) => label));
  for (const element of marks) {
    const [title, name] = [element.parentElement.querySelector(".am-marked-value"), element.querySelector(".am-mark-name")];
    // It is read first, word and all, and drawn after the title.
    expect(textOf(element.parentElement)).toMatch(new RegExp(`^${element.title} ?: ?Case ${element.dataset.mark}`));
    const [box, beside] = [element.getBoundingClientRect(), title.getBoundingClientRect()];
    if (getComputedStyle(element).direction === "ltr") expect(box.left).toBeGreaterThanOrEqual(beside.right);
    else expect(box.right).toBeLessThanOrEqual(beside.left);
    const glyph = element.querySelector("svg");
    expect(glyph === null, "its word, where it has no sign").toBe(["admitted", "authorized"].includes(element.dataset.mark));
    expect(name.querySelector(".sr-only") !== null).toBe(glyph !== null);
    expect(contrastOf(name)).toBeGreaterThanOrEqual(glyph ? 3 : 4.5);
    // Whatever a theme's sizes: within its outline it is as high as a line of its title, or of its own words, and it is as
    // wide as what is in it.
    const inside = name.getBoundingClientRect();
    const line = Math.max(beside.height, sizes(name, "lineHeight"), glyph?.getBoundingClientRect().height ?? 0);
    expect(box.height - sizes(element, "borderTopWidth", "borderBottomWidth"), "as high as a line").toBeLessThanOrEqual(line + 2);
    const room = ["borderLeftWidth", "borderRightWidth", "paddingLeft", "paddingRight"];
    expect(box.width, "as wide as what is in it").toBeLessThanOrEqual(
      inside.width + sizes(element, ...room) + sizes(element.querySelector(".am-mark-chip"), ...room) + 1,
    );
    // On the line of its title it makes its row higher only by what it is higher than that.
    if (box.top < beside.bottom && beside.top < box.bottom) {
      const row = element.closest("[data-a2ui-row-id]").getBoundingClientRect().height;
      expect(row, `the row of ${element.title}`).toBeLessThanOrEqual(plain + Math.max(0, box.height - beside.height) + 1);
    }
  }
};
export const MarkBeside = list({data: everyMark, columns: BESIDE, play: besideTitle});
export const MarkBesideCards = list({data: everyMark, columns: BESIDE, layout: "cards", play: besideTitle});
export const MarkBesideCompact = list({data: everyMark, columns: BESIDE, layout: "compact", play: besideTitle});
export const MarkBesideInDirectionOfReading = list({data: everyMark, columns: BESIDE, dir: "rtl", play: besideTitle});
/** A theme that has a mark fill its card does not stretch one beside a title. */
export const MarkBesideWide = list({data: everyMark, columns: BESIDE, tokens: {"--ash-admin-mark-span": "100%"}, play: besideTitle});
export const MarkBesideLongText = list({data: [{...long[0], _mark_name: mark("stale", "Stale")}, ...rows], columns: BESIDE, width: 320});
export const MarkBesideNarrow = list({data: everyMark, columns: BESIDE, width: 320, play: besideTitle});

/** A row that has no icon has its words. */
export const IconOfSomeRows = list({
  rowClick: {...CHEVRON, iconPath: "_icon"},
  data: rows.map((row, index) => ({...row, _icon: index === 1 ? "" : "chevron_right"})),
  play: ({surface}) => expect(buttons(surface).map((button) => button.textContent.trim())).toEqual(["", "Open", "", "", ""]),
});
export const Cards = list({layout: "cards", play: named});
export const Narrow = list({width: 320, play: named});
export const LongText = list({data: long});
export const LongTextNarrow = list({data: long, width: 320, rowClick: ON_FOCUS});
export const Empty = list({data: [], play: ({surface}) => expect(part(surface, ".row-gauges")).toEqual([])});

const unseen = (button) => {
  const {width, height} = button.closest(".primary-action").getBoundingClientRect();
  return width <= 1 && height <= 1;
};
const onFocus = async ({surface, args}) => {
  const all = buttons(surface);
  expect(all.map(textOf)).toEqual(rows.map(() => "Show its history"));
  expect(all.every(unseen)).toBe(true);
  const heights = () => part(surface, "[data-a2ui-row-id]").map((row) => row.getBoundingClientRect().height);
  const before = heights();
  all[1].focus();
  expect(unseen(all[1])).toBe(false);
  expect(heights(), "no row moves for it").toEqual(before);
  const row = all[1].closest("[data-a2ui-row-id]").getBoundingClientRect();
  const box = all[1].getBoundingClientRect();
  expect(box.left >= row.left && box.right <= row.right, "it is in its row").toBe(true);
  expect(contrastOf(all[1])).toBeGreaterThanOrEqual(4.5);
  await userEvent.keyboard("{Enter}");
  await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
  // A press on the row is the same act.
  await userEvent.click(part(surface, "[data-a2ui-row-id]")[2].querySelector("[data-a2ui-column='asks']"));
  await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(2));
};
/** No button is seen until one has the focus. */
export const SeenOnFocus = list({rowClick: ON_FOCUS, play: onFocus});
export const SeenOnFocusInATable = list({rowClick: ON_FOCUS, layout: null, play: onFocus});
export const SeenOnFocusOnACard = list({rowClick: ON_FOCUS, layout: "cards", play: onFocus});

/** The gauge is under the text and as wide as it, so that one row can be compared with the next. */
export const GaugesAtTheFoot = list({
  play: ({surface}) => {
    const drawings = part(surface, ".am-gauge-drawing");
    expect(drawings).toHaveLength(rows.length);
    for (const drawing of drawings) {
      const line = drawing.closest(".list-row").querySelector(".card-fields").getBoundingClientRect();
      const box = drawing.getBoundingClientRect();
      expect(Math.abs(box.width - line.width)).toBeLessThanOrEqual(1);
      expect(box.top).toBeGreaterThanOrEqual(line.bottom);
    }
    // What is not known is hatched and says so, as beside a title.
    expect(part(surface, ".am-gauge").map((each) => each.hasAttribute("data-unknown"))).toEqual([false, false, true, true, false]);
    expect(textOf(part(surface, ".am-gauge")[2])).toBe("Disagreement: not known");
  },
});
/**
 * A record says why its measure is not known. That it is not stays in front of the reason, and the bar is hatched, so that
 * no reason is taken for a number, whatever its words are. One that says nothing is as before.
 */
const noSplit = (why) => ({value: null, label: `Disagreement: not known. ${why}`});
const REASONS = ["No candidates yet", "0%", null, null, LONG];
const reasoned = rows.map((row, index) => ({...row, _disagreement_name: REASONS[index] ? noSplit(REASONS[index]) : row._disagreement_name}));
const tellsWhy = ({surface}) => {
  const gauges = part(surface, ".am-gauge");
  expect(gauges.map(textOf)).toEqual(reasoned.map((row) => row._disagreement_name.label));
  for (const gauge of gauges) {
    expect(gauge.hasAttribute("data-unknown")).toBe(true);
    expect(gauge.querySelectorAll(".am-arm").length, "no arm, not even an empty one").toBe(0);
    expect(getComputedStyle(gauge.querySelector(".am-gauge-drawing")).backgroundImage).toContain("repeating-linear-gradient");
  }
};
export const WhyNotKnown = list({data: reasoned, play: tellsWhy});
export const WhyNotKnownNarrow = list({data: reasoned, width: 320, play: tellsWhy});
export const WhyNotKnownCards = list({data: reasoned, layout: "cards", columns: [TITLE, COLUMNS[1]], play: tellsWhy});
export const WhyNotKnownInATable = list({data: reasoned, layout: null, play: tellsWhy});
/** In a dense row the words are the name of the bar, and its tooltip. */
export const WhyNotKnownCompact = list({
  data: reasoned,
  layout: "compact",
  columns: [TITLE, COLUMNS[1]],
  play: ({surface}) => {
    tellsWhy({surface});
    expect(part(surface, ".am-gauge").map((gauge) => gauge.title)).toEqual(reasoned.map((row) => row._disagreement_name.label));
  },
});
/** A table has no foot of a row. */
export const GaugesInATable = list({layout: null, play: ({surface}) => expect(part(surface, ".am-gauge").map((each) => each.closest(".row-gauges"))).toEqual(rows.map(() => null))});
const steps = (value) => ({value, label: value === null ? "Assurance: not known" : `Assurance: ${value} of 5`});
export const TwoGauges = list({
  columns: [{...COLUMNS[0], assurance: {path: "_assurance_name"}}, COLUMNS[1]],
  data: rows.map((row, index) => ({...row, _assurance_name: steps(index === 2 ? null : index)})),
});

/** Only the stale one has a mark. One that the reader may not see and one of which nothing was said are unknown. */
export const MarkedRows = list({
  play: ({surface}) =>
    expect(part(surface, ".list-row").map((row) => row.querySelector(".am-mark")?.dataset.mark ?? null)).toEqual(["stale", null, null, "unknown", "unknown"]),
});

const evidence = (state, kind, label) => ({mark: kind, evidence: state, label});
const resting = rows.map((row, index) => ({
  ...row,
  _mark_name: [evidence("stale", "stale", "Stale"), mark("none", ""), evidence("accepted", "admitted", "Accepted as evidence"), mark("unknown", "Unknown"), mark("none", "")][index],
}));
const onlySome = ({surface}) =>
  expect(part(surface, ".list-row").map((row) => row.querySelector(".am-mark")?.dataset.evidence ?? row.querySelector(".am-mark")?.dataset.mark ?? null)).toEqual([
    "stale",
    null,
    "accepted",
    "unknown",
    null,
  ]);
/** The same where the evidence decides the mark: a record for which it says that there is none to draw has none. */
export const EvidencedRows = list({data: resting, play: onlySome});
export const EvidencedRowsNarrow = list({data: resting, columns: BESIDE, width: 320, play: onlySome});

const isOpen = (surface) => part(surface, "[data-a2ui-row-id]").map((row) => row.getAttribute("aria-current"));
/** The row whose record is open has a ground, and is said to be the current one, also where its button is its own. */
export const OpenRow = list({open: "r2", play: ({surface}) => expect(isOpen(surface)).toEqual([null, "true", null, null, null])});
export const OpenRowSeenOnFocus = list({open: "r2", rowClick: ON_FOCUS, play: ({surface}) => expect(isOpen(surface)).toEqual([null, "true", null, null, null])});

/** A theme gives the open row an edge, which moves nothing. */
const edged = (dir) =>
  list({
    dir,
    open: "r2",
    tokens: {"--ash-admin-row-open-edge-width": "5px"},
    play: ({surface}) => {
      const [first, second] = part(surface, ".list-row");
      expect(getComputedStyle(first, "::before").content).toBe("none");
      expect(getComputedStyle(second, "::before").borderInlineStartWidth).toBe("5px");
      expect(getComputedStyle(second, "::before").position).toBe("absolute");
      const width = (row) => row.querySelector(".list-row-line").getBoundingClientRect().width;
      expect(width(second)).toBe(width(first));
    },
  });
export const EdgeOfTheOpenRow = edged();
export const EdgeOfTheOpenRowRightToLeft = edged("rtl");
