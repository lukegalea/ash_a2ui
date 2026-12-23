import {html} from "lit";
import {expect, fn, userEvent, waitFor} from "storybook/test";

import "../../../priv/js/ash_canvas_graph.js";

// `<ash-canvas-graph>` (`AshA2ui.Canvas`) is an element of its own, not a part of a catalog.
export default {title: "Canvas/ash-canvas-graph"};

const node = (id, kind, label) => ({id, kind, label, metadata: {}});
const contains = (from, to) => ({kind: "contains", from, to, name: null});
const relates = (from, to, name) => ({kind: "relationship", from, to, name});

const AREAS = {
  Billing: ["Invoice", "Payment", "Refund"],
  Stock: ["Part", "Shelf", "Delivery", "Supplier"],
  People: ["Member", "Team"],
};
const graph = (areas, relationships) => ({
  revision: "1",
  nodes: [
    node("app", "application", "Workshop"),
    ...Object.entries(areas).flatMap(([area, resources]) => [
      node(area, "domain", area),
      ...resources.map((resource) => node(`${area}.${resource}`, "resource", resource)),
    ]),
  ],
  edges: [
    ...Object.entries(areas).flatMap(([area, resources]) => [
      contains("app", area),
      ...resources.map((resource) => contains(area, `${area}.${resource}`)),
    ]),
    ...relationships,
  ],
});

const story = (value, {width = "100%", play} = {}) => ({
  args: {onSelect: fn()},
  render: ({onSelect}) => html`<div style="height: 640px; width: ${width}">
    <ash-canvas-graph .graph=${value} @ash-canvas:select=${({detail}) => onSelect(detail.ref)}></ash-canvas-graph>
  </div>`,
  play,
});

const element = (root) => root.querySelector("ash-canvas-graph");
async function drawn(root, count) {
  await waitFor(() => expect(element(root).cy?.nodes().length).toBe(count), {timeout: 10_000});
  return element(root).cy;
}

const SMALL = graph(AREAS, [
  relates("Billing.Payment", "Billing.Invoice", "invoice"),
  relates("Stock.Delivery", "Stock.Supplier", "supplier"),
  relates("People.Member", "People.Team", "team"),
  relates("Billing.Invoice", "People.Member", "approved_by"),
]);

export const Default = story(SMALL, {
  play: async ({canvasElement}) => {
    const cy = await drawn(canvasElement, 13);
    const y = (id) => cy.getElementById(id).position("y");
    await expect(y("app")).toBeLessThan(y("Billing"));
    await expect(y("Billing")).toBeLessThan(y("Billing.Invoice"));
    // The canvas reads a colour as the page does, whatever the theme writes it as (the stock one uses light-dark()).
    const probe = canvasElement.appendChild(document.createElement("span"));
    probe.style.color = "var(--ash-admin-text)";
    const [red, green, blue] = getComputedStyle(probe).color.match(/\d+/g);
    probe.remove();
    await expect(cy.getElementById("Stock.Part").style("color")).toBe(`rgba(${red},${green},${blue},1)`);
  },
});

/** By the mouse and by the keyboard. */
export const Choosing = story(SMALL, {
  play: async ({canvasElement, args}) => {
    const cy = await drawn(canvasElement, 13);
    const lit = (id) => cy.getElementById(id).hasClass("selected");
    cy.getElementById("Billing.Invoice").emit("tap");
    await expect(args.onSelect).toHaveBeenLastCalledWith("Billing.Invoice");
    await expect(lit("Billing.Invoice")).toBe(true);
    await expect(cy.getElementById("Stock.Shelf").hasClass("dimmed")).toBe(true);

    element(canvasElement).shadowRoot.querySelector("[role=application]").focus();
    await userEvent.keyboard("{ArrowLeft}{Enter}");
    await expect(args.onSelect).toHaveBeenLastCalledWith("Billing");
    await expect(lit("Billing")).toBe(true);
    await userEvent.keyboard("{Escape}");
    await expect(cy.elements(".selected, .dimmed").length).toBe(0);
  },
});

const MANY = Object.fromEntries(
  Array.from({length: 8}, (_, area) => [`Area ${area}`, Array.from({length: 7}, (_, index) => `Resource ${area}${index}`)]),
);

/** A level that is too wide for one row is wrapped. */
export const Large = story(graph(MANY, [relates("Area 0.Resource 00", "Area 7.Resource 76", "last")]), {
  play: async ({canvasElement}) => {
    const cy = await drawn(canvasElement, 65);
    const {x1, x2} = cy.elements().boundingBox();
    await expect(x2 - x1).toBeLessThan(1400);
  },
});

const LONG = "Reinforced stainless mounting bracket for the secondary fuel pump";
export const LongText = story(graph({[LONG]: [LONG, "x".repeat(80)]}, []), {
  play: ({canvasElement}) => drawn(canvasElement, 4),
});
export const Narrow = story(SMALL, {width: "360px", play: ({canvasElement}) => drawn(canvasElement, 13)});
export const Empty = story({revision: "0", nodes: [], edges: []}, {
  play: async ({canvasElement}) => {
    await waitFor(() => expect(element(canvasElement).shadowRoot.childElementCount).toBeGreaterThan(0));
    await expect(element(canvasElement).cy?.nodes().length ?? 0).toBe(0);
  },
});
