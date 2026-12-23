// The mark of a value (`mark`, `AshA2ui.Mark`): whether it is a fact, a suggestion or not known. Every mark in every
// place that draws one, without its colour, and where there is no mark to draw.

import {expect, fn, userEvent} from "storybook/test";

import {differingPixels, inkOf} from "../../support/ink.js";
import {contrastOf} from "../../support/states.js";
import {at, basic, createSurface, deepElements, drawn, find, renderMessages, textOf} from "../../support/surface.js";

const load = (name) => import(`../../../priv/js/probe/fixtures/${name}_payload.json`).then((module) => module.default);

const WORDS = {
  proposed: "Proposed",
  observed: "Observed",
  admitted: "Admitted",
  authorized: "Authorized",
  unknown: "Unknown",
  conflicting: "Conflicting",
  stale: "Stale",
};
const MARKS = Object.keys(WORDS);

/** Every state of evidence (`evidence`, `AshA2ui.Evidence`): the mark it decides and its words. */
const EVIDENCE = {
  observed: ["observed", "Observed"],
  inferred: ["proposed", "Inferred"],
  submitted: ["proposed", "Submitted"],
  accepted: ["admitted", "Accepted as evidence"],
  established: ["admitted", "Established fact"],
  unverified: ["unknown", "Not verified"],
  conflicting: ["conflicting", "Conflicting"],
  stale: ["stale", "Stale"],
};
const STATES = Object.keys(EVIDENCE);
const entry = (mark) => ({mark, label: WORDS[mark]});
const evidence = (state) => ({mark: EVIDENCE[state][0], label: EVIDENCE[state][1], evidence: state});

const meta = {
  title: "Surfaces/Marks",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};
export default meta;

const marksOf = (surface, selector = ".am-mark") =>
  deepElements(surface).filter((element) => element.matches(selector) && element.getClientRects().length > 0);
const kinds = (surface, selector) => marksOf(surface, selector).map((element) => element.dataset.mark);

/** What holds of every mark: its words are read before the value, they can be read, and it cannot be pressed. */
const sound = (surface) => {
  const marks = marksOf(surface);
  expect(marks.length).toBeGreaterThan(0);
  for (const element of marks) {
    const {borderRadius, boxShadow, cursor} = getComputedStyle(element);
    const name = textOf(element);
    expect([borderRadius, boxShadow], `${name} is flat and square`).toEqual(["0px", "none"]);
    // It may sit in a row that is chosen with a click, and has no pointer of its own.
    expect(cursor, `${name} is no button`).toBe(getComputedStyle(element.parentElement).cursor);
    const [word, value] = [element.querySelector(".am-mark-name"), element.querySelector(".am-mark-value")];
    expect(textOf(word), `${name} says its mark`).not.toBe("");
    expect(word.compareDocumentPosition(value) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    if (!element.matches("[data-inline]")) expect(contrastOf(word), name).toBeGreaterThanOrEqual(4.5);
    expect(element.scrollWidth, `${name} holds its value`).toBeLessThanOrEqual(element.clientWidth + 1);
  }
};

/**
 * A dense row is as high as one without its marks, whatever a theme's sizes: their lines are in the padding of the cells.
 * Only a line that is thicker than the padding makes it higher, by the rest.
 */
const asHighAsPlain = (surface) => {
  const rows = deepElements(surface).filter((element) => element.matches("tbody tr"));
  const high = () => rows.map((row) => row.getBoundingClientRect().height);
  const marked = high();
  const over = rows.map((row) =>
    Math.max(
      ...[...row.querySelectorAll(".am-mark")].map((mark) => {
        const [line, room] = [getComputedStyle(mark).borderTopWidth, getComputedStyle(mark.closest("td, th")).paddingTop].map(parseFloat);
        return Math.max(0, 2 * (line - room));
      }),
    ),
  );
  const marks = marksOf(surface);
  for (const mark of marks) mark.style.display = "contents";
  const plain = high();
  for (const mark of marks) mark.style.display = "";
  for (const [index, height] of marked.entries()) expect(height, textOf(rows[index])).toBeLessThanOrEqual(plain[index] + over[index] + 1);
};

const field = (id, label, more = {}) => ({
  id,
  component: "fieldDisplay",
  label,
  value: at(`/detail/${id}/value`),
  mark: at(`/detail/${id}/_mark`),
  ...more,
});

/** Fields in a column, each over a record of its own. */
const fields = (entries, records) =>
  createSurface([basic("root", "Column", {children: entries.map(({id}) => id)}), ...entries], {detail: records});

const everyField = () => [
  ...MARKS.map((mark) => field(mark, "Amount")),
  {id: "plain", component: "fieldDisplay", label: "Amount", value: "1,250.00"},
];
const everyRecord = Object.fromEntries(MARKS.map((mark) => [mark, {value: "1,250.00", _mark: entry(mark)}]));

export const Field = {
  render: ({onAction}) => renderMessages(fields(everyField(), everyRecord), {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    // The last field declares none, and says nothing about its value.
    expect(kinds(surface)).toEqual(MARKS);
    expect(marksOf(surface).map(textOf)).toEqual(MARKS.map((mark) => `${WORDS[mark]} : 1,250.00`));
    sound(surface);
  },
};

const ROWS = MARKS.map((mark, index) => ({
  id: mark,
  name: ["Harbour lease", "Elm Court", "Maple Plaza", "North depot", "East depot", "Quay house", "Canal row"][index],
  amount: `${index + 1},250.00`,
  state: index % 2 ? "Signed" : "Draft",
  note: index === 4 ? "" : "Yes",
  _badge_state: index % 2 ? "Signed" : "Draft",
  _badge_tone_state: index % 2 ? "success" : "warning",
  _mark_amount: entry(mark),
  _mark_state: entry(MARKS.at(index - 1)),
}));

const grid = (props = {}) => ({
  id: "grid",
  component: "dataGrid",
  label: "Leases",
  rows: at("/records"),
  rowId: "id",
  rowActions: [],
  columns: [
    {label: "Lease", path: "name"},
    {label: "Amount", path: "amount", align: "end", mark: {path: "_mark_amount"}},
    {label: "State", path: "state", badge: {path: "_badge_state", tonePath: "_badge_tone_state"}, mark: {path: "_mark_state"}},
  ],
  children: [],
  ...props,
});
const board = (props, rows = ROWS) =>
  createSurface([{id: "root", component: "entityPage", title: "Leases", children: ["grid"]}, grid(props)], {records: rows});

const gridStory = (props, {rows, width, play, marks = MARKS} = {}) => ({
  render: ({onAction}) => renderMessages(board(props, rows), {onAction, width}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect([...new Set(kinds(surface))].sort()).toEqual([...marks].sort());
    sound(surface);
    await play?.(surface);
  },
});

export const GridCell = gridStory({}, {
  play: (surface) => {
    expect(kinds(surface, "td .am-mark").filter((_, index) => index % 2 === 0)).toEqual(MARKS);
  },
});

/** A dense row stays one line: the sign and the value, and the word as the mark's name and tooltip. */
export const GridCompact = gridStory({layout: "compact"}, {
  play: (surface) => {
    asHighAsPlain(surface);
    for (const element of marksOf(surface)) expect(element.title).toBe(WORDS[element.dataset.mark]);
  },
});

/** Badges in rows that contradict: the two lines of one are not taken for a part of the other's. */
const apart = (surface) => {
  const boxes = deepElements(surface)
    .filter((element) => element.matches("td .am-mark") && element.querySelector(".am-badge"))
    .map((mark) => mark.getBoundingClientRect());
  expect(boxes).toHaveLength(3);
  for (const [index, box] of boxes.slice(1).entries()) expect(box.top - boxes[index].bottom).toBeGreaterThanOrEqual(2);
};
export const CompactNeighbours = gridStory({layout: "compact"}, {
  marks: ["conflicting"],
  rows: ROWS.slice(0, 3).map((row) => ({...row, _mark_amount: entry("conflicting"), _mark_state: entry("conflicting")})),
  play: apart,
});

export const RowCard = gridStory({
  layout: "cards",
  columns: [
    {label: "Amount", path: "amount", mark: {path: "_mark_amount"}},
    {label: "State", path: "state", badge: {path: "_badge_state", tonePath: "_badge_tone_state"}, mark: {path: "_mark_state"}},
    {label: "Lease", path: "name"},
  ],
});

/** On a narrow page the table is a list of cards. */
export const NarrowGrid = gridStory({}, {width: 360});

export const RecordPanel = {
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          {id: "root", component: "entityPage", title: "Leases", children: ["panel"]},
          {id: "panel", component: "recordPanel", mode: "view", title: "Harbour lease", recordId: "l1", children: MARKS},
          ...everyField().slice(0, -1),
        ],
        {detail: everyRecord},
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(kinds(surface)).toEqual(MARKS);
    sound(surface);
  },
};

