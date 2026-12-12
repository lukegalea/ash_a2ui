import {expect, userEvent, waitFor} from "storybook/test";

import {at, basic, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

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
