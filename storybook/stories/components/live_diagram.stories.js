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
  // The first diagram of a run waits for Mermaid to load: some seconds, more beside other tests.
  await waitFor(() => expect(diagram.querySelector("svg")).toBeTruthy(), {timeout: 13_000});
  await waitFor(() => expect(diagram.querySelector(".diagram-markers .marker")).toBeTruthy(), {timeout: 8000});
  return diagram;
};

/** Every status and tone a badge can carry: waiting is dashed, executing has a ring, failed is heavy, done is an outline. */
export const Markers = {
  args: BASE,
  parameters: {data: flow(MARKERS)},
  play: async ({canvasElement}) => {
    const diagram = await badges(canvasElement);
    await expect(diagram.querySelectorAll(".diagram-markers .marker").length).toBe(5);
    await expect(diagram.querySelector('[aria-label="C1, Case 1042 — Triage (Waiting)"]')).toBeTruthy();
  },
};

/** The diagram is drawn in the theme's colours, and again when they change. */
export const Themed = {
  args: BASE,
  parameters: {data: flow(MARKERS)},
  play: async ({canvasElement}) => {
    const diagram = await badges(canvasElement);
    const colors = () => {
      const node = getComputedStyle(diagram.querySelector("g.node rect"));
      const label = getComputedStyle(diagram.querySelector("g.node .nodeLabel, g.node text"));
      const line = getComputedStyle(diagram.querySelector(".edgePaths path, path.flowchart-link"));
      return {node: node.fill, label: label.color, line: line.stroke};
    };
    const before = colors();
    await expect(contrast(before.label, before.node)).toBeGreaterThan(4.5);
    await expect(contrast(before.line, getComputedStyle(diagram).backgroundColor)).toBeGreaterThan(3);

    // A host theme is a set of tokens on the page.
    const root = document.documentElement;
    root.style.setProperty("--ash-admin-surface", "rgb(0, 40, 80)");
    root.style.setProperty("--ash-admin-text-muted", "rgb(250, 200, 0)");
    try {
      await waitFor(() => expect(colors().line).toBe("rgb(250, 200, 0)"), {timeout: 8000});
      // The badges did not go away meanwhile, and are on their nodes.
      await expect(diagram.querySelectorAll(".diagram-markers .marker").length).toBe(5);
    } finally {
      root.style.removeProperty("--ash-admin-surface");
      root.style.removeProperty("--ash-admin-text-muted");
    }
    await waitFor(() => expect(colors()).toEqual(before), {timeout: 8000});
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

const contrast = (one, other) => {
  const luminance = (color) => {
    const [red, green, blue] = color.match(/[\d.]+/g).map((value) => {
      const channel = Number(value) / 255;
      return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
  };
  const [light, dark] = [luminance(one), luminance(other)].sort((a, b) => b - a);
  return (light + 0.05) / (dark + 0.05);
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
  parameters: {data: flow(MARKERS, "The diagram could not be drawn. The cases are listed instead.")},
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
  parameters: {data: flow(MARKERS), width: 360},
  play: Markers.play,
};
