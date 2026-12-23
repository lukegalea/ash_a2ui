import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

const meta = componentMeta("matrixGrid");
export default {title: "Catalog/matrixGrid", ...meta};

const WORDS = {
  proposed: "Proposed",
  observed: "Observed",
  admitted: "Admitted",
  authorized: "Authorized",
  unknown: "Unknown",
  conflicting: "Conflicting",
  stale: "Stale",
};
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
const marked = (mark) => ({mark, label: WORDS[mark]});
const evidenced = (state) => ({mark: EVIDENCE[state][0], label: EVIDENCE[state][1], evidence: state});
const assurance = (value) => ({value, label: value === null ? "Assurance: not known" : `Assurance: ${value} of 5`});
const disagreement = (value) => ({value, label: value === null ? "Disagreement: not known" : `Disagreement: ${Math.round(value * 100)}%`});

// Cells as the server writes them. One that no record fills is unknown, with nothing to open.
const cell = (text, mark, more = {}) => ({text, recorded: true, mark: marked(mark), ...more});
const unfilled = (text = "Not known", more = {}) => ({text, recorded: false, mark: marked("unknown"), ...more});
const head = (text) => ({text, recorded: true});
const grid = (columns, rows) => ({
  columns: columns.map(head),
  rows: rows.map(([name, ...cells]) => ({cells: [head(name), ...cells]})),
});

const RECEIPT = {label: "Receipt for Outcome", action: "context_select", context: {context: "receipt"}};
const story = (matrix, {args = {}, parameters = {}, ...more} = {}) => ({
  args: {label: "Results", matrix: at("/_matrix_results"), beside: ["mark"], strings: {unknown: "Not known"}, ...args},
  parameters: {data: {_matrix_results: matrix}, ...parameters},
  ...more,
});

const part = (surface, selector) => deepElements(surface).filter((element) => element.matches(selector));
const cellsOf = (surface) => part(surface, "td");
const marks = (surface) => cellsOf(surface).map((element) => element.querySelector(".am-mark")?.dataset.mark);
const region = (surface) => part(surface, ".region")[0];

const CANDIDATES = ["Case", "Current", "Candidate 2", "Candidate 3"];
const RESULTS = grid(CANDIDATES, [
  ["Dosage check", cell("Improved", "admitted"), cell("Degraded", "observed"), cell("Improved", "proposed")],
  ["Allergy flag", cell("Failed", "stale"), unfilled(), cell("Approved", "authorized")],
  ["Triage note", cell("Improved", "unknown"), cell("No value", "admitted", {recorded: false}), unfilled("Hidden")],
]);

/** Every mark, a cell that no record fills, one that a record says is empty and one that the reader may not see. */
export const Marks = story(RESULTS, {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(marks(surface)).toEqual(["admitted", "observed", "proposed", "stale", "unknown", "authorized", "unknown", "admitted", "unknown"]);
    expect(cellsOf(surface).map(textOf)[4]).toBe("Unknown : Not known");
    // A heading for each column and each row, and nothing to press.
    expect(part(surface, "thead th[scope=col]").map(textOf)).toEqual(CANDIDATES);
    for (const {firstElementChild} of part(surface, "thead th")) expect(firstElementChild.getBoundingClientRect().height, "it is drawn").toBeGreaterThan(10);
    expect(part(surface, "tbody th[scope=row]").map(textOf)).toEqual(["Dosage check", "Allergy flag", "Triage note"]);
    expect(part(surface, "button")).toEqual([]);
    const [table] = part(surface, "table");
    expect([table.getAttribute("role"), table.getAttribute("aria-label")]).toEqual(["grid", "Results"]);
    // Their words are under the table, one time each, for who cannot point at a cell.
    expect(part(surface, ".legend li").map((element) => textOf(element).replace(/ ?: ?$/, ""))).toEqual([
      "Admitted",
      "Observed",
      "Proposed",
      "Stale",
      "Unknown",
      "Authorized",
    ]);
  },
});

const STATES = Object.keys(EVIDENCE);
/** What the evidence for a cell comes to: the outline is its mark's, the sign is its own. */
export const Evidence = story(
  grid(
    ["Claim", "Income", "Address"],
    [0, 2, 4, 6].map((index) => [
      `Claim ${1041 + index}`,
      ...STATES.slice(index, index + 2).map((state) => ({text: "48,000", recorded: true, mark: evidenced(state)})),
    ]),
  ),
  {
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      expect(cellsOf(surface).map((element) => element.querySelector(".am-mark").dataset.evidence)).toEqual(STATES);
      expect(marks(surface)).toEqual(STATES.map((state) => EVIDENCE[state][0]));
    },
  },
);

