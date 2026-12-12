import {expect, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/liveDiagram", ...componentMeta("liveDiagram")};

const SOURCE = `flowchart TD
  start([Received]) --> triage[Triage]
  triage --> review[Review]
  review --> approve{Approved?}
  approve -->|yes| finish([Closed])
  approve -->|no| triage
`;

const marker = (id, nodeId, nodeLabel, label, initials, status, statusLabel, tone, link = true) => ({
  id,
  nodeId,
  nodeLabel,
  label,
  initials,
  status,
  statusLabel,
  tone,
  ...(link ? {link: {surface: "case", recordId: id, label, href: `/cases/${id}`}} : {}),
});

const triage = [
  marker("case-1042", "triage", "Triage", "Case 1042", "C1", "waiting", "Waiting", "warning"),
  marker("case-1043", "triage", "Triage", "Case 1043", "C2", "active", "Active", "info"),
];
const review = [marker("case-1044", "review", "Review", "Case 1044", "C3", "executing", "Executing", "accent")];
const approve = [marker("case-1045", "approve", "Approved?", "Case 1045", "C4", "failed", "Failed", "danger")];
const finish = [marker("case-1046", "finish", "Closed", "Case 1046", "C5", "done", "Done", "success")];

const nodesOf = (markers) =>
  Object.entries(markers).map(([id, list]) => ({id, label: list[0].nodeLabel, count: list.length, markers: list}));

const MARKERS = {triage, review, approve, finish};

// https://github.com/lukegalea/ash_a2ui/issues/245
const LINKED_BADGES = {a11y: {test: "todo"}};

const BASE = {
  label: "Cases in flight",
  description: "Where every open case is right now.",
  source: SOURCE,
  markers: at("/diagram/flow/markers"),
  nodes: at("/diagram/flow/nodes"),
  error: at("/diagram/flow/error"),
};

const flow = (markers, error = "") => ({diagram: {flow: {error, markers, nodes: nodesOf(markers)}}});

// Mermaid draws asynchronously, then the badges are placed beside their nodes.
const badges = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  const diagram = await find(surface, ".diagram-frame");
  await waitFor(() => expect(diagram.querySelector("svg")).toBeTruthy(), {timeout: 8000});
  await waitFor(() => expect(diagram.querySelector(".diagram-markers .marker")).toBeTruthy(), {timeout: 8000});
  return diagram;
};

/** Every status and tone a badge can carry: waiting is dashed, executing pulses, failed is heavy, done is faded. */
export const Markers = {
  args: BASE,
  parameters: {...LINKED_BADGES, data: flow(MARKERS)},
  play: async ({canvasElement}) => {
    const diagram = await badges(canvasElement);
    await expect(diagram.querySelectorAll(".diagram-markers .marker").length).toBe(5);
    await expect(diagram.querySelector('[aria-label="Case 1042 — Triage (Waiting)"]')).toBeTruthy();
  },
};

/** A badge without a link is a plain label, not a control. */
export const NoLinks = {
  args: BASE,
  parameters: {
    data: flow({
      triage: [marker("case-1042", "triage", "Triage", "Case 1042", "C1", "active", "Active", "info", false)],
    }),
  },
  play: async ({canvasElement}) => {
    const diagram = await badges(canvasElement);
    await expect(diagram.querySelector("a.marker, button.marker")).toBeNull();
  },
};

export const NothingMarked = {
  args: BASE,
  parameters: {data: flow({})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = await find(surface, ".diagram-frame");
    await waitFor(() => expect(frame.querySelector("svg")).toBeTruthy(), {timeout: 8000});
    await expect(frame.querySelector(".diagram-markers .marker")).toBeNull();
  },
};

/** Many badges on one node sit in a group beside it, so no box is covered. */
export const CrowdedNode = {
  args: BASE,
  parameters: {
    ...LINKED_BADGES,
    data: flow({
      review: Array.from({length: 7}, (_, index) =>
        marker(`case-${1100 + index}`, "review", "Review", `Case ${1100 + index}`, `C${index + 1}`, "active", "Active", "info"),
      ),
    }),
  },
  play: async ({canvasElement}) => {
    const diagram = await badges(canvasElement);
    await expect(diagram.querySelectorAll(".diagram-markers .marker").length).toBe(7);
  },
};

/** The engine could not draw the source: the bound node list stands in, with its error message. */
export const Unavailable = {
  args: {...BASE, source: "flowchart TD\n  this is not a diagram ((("},
  parameters: {...LINKED_BADGES, data: flow(MARKERS, "The diagram could not be drawn. The cases are listed instead.")},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(textOf(surface)).toContain("Case 1042"), {timeout: 8000});
    await expect(textOf(surface)).toContain("The diagram could not be drawn.");
  },
};

export const LongText = {
  args: {
    ...BASE,
    label: "Cases waiting on the second reviewer, grouped by the step that holds them until the supplier answers",
    description:
      "A case leaves a step only when a person with the right grant moves it on. Averyveryverylongunbrokenreferencenumber-0000000000000001042.",
    source: `flowchart TD
  start([Received from the requester through the front desk]) --> triage[Triage by the intake team, then a check of the supplier certificate]
  triage --> finish([Closed after the second reviewer confirmed that both documents belong to the same group])
`,
  },
  parameters: {
    ...LINKED_BADGES,
    data: flow({
      triage: [
        marker(
          "case-1042",
          "triage",
          "Triage by the intake team",
          "Case 1042 with a name far longer than a badge can show",
          "C1",
          "waiting",
          "Waiting for the supplier to answer",
          "warning",
        ),
      ],
    }),
  },
  play: async ({canvasElement}) => {
    await badges(canvasElement);
  },
};

export const Narrow = {
  args: BASE,
  parameters: {...LINKED_BADGES, data: flow(MARKERS), width: 360},
  play: Markers.play,
};
