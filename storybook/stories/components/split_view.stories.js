import {expect, userEvent, waitFor} from "storybook/test";

import {at, basic, componentMeta, deepElements, drawn, find, linesOf, rowOf, textOf} from "../../support/surface.js";

export default {title: "Catalog/splitView", ...componentMeta("splitView", {parameters: {wrap: "page"}})};

const column = (name, label, extra = {}) => ({
  id: `layout_${name}`,
  name,
  label,
  weight: 1,
  min: 0,
  expanded: false,
  collapse: false,
  childIds: [`${name}_section`],
  ...extra,
});

const COLUMNS = [
  column("queue", "Queue", {min: 240}),
  column("record", "The case", {weight: 2, expanded: true}),
  column("evidence", "Evidence", {min: 240, collapse: true}),
];

const text = (id, value) => basic(id, "Text", {text: value});
const section = (name, ...lines) =>
  basic(`${name}_section`, "Column", {children: lines.map((_, index) => `${name}_line_${index}`)});
const sectionLines = (name, lines) => lines.map((line, index) => text(`${name}_line_${index}`, line));

const SECTIONS = {
  queue: ["Case 1042: annual review", "Case 1043: address change", "Case 1044: missing signature"],
  record: ["Case 1042", "Annual review of the supplier file. Owner: intake team. Due on 2026-11-14."],
  evidence: ["certificate.pdf", "contract.pdf", "Both documents are on file."],
};

const sections = (lines = SECTIONS) => [
  ...Object.keys(lines).map((name) => section(name, ...lines[name])),
  ...Object.entries(lines).flatMap(([name, list]) => sectionLines(name, list)),
];

const BASE = {
  columns: COLUMNS,
  activateOn: at("/context/case/value"),
  listColumn: "queue",
  children: ["queue_section", "record_section", "evidence_section"],
};

const data = (value = "") => ({context: {case: {value}}});

const parameters = (extra = {}, lines = SECTIONS) => ({children: sections(lines), data: data(), ...extra});

const visiblePanels = (surface) =>
  deepElements(surface)
    .filter((element) => element.matches("section[role='tabpanel']") && !element.hidden)
    .map((panel) => panel.getAttribute("data-a2ui-tabpanel"));

const panelsOf = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  const split = await find(surface, "[data-mode]");
  return {surface, split};
};

/** Wide: every column on one row. The expanded one keeps the larger share. */
export const Wide = {
  args: BASE,
  parameters: parameters({width: 1200}),
  play: async ({canvasElement}) => {
    const {split} = await panelsOf(canvasElement);
    await expect(split).toHaveAttribute("data-mode", "wide");
    await expect(visiblePanels(canvasElement.querySelector("a2ui-surface"))).toEqual(["queue", "record", "evidence"]);
  },
};

/** Medium: two columns, the one the person is on and the expanded one. */
export const Medium = {
  args: BASE,
  parameters: parameters({width: 900}),
  play: async ({canvasElement}) => {
    const {split} = await panelsOf(canvasElement);
    await expect(split).toHaveAttribute("data-mode", "medium");
    await expect(visiblePanels(canvasElement.querySelector("a2ui-surface"))).toEqual(["queue", "record"]);
  },
};

/** The collapse column joins the row at medium width only when its tab is chosen. */
export const MediumEvidence = {
  args: BASE,
  parameters: parameters({width: 900}),
  play: async ({canvasElement}) => {
    const {split} = await panelsOf(canvasElement);
    await userEvent.click(await find(split, "button[data-a2ui-tab='evidence']"));
    await waitFor(() => expect(split).toHaveAttribute("data-active", "evidence"));
    await waitFor(() => expect(visiblePanels(canvasElement.querySelector("a2ui-surface"))).toEqual(["record", "evidence"]));
  },
};

/** Below the medium width the tab strip shows one column at a time, starting on the list. */
export const Tabs = {
  args: BASE,
  parameters: parameters({width: 360}),
  play: async ({canvasElement}) => {
    const {surface, split} = await panelsOf(canvasElement);
    await expect(split).toHaveAttribute("data-mode", "narrow");
    await expect(split).toHaveAttribute("data-active", "queue");
    await expect(textOf(surface)).toContain("Case 1043: address change");
    // A tab has the theme's line around it, not the browser's own button edge.
    await expect(getComputedStyle(await find(split, "button[data-a2ui-tab='evidence']")).borderTopStyle).toBe("solid");
    await userEvent.click(await find(split, "button[data-a2ui-tab='evidence']"));
    await waitFor(() => expect(split).toHaveAttribute("data-active", "evidence"));
    await expect(visiblePanels(surface)).toEqual(["evidence"]);
  },
};