const editable = (id, more = {}) =>
  field(id, id === "rent" ? "Edited in place" : "Changed, not saved", {
    edit: {component: "facts", field: id, recordId: "l1", input: "text"},
    editVisible: at(`/detail/${id}/_edit`),
    editValue: at(`/detail/${id}/value`),
    editDraft: at(`/ui/edits/facts/values/${id}`),
    editError: at(`/detail/${id}/_error`),
    markUnsaved: "Unknown",
    ...more,
  });
const EDGES = [
  // The value, the mark it has, what is drawn.
  [field("empty", "Empty", {emptyText: "Not recorded"}), {value: null, _mark: entry("unknown")}, "unknown"],
  [field("none", "Read, and there is none", {emptyText: "None"}), {value: null, _mark: entry("admitted")}, "admitted"],
  [field("hidden", "Masked", {masked: at("/detail/hidden/_masked")}), {value: "Hidden", _masked: "You do not have access to this value.", _mark: entry("unknown")}, "unknown"],
  [field("missing", "No mark came"), {value: "1,250.00"}, "unknown"],
  [field("other", "A mark nobody knows"), {value: "1,250.00", _mark: {mark: "verified", label: "Verified"}}, "unknown"],
  [field("number", "Number", {format: "number"}), {value: "1250", _mark: entry("observed")}, "observed"],
  [field("flag", "Yes or no", {format: "boolean"}), {value: "true", _mark: entry("proposed")}, "proposed"],
  [
    field("link", "Reference", {link: at("/detail/link/_link")}),
    {value: "Ana Whitfield", _mark: entry("stale"), _link: {label: "Ana Whitfield", path: "/people/1", surface: "people"}},
    "stale",
  ],
  [
    field("long", "Long text"),
    {
      value:
        "The tenant pays the service charge of every floor, the lift and the yard, less what the insurer pays, and " +
        "https://example.org/a/very/long/address/without/a/place/to/break/in/it-anywhere-at-all-1042",
      _mark: entry("observed"),
    },
    "observed",
  ],
  [editable("rent"), {value: "900", _edit: true, _mark: entry("admitted")}, "admitted"],
  [
    editable("deposit", {editDraft: at("/detail/deposit/_draft")}),
    {value: "900", _draft: "950", _edit: true, _mark: entry("admitted"), _error: "The deposit is above what the contract allows."},
    "unknown",
  ],
];