const LEVELS = [0, 1, 2, 3, 4, 5, null];
const APART = [0, 0.01, 0.25, 0.5, 0.75, 1, null];
/** How far each cell was tested, and how far its sources disagree. Not known is hatched, and 0 is not. */
export const Gauges = story(
  grid(
    ["Case", "Current", "Candidate"],
    LEVELS.map((level, index) => [
      `Case ${1041 + index}`,
      cell("Improved", "admitted", {assurance: assurance(level), disagreement: disagreement(APART[index])}),
      unfilled(undefined, {assurance: assurance(null), disagreement: disagreement(null)}),
    ]),
  ),
  {
    args: {beside: ["mark", "assurance", "disagreement"]},
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      const said = cellsOf(surface).map((element) => [...element.querySelectorAll(".am-gauge")].map(textOf));
      for (const [index, level] of LEVELS.entries()) {
        expect(said[index * 2]).toEqual([assurance(level).label, disagreement(APART[index]).label]);
        expect(said[index * 2 + 1]).toEqual(["Assurance: not known", "Disagreement: not known"]);
      }
    },
  },
);

// Cells that are a yes or a no (`cell_sign :yes_no`). The server sends the word and the sign.
const signed = (sign, mark, more = {}) => ({text: {yes: "Yes", no: "No"}[sign], recorded: true, sign, ...(mark ? {mark} : {}), ...more});
const said = (surface) => cellsOf(surface).map(textOf);
/** Each cell of a yes or a no shows its sign alone, with its word as its name and its tooltip. */
const signs = (surface) =>
  cellsOf(surface).map((element) => {
    const sign = element.querySelector(".am-sign");
    if (!sign) return null;
    const word = sign.querySelector(".sr-only");
    const {width, height} = word.getBoundingClientRect();
    expect([width, height], "the word is for a screen reader").toEqual([1, 1]);
    expect(sign.querySelector("svg").getBoundingClientRect().width).toBeGreaterThanOrEqual(12);
    expect(element.querySelector("[title]").title).toContain(textOf(word));
    expect(getComputedStyle(sign.querySelector("svg")).fill, "a sign is lines").toBe("none");
    const mark = element.querySelector('[data-mark="authorized"]');
    if (mark) expect(mark.getBoundingClientRect().right - sign.getBoundingClientRect().right, "it is beside the notch").toBeGreaterThanOrEqual(11);
    return sign.dataset.sign;
  });
const legends = (surface) => part(surface, ".legend").map((list) => [...list.children].filter((item) => item.checkVisibility()).map((item) => textOf(item).replace(/ ?: ?$/, "")));
/** The columns of signs are as wide as each other. */
const even = (surface) => {
  const widths = part(surface, "tbody tr:first-child td").map((element) => element.offsetWidth);
  expect(Math.max(...widths) - Math.min(...widths)).toBeLessThanOrEqual(2);
};

/** A yes is a tick and a no a cross, in the ink of words. What nobody recorded is neither: it is hatched. */
export const Signs = story(
  grid(
    ["Rule", "1041", "1042", "1043"],
    [
      ["Signed by both", signed("yes"), signed("no"), signed("yes")],
      ["Within the limit", signed("no"), unfilled(), signed("yes")],
      ["Dated", signed("yes"), unfilled("Hidden"), unfilled("More than one record")],
    ],
  ),
  {
    args: {beside: ["sign"]},
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      expect(signs(surface)).toEqual(["yes", "no", "yes", "no", null, "yes", "yes", null, null]);
      expect(said(surface)).toEqual(["Yes", "No", "Yes", "No", "Unknown : Not known", "Yes", "Yes", "Unknown : Hidden", "Unknown : More than one record"]);
      expect(legends(surface)).toEqual([["Yes", "No"], ["Unknown"]]);
      // A no is an answer: it has the colour of a yes, and that is the colour of words.
      const inks = part(surface, "td .am-sign:not(.am-mark *)").map((sign) => getComputedStyle(sign).color);
      expect(new Set([...inks, getComputedStyle(part(surface, "td")[0]).color]).size).toBe(1);
    },
  },
);