/** A case is already picked, so the narrow view opens on the record. */
export const RecordPicked = {
  args: BASE,
  parameters: {...parameters({width: 360}), data: data("case-1042")},
  play: async ({canvasElement}) => {
    const {split} = await panelsOf(canvasElement);
    await expect(split).toHaveAttribute("data-active", "record");
  },
};

const ROW_COLUMNS = [
  column("queue", "Queue", {min: 240, row: 1}),
  column("record", "The case", {weight: 2, expanded: true, row: 1}),
  column("history", "History", {weight: 2, row: 2}),
  column("evidence", "Evidence", {min: 240, row: 2}),
  column("notes", "Notes", {min: 200, row: 2}),
];

const ROW_SECTIONS = {
  ...SECTIONS,
  history: ["2026-11-02: opened by the intake team", "2026-11-05: the supplier sent a new certificate"],
  notes: ["The second reviewer is away until Monday."],
};

const ROWS = {
  ...BASE,
  columns: ROW_COLUMNS,
  children: ROW_COLUMNS.flatMap(({childIds}) => childIds),
};

const topOf = async (split, name) =>
  Math.round((await find(split, `[data-a2ui-tabpanel='${name}']`)).getBoundingClientRect().top);

/** Two rows: each is divided by its own columns, so a row of three sits under a row of two. */
export const TwoRows = {
  args: ROWS,
  parameters: parameters({width: 1200}, ROW_SECTIONS),
  play: async ({canvasElement}) => {
    const {surface, split} = await panelsOf(canvasElement);
    await expect(visiblePanels(surface)).toEqual(["queue", "record", "history", "evidence", "notes"]);
    const [queue, record, history, notes] = await Promise.all(
      ["queue", "record", "history", "notes"].map((name) => topOf(split, name)),
    );
    await expect(record).toBe(queue);
    await expect(history).toBeGreaterThan(record);
    await expect(notes).toBe(history);
  },
};

/** A row may be one column over the full width, when there are two rows. */
export const RowOfOne = {
  args: {
    ...BASE,
    columns: [
      column("queue", "Queue", {min: 240, row: 1}),
      column("record", "The case", {weight: 2, expanded: true, row: 1}),
      column("evidence", "Evidence", {row: 2}),
    ],
  },
  parameters: parameters({width: 1200}),
};

/** Medium: the active column and the expanded one, stacked when they are in different rows. */
export const TwoRowsMedium = {
  args: ROWS,
  parameters: parameters({width: 900}, ROW_SECTIONS),
  play: async ({canvasElement}) => {
    const {surface, split} = await panelsOf(canvasElement);
    await userEvent.click(await find(split, "button[data-a2ui-tab='history']"));
    await waitFor(() => expect(visiblePanels(surface)).toEqual(["record", "history"]));
    await expect(await topOf(split, "history")).toBeGreaterThan(await topOf(split, "record"));
  },
};

/** Narrow: one tab strip over both rows, in the order the columns are declared. */
export const TwoRowsNarrow = {
  args: ROWS,
  parameters: parameters({width: 360}, ROW_SECTIONS),
  play: async ({canvasElement}) => {
    const {surface, split} = await panelsOf(canvasElement);
    const tabs = deepElements(surface).filter((element) => element.matches("button[role='tab']"));
    await expect(tabs.map((tab) => tab.getAttribute("data-a2ui-tab"))).toEqual([
      "queue",
      "record",
      "history",
      "evidence",
      "notes",
    ]);
    await userEvent.click(await find(split, "button[data-a2ui-tab='notes']"));
    await waitFor(() => expect(visiblePanels(surface)).toEqual(["notes"]));
    await expect(await find(split, "button[data-a2ui-tab='notes']")).toHaveAttribute("aria-selected", "true");
  },
};

/** Empty and long content in both rows: a row is as tall as its tallest column. */
export const TwoRowsLongText = {
  args: {
    ...ROWS,
    columns: ROW_COLUMNS.map((each) =>
      each.name === "history" ? {...each, label: "Everything that happened to the case since it was opened"} : each,
    ),
  },
  parameters: parameters(
    {width: 1200},
    {
      ...ROW_SECTIONS,
      history: [
        "2026-11-02: opened by the intake team after the supplier sent a certificate that names a different legal entity from the one on the contract",
        "Averyveryverylongunbrokenreferencenumber-0000000000000001042-averyveryverylongunbrokenreferencenumber",
      ],
      evidence: ["No documents yet."],
      notes: ["No notes yet."],
    },
  ),
};