const edges = (width) => ({
  render: ({onAction}) =>
    renderMessages(
      fields(
        EDGES.map(([component]) => component),
        Object.fromEntries(EDGES.map(([{id}, record]) => [id, record])),
      ),
      {onAction, width},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(kinds(surface)).toEqual(EDGES.map(([, , mark]) => mark));
    expect(textOf(surface)).not.toContain("Verified");
    sound(surface);
  },
});

/** Where there is no value, no mark, or a mark that nobody knows; every kind of value; a change that is not saved. */
export const Edges = edges();
/** In a narrow place a label is over its value, and the value has the whole width. */
export const Narrow = {
  ...edges(360),
  play: async ({canvasElement}) => {
    await edges().play({canvasElement});
    for (const row of deepElements(canvasElement).filter((element) => element.matches(".field"))) {
      const [label, value] = [".field-label", ".field-value"].map((part) => row.querySelector(part).getBoundingClientRect());
      expect(value.top, textOf(row)).toBeGreaterThanOrEqual(label.bottom);
    }
  },
};

/** A value is edited from inside its mark, and what is typed has the mark unknown until it is saved. */
export const Editing = {
  ...edges(),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const control = await find(surface, '[data-a2ui-edit="rent"]');
    expect(control.closest(".am-mark").dataset.mark).toBe("admitted");
    await userEvent.click(control);
    const input = await find(surface, "input");
    await userEvent.clear(input);
    await userEvent.type(input, "980{Enter}");
    await drawn(canvasElement);
    const after = await find(surface, '[data-a2ui-edit="rent"]');
    expect(textOf(after.closest(".am-mark"))).toContain("980");
    expect(after.closest(".am-mark").dataset.mark).toBe("unknown");
  },
};

const DECIDED = [...new Set(STATES.map((state) => EVIDENCE[state][0]))];
const states = (surface) => marksOf(surface).map((element) => element.dataset.evidence);
const evidenceRows = STATES.map((state, index) => ({
  id: state,
  name: `Case ${1041 + index}`,
  amount: `${index + 1},250.00`,
  _mark_amount: evidence(state),
}));
const evidenceColumns = [
  {label: "Case", path: "name"},
  {label: "Income", path: "amount", align: "end", mark: {path: "_mark_amount"}},
];