const KINDS = Object.keys(WORDS);
const COLUMNS = ["Mark", "Yes", "No", "Not known"];
/** The sign is what the value is, and the mark round it how that is known: any of the one goes with any of the other. */
export const SignsMarked = story(
  grid(COLUMNS, KINDS.map((mark) => [WORDS[mark], signed("yes", marked(mark)), signed("no", marked(mark)), unfilled()])),
  {
    args: {beside: ["mark", "sign"]},
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      expect(signs(surface)).toEqual(KINDS.flatMap(() => ["yes", "no", null]));
      expect(marks(surface)).toEqual(KINDS.flatMap((mark) => [mark, mark, "unknown"]));
      expect(said(surface)).toEqual(KINDS.flatMap((mark) => [`${WORDS[mark]} : Yes`, `${WORDS[mark]} : No`, "Unknown : Not known"]));
      const [words, names] = legends(surface);
      expect(words).toEqual(["Yes", "No"]);
      // A no is there beside a yes only where the theme draws it another way.
      expect(names.filter((name, index) => name !== names[index - 1])).toEqual(["Proposed", "Unknown", "Observed", "Admitted", "Authorized", "Conflicting", "Stale"]);
      const apart = ["ink", "ground"].some((name) => getComputedStyle(surface).getPropertyValue(`--ash-admin-mark-no-${name}`) !== "");
      expect(names.length).toBe(apart ? 14 : 7);
    },
  },
);

/** With evidence. A tick is a yes and nothing else, so accepted evidence has none of its own here, nor under the table. */
export const SignsEvidence = story(
  grid(
    COLUMNS,
    STATES.map((state) => [EVIDENCE[state][1], signed("yes", evidenced(state)), signed("no", evidenced(state)), unfilled()]),
  ),
  {
    args: {beside: ["mark", "sign"]},
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      expect(signs(surface)).toEqual(STATES.flatMap(() => ["yes", "no", null]));
      expect(said(surface).slice(9, 15)).toEqual([
        "Accepted as evidence : Yes",
        "Accepted as evidence : No",
        "Unknown : Not known",
        "Established fact : Yes",
        "Established fact : No",
        "Unknown : Not known",
      ]);
      const tick = part(surface, '.legend-sign [data-sign="yes"] path')[0].getAttribute("d");
      const ticks = part(surface, "path").filter((path) => path.getAttribute("d") === tick);
      expect(ticks.filter((path) => !path.closest('[data-sign="yes"]'))).toEqual([]);
    },
  },
);

/** With everything else a cell can have, where there is little room, from right to left. */
export const SignsReceipts = story(
  grid(
    ["Rule", ...Array.from({length: 9}, (_, index) => `${1041 + index}`)],
    Array.from({length: 6}, (_, row) => [
      `Rule ${row + 1}`,
      ...Array.from({length: 9}, (_, column) =>
        (row * 9 + column) % 7 === 3
          ? unfilled(undefined, {assurance: assurance(null), receipt: []})
          : signed((row + column) % 3 ? "yes" : "no", marked(KINDS[(row + column) % 4]), {
              assurance: assurance((row + column) % 6),
              receipt: [{address: `r/${row}/${column}`}],
            }),
      ),
    ]),
  ),
  {
    args: {beside: ["mark", "assurance", "receipt", "sign"], receipt: RECEIPT},
    parameters: {width: 360},
    play: async ({canvasElement, args}) => {
      canvasElement.querySelector("a2ui-surface").parentElement.dir = "rtl";
      const surface = await drawn(canvasElement);
      expect(signs(surface).filter(Boolean).length).toBe(46);
      even(surface);
      await userEvent.click(cellsOf(surface)[0].querySelector("button"));
      await waitFor(() => expect(JSON.stringify(args.onAction.mock.lastCall?.[0])).toContain('"value":"r/0/0"'));
    },
  },
);

const wide = (rows, columns, more = () => ({})) => {
  const kinds = Object.keys(WORDS);
  return grid(
    ["Case", ...Array.from({length: columns}, (_, index) => `Candidate ${index + 1}`)],
    Array.from({length: rows}, (_, row) => [
      `Case ${1000 + row}`,
      ...Array.from({length: columns}, (_, column) =>
        (row * 7 + column) % 9 === 4
          ? unfilled(undefined, {...more(null)})
          : cell(["Improved", "Degraded", "No change"][(row + column) % 3], kinds[(row + column) % kinds.length], more(`r/${row}/${column}`)),
      ),
    ]),
  );
};
const receipts = (address) => ({receipt: address ? [{address}] : []});