/** Five tabs with long labels on a narrow container: they wrap, and nothing is cut off. */
export const TwoRowsNarrowLongLabels = {
  args: {
    ...ROWS,
    columns: ROW_COLUMNS.map((each) => ({...each, label: `${each.label} of the supplier's annual review`})),
  },
  parameters: parameters({width: 360}, ROW_SECTIONS),
  play: async ({canvasElement}) => {
    const {surface, split} = await panelsOf(canvasElement);
    const right = split.getBoundingClientRect().right;
    for (const tab of deepElements(surface).filter((element) => element.matches("button[role='tab']"))) {
      await expect(tab.getBoundingClientRect().right).toBeLessThanOrEqual(right + 1);
    }
  },
};

/** A column with nothing in it yet says so, so the person is not left with a blank panel. */
export const EmptyRecord = {
  args: BASE,
  parameters: parameters(
    {width: 900},
    {
      ...SECTIONS,
      record: ["No case picked", "Pick a case from the queue to see it here."],
      evidence: ["No documents yet."],
    },
  ),
};

export const LongText = {
  args: {
    ...BASE,
    columns: [
      column("queue", "Everything still waiting on the second reviewer", {min: 240}),
      column("record", "The case as the requester first described it", {weight: 2, expanded: true}),
      column("evidence", "Evidence", {min: 240, collapse: true}),
    ],
  },
  parameters: parameters(
    {width: 900},
    {
      queue: [
        "Case 1042: the supplier's certificate names a different legal entity from the one on the contract",
        "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
      ],
      record: [
        "Case 1042 with a title that keeps going well past the width of the column it sits in",
        "The review stopped until a person confirmed that both documents belong to the same group, and nobody has yet answered the request that was sent to the supplier on the first day of the month.",
      ],
      evidence: ["certificate-for-the-second-legal-entity-with-a-very-long-file-name-version-3-final.pdf"],
    },
  ),
};

export const Narrow = {
  args: LongText.args,
  parameters: {...LongText.parameters, width: 360},
};

// The choices of an export under a list, and its button: more than a narrow column is wide. A column may break any word,
// so a line of them always fits, by breaking the words of the button. It goes on in another line, with its words whole.
const EXPORT = ["When", "Resource", "Action", "Kind", "Record"];
const exportRow = [
  basic("export_controls", "Row", {children: [...EXPORT.map((_, index) => `export_${index}`), "export_button"]}),
  ...EXPORT.map((label, index) => basic(`export_${index}`, "CheckBox", {label, value: true})),
  basic("export_button", "Button", {child: "export_text", action: {event: {name: "export"}}}),
  text("export_text", "Export CSV"),
];
const LONG = "Averyveryverylongunbrokenreferencenumber-0000000000000001042";
export const RowOfButtons = {
  args: {...BASE, columns: COLUMNS.map((each) => (each.name === "queue" ? {...each, weight: 12} : each))},
  parameters: {
    width: 390,
    data: data(),
    children: [...sections({...SECTIONS, queue: []}), ...exportRow].map((each) =>
      each.id === "queue_section" ? {...each, children: ["export_controls"]} : each,
    ),
  },
  play: async ({canvasElement}) => {
    const {surface} = await panelsOf(canvasElement);
    const frame = canvasElement.firstElementChild;
    await waitFor(() => expect(linesOf(surface, "Export CSV")).toBe(1));
    for (const label of EXPORT) await expect(linesOf(surface, label)).toBe(1);
    const row = rowOf(surface, "export_controls");
    await expect(getComputedStyle(row).flexWrap).toBe("wrap");
    await expect(row.scrollWidth).toBeLessThanOrEqual(row.clientWidth + 1);

    // One line again where there is room for one.
    frame.style.width = "1800px";
    await waitFor(() => expect(getComputedStyle(row).flexWrap).toBe("nowrap"));
    frame.style.width = "390px";
    await waitFor(() => expect(getComputedStyle(row).flexWrap).toBe("wrap"));
  },
};

/** A word that is longer than its line is broken, and the button beside it is not. */
export const RowWithALongWord = {
  args: BASE,
  parameters: {
    width: 360,
    data: data(),
    children: [
      ...sections({...SECTIONS, queue: []}).map((each) => (each.id === "queue_section" ? {...each, children: ["long_row"]} : each)),
      basic("long_row", "Row", {children: ["long_text", "long_button"]}),
      text("long_text", LONG),
      basic("long_button", "Button", {child: "long_button_text", action: {event: {name: "open"}}}),
      text("long_button_text", "Open it"),
    ],
  },
  play: async ({canvasElement}) => {
    const {surface} = await panelsOf(canvasElement);
    await waitFor(() => expect(linesOf(surface, LONG)).toBeGreaterThan(1));
    await waitFor(() => expect(linesOf(surface, "Open it")).toBe(1));
    const row = rowOf(surface, "long_row");
    await waitFor(() => expect(row.scrollWidth).toBeLessThanOrEqual(row.clientWidth + 1));
  },
};