/** What the evidence for a value comes to: the outline is its mark's, the sign and the words are its own. */
export const Evidence = {
  render: ({onAction}) =>
    renderMessages(
      fields(
        STATES.map((state) => field(state, "Income")),
        Object.fromEntries(STATES.map((state) => [state, {value: "48,000", _mark: evidence(state)}])),
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(states(surface)).toEqual(STATES);
    expect(kinds(surface)).toEqual(STATES.map((state) => EVIDENCE[state][0]));
    expect(marksOf(surface).map((element) => textOf(element.querySelector(".am-mark-name")))).toEqual(STATES.map((state) => EVIDENCE[state][1]));
    sound(surface);
  },
};
export const EvidenceGridCell = gridStory({columns: evidenceColumns}, {rows: evidenceRows, marks: DECIDED});
export const EvidenceGridCompact = gridStory({columns: evidenceColumns, layout: "compact"}, {rows: evidenceRows, marks: DECIDED});
export const EvidenceRowCard = gridStory(
  {columns: [evidenceColumns[1], evidenceColumns[0]], layout: "cards"},
  {rows: evidenceRows, marks: DECIDED, width: 360},
);

const TINTS = {
  observed: ["light-dark(#1e40af, #93c5fd)"],
  inferred: ["light-dark(#6b21a8, #d8b4fe)", "light-dark(#faf5ff, #2e1065)"],
  accepted: ["light-dark(#166534, #86efac)", "light-dark(#f0fdf4, #052e16)"],
  established: ["light-dark(#166534, #86efac)", "light-dark(#f0fdf4, #052e16)"],
  conflicting: ["light-dark(#9f1239, #fda4af)", "light-dark(#fff1f2, #4c0519)"],
};

/** A colour that changes does so at once, and is not read on its way there. */
const still = (element) => {
  for (const part of [element, ...element.querySelectorAll("*")]) part.style.transition = "none";
};

const untinted = (element, [ink, ground] = ["initial", "initial"]) => {
  element.style.setProperty(`--ash-admin-mark-${element.dataset.mark}-ink`, ink);
  element.style.setProperty(`--ash-admin-mark-${element.dataset.mark}-ground`, ground);
  element.style.setProperty(`--ash-admin-evidence-${element.dataset.evidence}-ink`, ink);
  element.style.setProperty(`--ash-admin-evidence-${element.dataset.evidence}-ground`, ground);
};

/** A theme may tint a state. One it leaves alone has the ink and the ground of every mark. */
const tinted = (page = {}) => ({
  ...Evidence,
  render: (args) => {
    const host = Evidence.render(args);
    for (const [name, value] of Object.entries(page)) host.style.setProperty(name, value);
    for (const [state, [ink, ground]] of Object.entries(TINTS)) {
      host.style.setProperty(`--ash-admin-evidence-${state}-ink`, ink);
      if (ground) host.style.setProperty(`--ash-admin-evidence-${state}-ground`, ground);
    }
    return host;
  },
  play: async ({canvasElement}) => {
    await Evidence.play({canvasElement});
    const marks = marksOf(canvasElement.querySelector("a2ui-surface"));
    // Whatever the theme of the page has for them.
    for (const element of marks.filter(({dataset}) => !TINTS[dataset.evidence])) {
      still(element);
      untinted(element);
    }
    const inks = Object.fromEntries(
      marks.map((element) => [
        element.dataset.evidence,
        getComputedStyle(element.querySelector(".am-mark-name")).color,
      ]),
    );
    expect(inks.submitted).toBe(inks.stale);
    expect(new Set([inks.observed, inks.inferred, inks.accepted, inks.conflicting, inks.stale]).size).toBe(5);
  },
});
export const EvidenceTinted = tinted();
/** On a page whose theme has a colour for the others. */
export const EvidenceTintedPage = tinted({
  "--ash-admin-evidence-submitted-ink": "light-dark(#334155, #e2e8f0)",
  "--ash-admin-evidence-submitted-ground": "light-dark(#f1f5f9, #1e293b)",
  "--ash-admin-evidence-stale-ink": "light-dark(#713f12, #fde68a)",
  "--ash-admin-evidence-stale-ground": "light-dark(#fefce8, #422006)",
});

const MARK_TINTS = {
  stale: ["light-dark(rgb(113, 63, 18), rgb(253, 230, 138))", "light-dark(rgb(254, 252, 232), rgb(66, 32, 6))"],
  proposed: ["light-dark(rgb(107, 33, 168), rgb(216, 180, 254))", "light-dark(rgb(250, 245, 255), rgb(46, 16, 101))"],
};
/** 3.80: a theme may tint a mark that no evidence decides. Evidence that has a colour of its own keeps it. */
export const Tinted = {
  render: ({onAction}) => {
    const host = renderMessages(
      fields(
        [...MARKS, "inferred_state", "stale_state"].map((id) => field(id, "Income")),
        Object.fromEntries([
          ...MARKS.map((mark) => [mark, {value: "48,000", _mark: entry(mark)}]),
          ["inferred_state", {value: "48,000", _mark: evidence("inferred")}],
          ["stale_state", {value: "48,000", _mark: evidence("stale")}],
        ]),
      ),
      {onAction},
    );
    for (const name of ["ink", "ground"]) {
      for (const mark of MARKS) host.style.setProperty(`--ash-admin-mark-${mark}-${name}`, MARK_TINTS[mark]?.[name === "ink" ? 0 : 1] ?? "initial");
      host.style.setProperty(`--ash-admin-evidence-inferred-${name}`, name === "ink" ? "light-dark(rgb(0, 60, 60), rgb(200, 255, 255))" : "initial");
      host.style.setProperty(`--ash-admin-evidence-stale-${name}`, "initial");
    }
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface);
    const look = (element) => [getComputedStyle(element.querySelector(".am-mark-name")).color, getComputedStyle(element).backgroundColor];
    const [inks, grounds] = [0, 1].map((at) => Object.fromEntries(marksOf(surface).map((element) => [element.dataset.evidence ? `${element.dataset.evidence}!` : element.dataset.mark, look(element)[at]])));
    expect(inks.stale).toMatch(/^rgb\((113, 63, 18|253, 230, 138)\)$/);
    expect(grounds.stale).toMatch(/^rgb\((254, 252, 232|66, 32, 6)\)$/);
    expect([inks["stale!"], grounds["stale!"]], "the state has none of its own").toEqual([inks.stale, grounds.stale]);
    expect(inks["inferred!"]).toMatch(/^rgb\((0, 60, 60|200, 255, 255)\)$/);
    expect(grounds["inferred!"]).toBe(grounds.proposed);
    expect(new Set([inks.observed, inks.admitted, inks.authorized, inks.unknown, inks.conflicting]).size, "the others are as they were").toBe(1);
  },
};

/** The widths of the line that a theme may choose. */
const LINES = ["1px", "1.5px", "2px"];

/** A mark in black on white, whatever the theme of the page has for it. */
const blackOnWhite = (element, line) => {
  still(element);
  for (const [name, value] of [["ink", "black"], ["ground", "white"], ["width", line]]) element.style.setProperty(`--ash-admin-mark-${name}`, value);
  for (const of of ["no", element.dataset.mark])
    for (const [name, value] of [["ink", "black"], ["ground", "white"]]) element.style.setProperty(`--ash-admin-mark-${of}-${name}`, value);
  if (element.dataset.evidence) untinted(element, ["black", "white"]);
};

/**
 * No two marks are told apart by colour alone. Each is drawn over the same value in black and white, without its word
 * and its sign, so that the outline and the pattern are all there is.
 */
const withoutColour = (story, {width, height, selector = ".am-mark", kind = "mark", among = MARKS, keep = "", lines = ["1.5px"]}) => ({
  ...story,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const bare = (element, twin) => {
      if (element.matches(".am-mark")) Object.assign(twin.style, {width: `${width - 10}px`, height: `${height - 10}px`});
      else twin.style.visibility = keep && element.closest(keep) ? "visible" : "hidden";
    };
    for (const line of lines) {
      const drawings = [];
      for (const element of marksOf(surface, selector)) {
        blackOnWhite(element, line);
        drawings.push([element.dataset[kind], await inkOf(element, {width, height, change: bare})]);
        element.removeAttribute("style");
      }
      expect(drawings.map(([mark]) => mark)).toEqual(among);
      for (const [index, [mark, drawing]] of drawings.entries()) {
        expect(drawing.filter(Boolean).length, `${mark} is drawn`).toBeGreaterThan(20);
        for (const [other, rest] of drawings.slice(index + 1))
          expect(differingPixels(drawing, rest), `${mark} and ${other} with a line of ${line}`).toBeGreaterThan(20);
      }
    }
  },
});
export const WithoutColour = withoutColour(Field, {width: 160, height: 60, lines: LINES});
export const WithoutColourCompact = withoutColour(GridCompact, {width: 110, height: 34, selector: "td[data-col='1'] .am-mark", lines: LINES});