/** Each cell that has a receipt opens its own, with the pointer and from the keyboard: one tab stop, then the arrows. */
export const Receipts = story(wide(12, 8, receipts), {
  args: {beside: ["mark", "receipt"], receipt: RECEIPT},
  parameters: {width: 720},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const table = await find(surface, "table");
    expect([table.getAttribute("role"), table.getAttribute("aria-label")]).toEqual(["grid", "Results"]);
    const focused = () => table.getRootNode().activeElement;
    const place = () => [focused().parentElement.sectionRowIndex, focused().cellIndex - 1];
    const sent = () => args.onAction.mock.lastCall?.[0];

    expect(part(surface, '[tabindex="0"]').map((element) => element.localName)).toEqual(["td"]);
    await userEvent.tab();
    expect(place()).toEqual([0, 0]);
    await userEvent.keyboard("{Enter}");
    await waitFor(() => expect(JSON.stringify(sent())).toContain('"value":"r/0/0"'));

    await userEvent.keyboard("{ArrowDown}{ArrowRight}{ArrowRight}");
    expect(place()).toEqual([1, 2]);
    await userEvent.keyboard(" ");
    await waitFor(() => expect(JSON.stringify(sent())).toContain('"value":"r/1/2"'));

    // To a corner and no further, with the cell out from under the headers.
    await userEvent.keyboard("{Control>}{End}{/Control}{ArrowRight}{ArrowDown}");
    expect(place()).toEqual([11, 7]);
    await userEvent.keyboard("{Home}");
    expect(place()).toEqual([11, 0]);
    const box = focused().getBoundingClientRect();
    expect(box.left).toBeGreaterThanOrEqual(table.querySelector("tbody th").getBoundingClientRect().right - 1);

    // A cell that no record fills has nothing to open.
    const calls = args.onAction.mock.calls.length;
    const none = cellsOf(surface)[4];
    expect(none.querySelector("button")).toBe(null);
    none.focus();
    await userEvent.keyboard("{Enter}");
    expect(args.onAction.mock.calls.length).toBe(calls);

    await userEvent.click(cellsOf(surface)[1].querySelector("button"));
    await waitFor(() => expect(JSON.stringify(sent())).toContain('"value":"r/0/1"'));
    // The tab stop is where the reader was.
    expect(part(surface, '[tabindex="0"]')).toEqual([cellsOf(surface)[1]]);
    expect(cellsOf(surface)[1].querySelector("button").getAttribute("aria-label") ?? textOf(cellsOf(surface)[1].querySelector("button"))).toContain(
      "Case 1000, Candidate 2",
    );
  },
});

/** One tab stop also with nothing to open: the arrows, Home and End bring every cell into view, and Enter and Space do nothing. */
export const Arrows = story(wide(12, 8), {
  parameters: {width: 720},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const root = (await find(surface, "table")).getRootNode();
    const place = () => [root.activeElement.parentElement.sectionRowIndex, root.activeElement.cellIndex - 1];
    expect(part(surface, '[tabindex="0"]').map((element) => element.localName)).toEqual(["td"]);
    expect(region(surface).hasAttribute("tabindex")).toBe(false);
    await userEvent.tab();
    expect(place()).toEqual([0, 0]);
    await userEvent.keyboard("{ArrowDown}{ArrowDown}{ArrowRight}{ArrowUp}{ArrowLeft}{ArrowLeft}");
    expect(place()).toEqual([1, 0]);
    await userEvent.keyboard("{End}");
    expect(place()).toEqual([1, 7]);
    await userEvent.keyboard("{Control>}{End}{/Control}");
    expect(place()).toEqual([11, 7]);
    const [cell, frame] = [root.activeElement, region(surface)].map((element) => element.getBoundingClientRect());
    expect(cell.right <= frame.right + 1 && cell.bottom <= frame.bottom + 1, "it is in view").toBe(true);
    await userEvent.keyboard("{Control>}{Home}{/Control}");
    expect(place()).toEqual([0, 0]);
    await userEvent.keyboard("{ArrowRight}{Enter} ");
    expect(args.onAction).not.toHaveBeenCalled();
    // One more Tab leaves it, and Shift and Tab comes back to the cell that was left.
    await userEvent.tab();
    expect(root.activeElement?.localName).not.toBe("td");
    await userEvent.tab({shift: true});
    expect(place()).toEqual([0, 1]);
  },
});

/**
 * 3.83: what the rows are is plain, and the heading over them is not drawn. It is read as before, the other headings are
 * drawn, and the headings of the rows are as wide as they were.
 */