/** The same in the cells of a matrix, which has the small form. */
export const MatrixCell = {
  render: ({onAction}) =>
    renderMessages(
      createSurface(
        [
          basic("root", "Column", {children: ["matrix"]}),
          {id: "matrix", component: "matrixGrid", label: "Leases", matrix: at("/_matrix_leases"), beside: ["mark"]},
        ],
        {
          _matrix_leases: {
            columns: [{text: "Lease"}, {text: "Amount"}],
            rows: MARKS.map((mark) => ({cells: [{text: mark}, {text: "1,250.00", recorded: true, mark: entry(mark)}]})),
          },
        },
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(kinds(surface, "td .am-mark")).toEqual(MARKS);
    sound(surface);
  },
};
export const WithoutColourMatrix = withoutColour(MatrixCell, {width: 110, height: 34, selector: "td .am-mark", lines: LINES});

/**
 * At the size it has on the page: a mark with brackets has no closed side, so a third of each is open, the notch is
 * more than the line it sits in, and two lines go all the way round with paper between them. One side that is double, as
 * a theme may rule an alert, is no mark.
 */
const ownShape = (story, selector) => ({
  ...story,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const wordless = (element, twin) => {
      if (!element.matches(".am-mark")) twin.style.visibility = "hidden";
    };
    for (const line of LINES)
      for (const mark of ["observed", "authorized", "admitted", "conflicting"]) {
        const element = marksOf(surface, selector).find(({dataset}) => dataset.mark === mark);
        blackOnWhite(element, line);
        const [width, height] = [Math.round(element.offsetWidth), Math.round(element.offsetHeight)];
        const ink = await inkOf(element, {width, height, change: wordless});
        element.removeAttribute("style");
        const inked = (x, y) => ink[y * width + x];
        const sides = {
          left: Array.from({length: height}, (_, y) => inked(0, y)),
          right: Array.from({length: height}, (_, y) => inked(width - 1, y)),
          top: Array.from({length: width}, (_, x) => inked(x, 0)),
          bottom: Array.from({length: width}, (_, x) => inked(x, height - 1)),
        };
        for (const [side, pixels] of Object.entries(sides)) {
          const open = pixels.filter((on) => !on).length / pixels.length;
          if (mark === "observed") expect(open, `${side} of ${mark}, ${line}, ${width} by ${height}`).toBeGreaterThanOrEqual(1 / 3);
          else expect(open, `${side} of ${mark}, ${line}`).toBe(0);
        }
        // What is inked inside the line, in the corner.
        const inside = Math.ceil(parseFloat(line));
        let corner = 0;
        for (let y = inside; y < height / 2; y += 1) for (let x = Math.ceil(width * 0.6); x < width - inside; x += 1) corner += inked(x, y) ? 1 : 0;
        if (mark === "authorized") expect(corner, `the notch, ${line}`).toBeGreaterThan(20);
        if (mark === "admitted") expect(corner, `no notch, ${line}`).toBe(0);
        // From the edge inwards, across each side: how many lines before what the mark holds.
        const across = (at) => Array.from({length: 7}, (_, step) => (at(step) ? "#" : " ")).join("").trimEnd().split(/ +/).length;
        const [x, y] = [Math.round(width / 2), Math.round(height / 2)];
        const lines = [across((step) => inked(step, y)), across((step) => inked(width - 1 - step, y)), across((step) => inked(x, step)), across((step) => inked(x, height - 1 - step))];
        if (mark !== "observed") expect(lines, `lines of ${mark}, ${line}`).toEqual(Array(4).fill(mark === "conflicting" ? 2 : 1));
      }
  },
});
export const ShapeCompact = ownShape(GridCompact, "td[data-col='1'] .am-mark");
export const ShapeMatrix = ownShape(MatrixCell, "td .am-mark");

/** The sign of an observed value is a dot in a ring: at 16 pixels the dot is filled, and paper is between the two. */
export const ObservedSign = {
  render: ({onAction}) => {
    const host = renderMessages(fields([field("observed", "Amount")], everyRecord), {onAction});
    host.style.setProperty("--ash-admin-mark-glyph-size", "16px");
    return host;
  },
  play: async ({canvasElement}) => {
    const [mark] = marksOf(await drawn(canvasElement));
    blackOnWhite(mark, "1.5px");
    const alone = (element, twin) => {
      if (element.matches(".am-mark-name")) Object.assign(twin.style, {height: "16px", padding: "0"});
      if (element.matches(".am-mark-word")) twin.style.display = "none";
    };
    const ink = await inkOf(mark.querySelector(".am-mark-name"), {width: 16, height: 16, change: alone});
    mark.removeAttribute("style");
    const among = (from, to) =>
      ink.filter((_, index) => {
        const far = Math.hypot((index % 16) + 0.5 - 8, Math.floor(index / 16) + 0.5 - 8);
        return far >= from && far < to;
      });
    expect(among(0, 2.6).every(Boolean), "the dot").toBe(true);
    expect(among(3.4, 4.4).some(Boolean), "between the dot and the ring").toBe(false);
    expect(among(5, 6.2).every(Boolean), "the ring").toBe(true);
  },
};

const LONG_LEASE = "Harbour lease with the yard, the two upper floors and the parking places along the quay";

/** In the first column of a dense grid a value that does not fit is cut at the edge of its mark. The pointer has it all. */
export const LongFirstColumn = {
  render: ({onAction}) =>
    renderMessages(
      board(
        {layout: "compact", columns: [{label: "Lease", path: "name", mark: {path: "_mark_amount"}}, {label: "Amount", path: "amount", align: "end"}]},
        ROWS.map((row, index) => ({...row, name: index < 6 ? LONG_LEASE : "Canal row"})),
      ),
      {onAction, width: 420},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface);
    const marks = marksOf(surface, "tbody .am-mark");
    expect(marks.map(({dataset}) => dataset.mark)).toEqual(MARKS);
    for (const [index, element] of marks.entries()) {
      const value = element.querySelector(".am-mark-value");
      const [box, inner] = [element.getBoundingClientRect(), value.getBoundingClientRect()];
      expect(inner.right, "the value ends in its mark").toBeLessThanOrEqual(box.right);
      expect(element.closest("td, th").getBoundingClientRect().right).toBeGreaterThanOrEqual(box.right);
      await userEvent.hover(element);
      const word = WORDS[element.dataset.mark];
      expect(element.title).toBe(index < 6 ? `${word}: ${LONG_LEASE}` : word);
      expect(textOf(element)).toContain(index < 6 ? LONG_LEASE : "Canal row");
    }
    asHighAsPlain(surface);
  },
};

const VALUES = {yes: "Yes", no: "No"};
const signedMatrix = (rows) => ({
  render: ({onAction}) => {
    const host = renderMessages(
      createSurface(
        [
          basic("root", "Column", {children: ["matrix"]}),
          {id: "matrix", component: "matrixGrid", label: "Rules", matrix: at("/_matrix_rules"), beside: ["mark", "sign"]},
        ],
        {
          _matrix_rules: {
            columns: [{text: "Rule"}, {text: "1041"}],
            rows: rows.map(([mark, sign]) => ({
              cells: [{text: mark.label}, {text: VALUES[sign] ?? "Not known", recorded: Boolean(sign), ...(sign ? {sign} : {}), mark}],
            })),
          },
        },
      ),
      {onAction},
    );
    // As wide as what it holds, whatever the theme of the page has, or the signs are outside of the drawing.
    host.style.setProperty("--ash-admin-mark-span", "auto");
    return host;
  },
});
const SIGNED = {width: 48, height: 34, selector: "td .am-mark", keep: ".am-mark-glyph"};
/** A yes, a no and what is not known are told apart by their shape alone, in the same mark. */
export const SignsWithoutColour = withoutColour(signedMatrix([[entry("admitted"), "yes"], [entry("admitted"), "no"], [entry("unknown"), null]]), {
  ...SIGNED,
  kind: "sign",
  among: ["yes", "no", "none"],
});
/** And so is every state of evidence round one of them. */
export const SignedEvidenceWithoutColour = withoutColour(signedMatrix(STATES.map((state) => [evidence(state), "no"])), {
  ...SIGNED,
  kind: "evidence",
  among: STATES,
});

/** Also on a page whose theme sets a no and a mark apart, light on dark: the drawing is of the shapes alone. */
export const SignedEvidenceWithoutColourTinted = {
  ...SignedEvidenceWithoutColour,
  render: (args) => {
    const host = SignedEvidenceWithoutColour.render(args);
    for (const name of ["no", "stale", "admitted"]) {
      host.style.setProperty(`--ash-admin-mark-${name}-ink`, "rgb(250, 240, 220)");
      host.style.setProperty(`--ash-admin-mark-${name}-ground`, "rgb(40, 20, 50)");
    }
    return host;
  },
};

/** Two states of one mark have the same outline, and the sign tells them apart. */
export const EvidenceWithoutColour = withoutColour(Evidence, {width: 160, height: 60, kind: "evidence", among: STATES, keep: ".am-mark-glyph"});

/** How far a value was tested, and how far its sources disagree (`AshA2ui.Gauge`). `null` is not known. */
const LEVELS = [0, 1, 2, 3, 4, 5, null];
const APART = [0, 0.01, 0.25, 0.5, 0.75, 1, null];
const assurance = (value) => ({value, label: value === null ? "Assurance: not known" : `Assurance: ${value} of 5`});
const disagreement = (value) => ({value, label: value === null ? "Disagreement: not known" : `Disagreement: ${Math.round(value * 100)}%`});
const gaugesOf = (root, kind) => deepElements(root).filter((element) => element.matches(`.am-gauge[data-kind="${kind}"]`) && element.checkVisibility());
const gaugedRows = LEVELS.map((level, index) => ({
  id: `g${index}`,
  name: `Case ${1041 + index}`,
  amount: `${index + 1},250.00`,
  _mark_amount: entry(MARKS[index % MARKS.length]),
  _assurance_amount: assurance(level),
  _disagreement_amount: disagreement(APART[index]),
}));
const gaugedColumns = [
  {label: "Case", path: "name"},
  {
    label: "Income",
    path: "amount",
    align: "end",
    mark: {path: "_mark_amount"},
    assurance: {path: "_assurance_amount"},
    disagreement: {path: "_disagreement_amount"},
  },
];