const withoutCorner = (story, parameters = {}) => ({
  ...story,
  args: {...story.args, hideCorner: true},
  parameters: {...story.parameters, ...parameters},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [corner, ...others] = part(surface, "thead th");
    expect(textOf(corner)).toBe("Case");
    expect([corner.scope, corner.checkVisibility()]).toEqual(["col", true]);
    const {width, height} = corner.firstElementChild.getBoundingClientRect();
    expect([width, height], "it is for a screen reader").toEqual([1, 1]);
    for (const heading of others) expect(heading.firstElementChild.getBoundingClientRect().height, textOf(heading)).toBeGreaterThan(10);
    // Nothing scrolls under the corner, and it stays as wide as the headings of the rows.
    expect(corner.offsetWidth).toBe(part(surface, "tbody th")[0].offsetWidth);
    expect([getComputedStyle(corner).position, getComputedStyle(corner).backgroundColor]).toEqual(["sticky", getComputedStyle(others[0] ?? corner).backgroundColor]);
  },
});
export const CornerNotDrawn = withoutCorner(Marks);
export const CornerNotDrawnNarrow = withoutCorner(Receipts, {width: 360});
/** One whose rows the reader may not see says so in their headings, and one of no rows draws nothing. */
export const CornerNotDrawnHidden = withoutCorner(
  story({
    columns: CANDIDATES.map(head),
    rows: [{cells: [{text: "Hidden", recorded: false}, unfilled(), unfilled(), unfilled()]}, {cells: [{text: "Not known", recorded: false}, unfilled(), unfilled(), unfilled()]}],
  }),
);
export const CornerNotDrawnEmpty = story(grid(CANDIDATES, []), {
  args: {hideCorner: true},
  play: async ({canvasElement}) => {
    const surface = canvasElement.querySelector("a2ui-surface");
    await waitFor(() => expect(part(surface, "ash-admin-matrix-grid").length).toBe(1));
    expect(part(surface, "table")).toEqual([]);
  },
});

/** A matrix of no columns has no cell to be in, and what scrolls is the tab stop. */
export const NoColumns = story(grid(["Case"], [["Dosage check"], ["Allergy flag"]]), {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(part(surface, "table")[0].getAttribute("role")).toBe(null);
    expect([region(surface).tabIndex, region(surface).getAttribute("aria-label")]).toEqual([0, "Results"]);
  },
});

/** What is not what a cell should be is unknown, in words: never blank, never 0 and never a fact. */
export const Malformed = story(
  {
    columns: [head("Case"), head("Current"), {text: ""}, null],
    rows: [
      {cells: [head("No cells")]},
      {cells: [head("No marks"), {text: "Improved", recorded: true}, {text: "", recorded: true, mark: marked("admitted")}, 7]},
      {cells: [null, {...cell("Improved", "admitted"), mark: {mark: "verified", label: "Verified"}}, {text: 0, mark: marked("admitted")}, cell("   ", "admitted")]},
      {cells: "none"},
      null,
    ],
  },
  {
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      expect(new Set(marks(surface))).toEqual(new Set(["unknown"]));
      expect(cellsOf(surface).length).toBe(15);
      const said = cellsOf(surface).map(textOf);
      expect(said.filter((text) => text === "Unknown : Improved").length).toBe(2);
      expect(said.filter((text) => text === "Unknown : Not known").length).toBe(13);
      expect(part(surface, "th").map(textOf)).not.toContain("");
    },
  },
);

/** A reader of another language, from right to left. */
export const RightToLeft = story(wide(6, 12, receipts), {
  args: {beside: ["mark", "receipt"], receipt: RECEIPT},
  parameters: {width: 720},
  play: async ({canvasElement}) => {
    canvasElement.querySelector("a2ui-surface").parentElement.dir = "rtl";
    const surface = await drawn(canvasElement);
    cellsOf(surface)[0].focus();
    await userEvent.keyboard("{ArrowLeft}{ArrowLeft}{ArrowRight}");
    expect((await find(surface, "table")).getRootNode().activeElement).toBe(cellsOf(surface)[1]);
  },
});