/** Each says its number in words beside the drawing, and draws as much as it says. */
const gauged = (surface) => {
  expect(gaugesOf(surface, "assurance").map((gauge) => gauge.querySelectorAll(".am-tick[data-on]").length)).toEqual(LEVELS.map((level) => level ?? 0));
  for (const [index, gauge] of gaugesOf(surface, "assurance").entries()) {
    expect(textOf(gauge)).toBe(assurance(LEVELS[index]).label);
    expect(gauge.hasAttribute("data-unknown")).toBe(LEVELS[index] === null);
  }
  for (const [index, gauge] of gaugesOf(surface, "disagreement").entries()) {
    const reach = [...gauge.querySelectorAll(".am-arm-reach")].map((arm) => arm.getBoundingClientRect().width / Math.max(1, arm.parentElement.clientWidth));
    expect(textOf(gauge)).toBe(disagreement(APART[index]).label);
    expect(reach.length).toBe(APART[index] === null ? 0 : 2);
    for (const share of reach) expect(share).toBeCloseTo(APART[index], 1);
  }
};

export const Gauges = {
  render: ({onAction}) =>
    renderMessages(
      fields(
        gaugedRows.map(({id}) => field(id, "Income", {assurance: at(`/detail/${id}/_assurance`), disagreement: at(`/detail/${id}/_disagreement`)})),
        Object.fromEntries(
          gaugedRows.map((row) => [
            row.id,
            {value: row.amount, _mark: row._mark_amount, _assurance: row._assurance_amount, _disagreement: row._disagreement_amount},
          ]),
        ),
      ),
      {onAction},
    ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    gauged(surface);
    sound(surface);
  },
};
const SET = {
  "--ash-admin-mark-transform": "uppercase",
  "--ash-admin-mark-tracking": "1px",
  "--ash-admin-mark-glyph-size": "20px",
  "--ash-admin-mark-span": "100%",
  "--ash-admin-field-label-width": "90px",
  "--ash-admin-mark-width": "2px",
  "--ash-admin-mark-padding-block": "9px",
  "--ash-admin-mark-padding-inline": "13px",
  "--ash-admin-mark-gap": "11px",
  "--ash-admin-gauge-height": "14px",
  "--ash-admin-gauge-weight": "700",
  "--ash-admin-assurance-width": "70px",
  "--ash-admin-disagreement-width": "100%",
  "--ash-admin-field-label-align": "start",
};
const themed = (story, tokens, play) => ({
  ...story,
  render: (args) => {
    const host = story.render(args);
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
    return host;
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    sound(surface);
    await play(surface, (selector) => deepElements(surface).filter((element) => element.matches(selector) && element.checkVisibility()));
  },
});
const words = (element) => [getComputedStyle(element).textTransform, getComputedStyle(element).letterSpacing];
const box = (element) => element.getBoundingClientRect();

/** Every token of a mark, a measure and a label at a value of a theme's own. The measures follow the marks. */
export const Themed = themed(Gauges, SET, (_surface, every) => {
  for (const element of [...every(".am-mark-word"), ...every(".am-gauge-words")]) expect(words(element)).toEqual(["uppercase", "1px"]);
  for (const glyph of every(".am-mark-glyph")) expect([glyph.clientWidth, glyph.clientHeight]).toEqual([20, 20]);
  for (const label of every(".field-label")) expect(label.getBoundingClientRect().width).toBeLessThanOrEqual(90);
  for (const mark of every(".am-mark")) {
    expect(mark.offsetWidth).toBe(mark.closest(".field-value").clientWidth);
    // The hatching is beside the words and not under them, so it is as wide as the place.
    expect(mark.querySelector(".am-mark-chip").offsetWidth).toBeLessThan(mark.offsetWidth / 2);
    // The room round the words is the same in every mark, but for the strip of hatching before those of an unknown one.
    const [outer, chip] = [box(mark), box(mark.querySelector(".am-mark-chip"))];
    expect([chip.top - outer.top, outer.bottom - chip.bottom].map(Math.round), mark.dataset.mark).toEqual([11, 11]);
    if (mark.dataset.mark !== "unknown") expect(Math.round(chip.left - outer.left), mark.dataset.mark).toBe(15);
    const glyph = mark.querySelector(".am-mark-glyph");
    if (glyph) expect(Math.round(box(mark.querySelector(".am-mark-word")).left - box(glyph).right)).toBe(11);
  }
  for (const label of every(".field-label")) expect(box(label).top).toBe(box(label.closest(".field").querySelector(".field-value")).top);
  for (const gauge of every(".am-gauge")) {
    const {width, height} = box(gauge.querySelector(".am-gauge-drawing"));
    expect([width, height]).toEqual([gauge.dataset.kind === "assurance" ? 70 : box(gauge).width, 14]);
    expect(getComputedStyle(gauge.querySelector(".am-gauge-words")).fontWeight).toBe("700");
  }
});

/** The measures may have their own. */
export const ThemedGauges = themed(
  Gauges,
  {...SET, "--ash-admin-gauge-transform": "lowercase", "--ash-admin-gauge-tracking": "2px"},
  (_surface, every) => {
    for (const element of every(".am-mark-word")) expect(words(element)).toEqual(["uppercase", "1px"]);
    for (const element of every(".am-gauge-words")) expect(words(element)).toEqual(["lowercase", "2px"]);
  },
);

/** In a column a mark that fills its place keeps its value where the column has it. */
export const ThemedGridCell = themed(gridStory({}), SET, (_surface, every) => {
  for (const mark of every("td .am-mark")) {
    const cell = mark.closest("td");
    const {paddingLeft, paddingRight} = getComputedStyle(cell);
    expect(Math.abs(mark.offsetWidth - (cell.clientWidth - parseFloat(paddingLeft) - parseFloat(paddingRight)))).toBeLessThanOrEqual(1);
  }
  const ends = every("td.align-end .am-mark-value").map((value) => {
    const range = document.createRange();
    range.selectNodeContents(value);
    return range.getBoundingClientRect().right;
  });
  expect(Math.max(...ends) - Math.min(...ends)).toBeLessThanOrEqual(1);
});
export const ThemedGridCompact = themed(gridStory({layout: "compact", columns: gaugedColumns}, {rows: gaugedRows}), SET, (_surface, every) => {
  for (const mark of every("td .am-mark")) expect(mark.offsetWidth).toBeGreaterThan(0);
  for (const gauge of every("td .am-gauge")) {
    expect(gauge.getBoundingClientRect().right).toBeLessThanOrEqual(gauge.closest("td").getBoundingClientRect().right);
    // A dense row has one length for both, whatever the theme has for a card.
    expect(gauge.querySelector(".am-gauge-drawing").offsetWidth).toBe(48);
  }
});
/** The same under a line that is thicker than the padding of a dense cell. */
export const ThemedCompactNeighbours = themed(CompactNeighbours, {"--ash-admin-mark-width": "3px"}, (surface) => apart(surface));
export const GaugesGridCell = gridStory({columns: gaugedColumns}, {rows: gaugedRows, play: gauged});
export const GaugesGridCompact = gridStory({columns: gaugedColumns, layout: "compact"}, {
  rows: gaugedRows,
  play: (surface) => {
    gauged(surface);
    asHighAsPlain(surface);
    for (const gauge of gaugesOf(surface, "assurance")) expect(gauge.title).toBe(textOf(gauge));
  },
});
export const GaugesRowCard = gridStory(
  {columns: [gaugedColumns[1], gaugedColumns[0]], layout: "cards"},
  {rows: gaugedRows, width: 360, play: gauged},
);

/** A value may have them and no mark. A change that is not saved has neither. */
export const GaugesAlone = {
  render: ({onAction}) => {
    const alone = (id, more = {}) =>
      field(id, "Income", {mark: undefined, assurance: at(`/detail/${id}/_assurance`), disagreement: at(`/detail/${id}/_disagreement`), ...more});
    const unsaved = editable("changed", {
      mark: undefined,
      markUnsaved: undefined,
      assurance: at("/detail/changed/_assurance"),
      assuranceUnsaved: "Assurance: not known",
      disagreement: at("/detail/changed/_disagreement"),
      disagreementUnsaved: "Disagreement: not known",
    });
    const value = {value: "48,000", _assurance: assurance(4), _disagreement: disagreement(0.25)};
    const messages = fields([alone("saved"), unsaved], {saved: value, changed: {...value, _edit: true}});
    messages[0].createSurface.dataModel.ui = {...messages[0].createSurface.dataModel.ui, edits: {facts: {recordId: "l1", values: {changed: "52,000"}}}};
    return renderMessages(messages, {onAction, width: 360});
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(marksOf(surface)).toEqual([]);
    expect(gaugesOf(surface, "assurance").map(textOf)).toEqual(["Assurance: 4 of 5", "Assurance: not known"]);
    expect(gaugesOf(surface, "disagreement").map(textOf)).toEqual(["Disagreement: 25%", "Disagreement: not known"]);
  },
};

/** No two numbers of one kind look the same in black and white, and what is not known looks like none of them. */
export const GaugesWithoutColour = {
  ...Gauges,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    for (const [kind, values] of [["assurance", LEVELS], ["disagreement", APART]]) {
      const drawings = [];
      for (const gauge of gaugesOf(surface, kind)) {
        const drawing = gauge.querySelector(".am-gauge-drawing");
        for (const part of [gauge, ...gauge.querySelectorAll("*")]) part.style.transition = "none";
        gauge.style.setProperty(`--ash-admin-${kind}-ink`, "black");
        // A size that the drawing holds, whatever the theme of the page has.
        gauge.style.setProperty(`--ash-admin-${kind}-width`, "3rem");
        drawings.push(await inkOf(drawing, {width: 60, height: 20}));
        gauge.removeAttribute("style");
      }
      expect(drawings.length).toBe(values.length);
      for (const [index, drawing] of drawings.entries())
        for (const [offset, rest] of drawings.slice(index + 1).entries())
          if (kind === "assurance" || values[index] !== 0 || values[index + 1 + offset] !== 0.01)
            expect(differingPixels(drawing, rest), `${kind} ${values[index]} and ${values[index + 1 + offset]}`).toBeGreaterThan(20);
    }
  },
};

/** A surface as the encoder sends it: a table, a table drawn as cards and a detail card. */
export const Recorded = {
  loaders: [() => load("marks_admin")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => sound(await drawn(canvasElement)),
};

/** The basic catalog has no component for a mark, and says it in words beside the value. */
export const BasicFallback = {
  loaders: [() => load("marks_basic")],
  render: ({onAction}, {loaded}) => renderMessages(loaded.messages, {onAction}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    for (const word of ["Proposed", "Observed", "Admitted", "Unknown", "Stale"]) expect(textOf(surface)).toContain(word);
  },
};