/** The headers stay while the cells scroll, both ways, also where there is little room. */
const sticks = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const scroller = region(surface);
  const at = (selector) => {
    const [a, b] = [part(surface, selector)[0].getBoundingClientRect(), scroller.getBoundingClientRect()];
    return [Math.round(a.left - b.left), Math.round(a.top - b.top)];
  };
  const before = at("thead th:first-child");
  // As far as there is to go, which is another length in every theme, and more than a row and a column.
  scroller.scrollTo({left: scroller.scrollWidth, top: scroller.scrollHeight, behavior: "instant"});
  const [row, column] = [part(surface, "tbody tr")[0].offsetHeight, part(surface, "td")[0].offsetWidth];
  expect(scroller.scrollTop).toBeGreaterThan(2 * row);
  expect(scroller.scrollLeft).toBeGreaterThan(column);
  expect(at("thead th:first-child")).toEqual(before);
  expect(at("thead th:nth-child(5)")[1]).toBe(before[1]);
  expect(at("tbody tr:nth-child(9) th")[0]).toBe(before[0]);
  // More than half of the width is left for the cells, and the page itself does not scroll.
  expect(part(surface, "tbody th")[0].offsetWidth).toBeLessThan(scroller.clientWidth / 2);
  expect(document.documentElement.scrollWidth).toBeLessThanOrEqual(document.documentElement.clientWidth);
  // What is under a header does not show through it.
  const corner = scroller.getBoundingClientRect();
  const top = part(surface, "table")[0].getRootNode().elementFromPoint(corner.left + 20, corner.top + 12);
  expect(top.closest("th")).toBe(part(surface, "thead th")[0]);
};

/** 40 rows by 60 columns. Axe takes longer than a test may over 2,400 cells, which are those of the other stories. */
export const Large = story(wide(40, 60), {parameters: {a11y: {test: "off"}}, play: sticks});

/** In a place of its own height, so that there is something to scroll whatever a theme makes of a row. */
export const Narrow = story(wide(24, 8, receipts), {
  args: {beside: ["mark", "receipt"], receipt: RECEIPT},
  parameters: {width: 360},
  render: (args, context) => {
    const host = meta.render(args, context);
    host.style.setProperty("--ash-admin-matrix-height", "24rem");
    return host;
  },
  play: sticks,
});

const HEADER = {
  "--ash-admin-matrix-header-font": "monospace",
  "--ash-admin-matrix-header-font-size": "17px",
  "--ash-admin-matrix-header-font-weight": "700",
  "--ash-admin-matrix-header-transform": "uppercase",
  "--ash-admin-matrix-header-tracking": "2px",
};
/** A theme sets the headings of the columns, and nothing else with them. */
export const ThemedHeadings = {
  ...Marks,
  render: (args, context) => {
    const host = meta.render(args, context);
    for (const [name, value] of Object.entries(HEADER)) host.style.setProperty(name, value);
    return host;
  },
  play: async (context) => {
    await Marks.play(context);
    const surface = await drawn(context.canvasElement);
    const set = (element) => {
      const {fontFamily, fontSize, fontWeight, textTransform, letterSpacing} = getComputedStyle(element);
      return [fontFamily, fontSize, fontWeight, textTransform, letterSpacing];
    };
    for (const heading of part(surface, "thead th")) expect(set(heading)).toEqual(Object.values(HEADER));
    for (const other of part(surface, "tbody th, td")) for (const [index, value] of set(other).entries()) expect(value).not.toBe(Object.values(HEADER)[index]);
  },
};

const ASKEW = {
  "--ash-admin-matrix-header-align": "center",
  "--ash-admin-matrix-cell-align": "center",
  "--ash-admin-matrix-row-font-weight": "400",
  "--ash-admin-mark-no-ink": "light-dark(rgb(120, 30, 90), rgb(250, 190, 225))",
  "--ash-admin-mark-no-ground": "light-dark(rgb(255, 240, 250), rgb(60, 10, 40))",
};
/** A theme puts the cells under the middle of their headings, has lighter rows, and sets a no apart from a yes. */
export const ThemedAnswers = {
  ...SignsMarked,
  render: (args, context) => {
    const host = meta.render(args, context);
    for (const [name, value] of Object.entries(ASKEW)) host.style.setProperty(name, value);
    return host;
  },
  play: async (context) => {
    await SignsMarked.play(context);
    const surface = await drawn(context.canvasElement);
    const middle = (element) => {
      const {left, width} = element.getBoundingClientRect();
      return left + width / 2;
    };
    const headings = part(surface, "thead th").slice(1);
    for (const heading of headings) expect(Math.abs(middle(heading.querySelector(".words")) - middle(heading))).toBeLessThanOrEqual(1.5);
    for (const value of cellsOf(surface)) expect(Math.abs(middle(value.querySelector(".am-mark")) - middle(value))).toBeLessThanOrEqual(1.5);
    for (const heading of part(surface, "tbody th")) expect(getComputedStyle(heading).fontWeight).toBe("400");
    for (const mark of part(surface, "td .am-mark")) {
      const no = mark.dataset.sign === "no";
      expect(getComputedStyle(mark.querySelector(".am-sign") ?? mark).color).toMatch(no ? /^rgb\((120, 30, 90|250, 190, 225)\)$/ : /^(?!rgb\((120, 30, 90|250, 190, 225)\))/);
    }
    // What is under the matrix has the mark of a no as it is drawn in it, with the cross.
    expect(part(surface, ".legend-no").length).toBe(KINDS.length);
    for (const item of part(surface, ".legend-no")) {
      const drawnThere = item.querySelector(".am-mark");
      const [inCell] = part(surface, `td .am-mark[data-sign="no"][data-mark="${drawnThere.dataset.mark}"]`);
      const look = (mark) => [mark.dataset.mark, getComputedStyle(mark).backgroundColor, getComputedStyle(mark.querySelector(".am-mark-name") ?? mark).color];
      if (inCell.querySelector(".am-mark-name")) expect(look(drawnThere)).toEqual(look(inCell));
      expect(drawnThere.querySelector('[data-sign="no"]')).not.toBeNull();
    }
    // How each is known is drawn as it is without the theme.
    expect(marks(surface)).toEqual(KINDS.flatMap((mark) => [mark, mark, "unknown"]));
  },
};

const SIZES = {
  "--ash-admin-matrix-line-width": "0px",
  "--ash-admin-matrix-cell-height": "2rem",
  "--ash-admin-matrix-row-width": "20rem",
  "--ash-admin-matrix-column-width": "4rem",
  "--ash-admin-mark-span": "100%",
  "--ash-admin-matrix-cell-align": "center",
  "--ash-admin-matrix-header-align": "center",
};
const set = (story, tokens) => ({
  ...story,
  render: (args, context) => {
    const host = meta.render(args, context);
    for (const [name, value] of Object.entries(tokens)) host.style.setProperty(name, value);
    return host;
  },
});
const ANSWERED = story(
  grid(
    ["Rule", "1019", "1024", "1031", "1038"],
    [
      ["Certificate names the site", signed("yes", marked("admitted")), signed("no", marked("admitted")), signed("no", marked("authorized")), unfilled()],
      ["Certificate valid for thirty days or more", signed("no", marked("proposed")), signed("yes", marked("admitted")), unfilled(), signed("yes", marked("conflicting"))],
    ],
  ),
  {args: {beside: ["mark", "sign"]}},
);
/** How many lines the words of `element` take. */
const linesOf = (element) => {
  const range = document.createRange();
  range.selectNodeContents(element);
  return new Set([...range.getClientRects()].map(({top}) => Math.round(top))).size;
};
/** 3.80: a theme takes the lines away, makes the cells higher and the columns as wide as each other. */
export const ThemedSizes = {
  ...set(ANSWERED, SIZES),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    for (const element of [...part(surface, "th, td"), ...part(surface, ".region")]) {
      const {borderInlineEndWidth, borderBlockEndWidth} = getComputedStyle(element);
      expect([borderInlineEndWidth, borderBlockEndWidth]).toEqual(["0px", "0px"]);
    }
    // A column that has room for the widest mark of the theme is as wide as any other, whatever the sign.
    const widths = () => part(surface, "td").map((element) => element.getBoundingClientRect().width);
    surface.parentElement.style.setProperty("--ash-admin-matrix-column-width", `${Math.max(...widths())}px`);
    expect(Math.max(...widths()) - Math.min(...widths()), "whatever the sign").toBeLessThanOrEqual(1);
    for (const mark of part(surface, "td .am-mark")) {
      const [box, inner] = [mark.getBoundingClientRect(), (mark.querySelector(".am-mark-glyph") ?? mark).getBoundingClientRect()];
      expect(box.height).toBeGreaterThanOrEqual(32);
      expect(Math.abs(box.top + box.height / 2 - inner.top - inner.height / 2), "in the middle").toBeLessThanOrEqual(1.5);
    }
    for (const heading of part(surface, "tbody th")) {
      expect(heading.getBoundingClientRect().width).toBeGreaterThanOrEqual(320);
      expect(linesOf(heading.querySelector(".words")), "on one line").toBe(1);
    }
  },
};
/** In a narrow place the headings of the rows leave room for the cells. */
export const ThemedSizesNarrow = {
  ...set(ANSWERED, SIZES),
  parameters: {...ANSWERED.parameters, width: 360},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    for (const heading of part(surface, "tbody th")) expect(heading.getBoundingClientRect().width).toBeLessThanOrEqual(140);
  },
};
/** The lines have a colour and a width of their own, and the headings of the rows take what is left. */
export const ThemedLines = {
  ...set(ANSWERED, {"--ash-admin-matrix-line-width": "2px", "--ash-admin-matrix-line-color": "rgb(0, 120, 110)", "--ash-admin-matrix-column-width": "4rem"}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const {borderInlineEndWidth, borderInlineEndColor} = getComputedStyle(part(surface, "td")[0]);
    expect([borderInlineEndWidth, borderInlineEndColor]).toEqual(["2px", "rgb(0, 120, 110)"]);
    expect(part(surface, "tbody th")[0].getBoundingClientRect().width).toBeGreaterThan(part(surface, "td")[0].getBoundingClientRect().width * 2);
  },
};

const FILES = grid(
  ["Rule", "certificate_scanner.ex", "instrument_register.setup.ex", "case_7.ex"],
  [
    ["Certificate names the site", signed("yes", marked("admitted")), signed("no", marked("admitted")), signed("yes", marked("proposed"))],
    ["Certificate valid for thirty days or more", signed("no", marked("proposed")), signed("yes", marked("admitted")), unfilled()],
  ],
);
const columnHeadings = (surface) => part(surface, "thead th:not(:first-child) .words");
/** 3.86: a theme sets how wide a heading of a column gets, and long headings wrap so that every column is in sight. */
export const ThemedHeadingWidth = {
  ...set(story(FILES, {args: {beside: ["mark", "sign"]}}), {"--ash-admin-matrix-header-width": "6rem", "--ash-admin-matrix-column-width": "4rem"}),
  parameters: {...story(FILES).parameters, width: 520},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    for (const heading of columnHeadings(surface)) expect(heading.getBoundingClientRect().width).toBeLessThanOrEqual(6 * rem + 1);
    const lines = columnHeadings(surface).map(linesOf);
    expect(Math.max(...lines), "a long heading wraps").toBeGreaterThan(1);
    expect(lines[2], "a short one does not").toBe(1);
    expect(region(surface).scrollWidth, "every column in sight").toBeLessThanOrEqual(region(surface).clientWidth);
  },
};
/** Without the token a heading of a column is as wide as before, and the same matrix scrolls in the same place. */
export const HeadingWidthDefault = {
  ...set(story(FILES, {args: {beside: ["mark", "sign"]}}), {"--ash-admin-matrix-column-width": "4rem"}),
  parameters: {...story(FILES).parameters, width: 520},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const widths = columnHeadings(surface).map((heading) => heading.getBoundingClientRect().width);
    expect(Math.max(...widths)).toBeGreaterThan(6 * rem + 1);
    expect(Math.max(...widths)).toBeLessThanOrEqual(12 * rem + 1);
    expect(region(surface).scrollWidth).toBeGreaterThan(region(surface).clientWidth);
  },
};

const LONG =
  "The candidate left out the dose of the second medicine and " +
  "https://example.org/a/very/long/address/without/a/place/to/break/in/it-anywhere-at-all-1042";
export const LongText = story(
  grid(["Case, with the question that was put to each of the candidates", "Current", LONG], [[LONG, cell(LONG, "observed"), cell("Improved", "admitted")]]),
  {
    play: async ({canvasElement}) => {
      const surface = await drawn(canvasElement);
      for (const box of part(surface, "th, td, .am-mark")) expect(box.scrollWidth).toBeLessThanOrEqual(box.clientWidth + 1);
    },
  },
);

/** In a narrow place a long value fits beside its heading, so that it is read without scrolling along each line. */
export const NarrowLongText = story(grid(["Case", "Current"], [[LONG, cell(LONG, "observed")]]), {
  parameters: {width: 360},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [region] = part(surface, ".region");
    expect(region.scrollWidth).toBeLessThanOrEqual(region.clientWidth);
  },
});

/** Without a row there is nothing to head. The table's empty state says so beside it. */
export const Empty = story(
  {columns: [head("Case")], rows: []},
  {
    play: async ({canvasElement}) => {
      const matrix = await find(canvasElement.querySelector("a2ui-surface"), "ash-admin-matrix-grid");
      await matrix.updateComplete;
      expect(matrix.renderRoot.querySelector("table")).toBe(null);
    },
  },
);
