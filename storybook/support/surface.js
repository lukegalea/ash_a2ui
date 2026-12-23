// Stories over the admin catalog. A story's args are one component's props; the rest of the surface is the least
// around it that the encoder would send.

import {expect, fn, waitFor} from "storybook/test";

import admin from "../../priv/a2ui/admin_v1/catalog.json";
import {mountSurface} from "./runtime.js";
import {problemsIn} from "./validate.js";

export const ADMIN = admin.$id;
export const BASIC = "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json";
export const ASH = "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1";

/** A binding to the surface's data model, as the encoder writes it. */
export const at = (path) => ({"@path": path});

/** A component of the basic catalog (Text, Button, Column, ...). */
export const basic = (id, component, props = {}) => ({id, component, "@catalogId": BASIC, ...props});

/** The action of a basic Button: an `ashAction` call, which the story's Actions panel logs. */
export const ashAction = (name, context = {}) => ({
  functionCall: {"@call": "ashAction", catalogId: ASH, args: {name, context, sourceComponentId: name}},
});

/** One `createSurface` message. `components` must hold a component with the id `root`. */
export function createSurface(components, dataModel = {}) {
  return [
    {
      version: "1.0",
      createSurface: {
        surfaceId: "story",
        catalogId: ADMIN,
        components,
        dataModel: {ui: {feedback: {kind: "", message: ""}, ...dataModel.ui}, ...omit(dataModel, "ui")},
      },
    },
  ];
}

const omit = (object, key) => Object.fromEntries(Object.entries(object).filter(([name]) => name !== key));

/** Draws `messages` through the shipped catalogs and throws on any the schemas refuse. */
export function renderMessages(messages, {onAction, width} = {}) {
  const problems = problemsIn(messages);
  if (problems.length > 0) throw new Error(`The catalog does not allow this payload:\n${problems.join("\n")}`);
  const host = document.createElement("div");
  if (width) host.style.width = `${width}px`;
  const mounted = mountSurface(host, messages, {onAction});
  host.story = mounted;
  return host;
}

const CONTROLS = {string: "text", number: "number", integer: "number", boolean: "boolean"};

// The controls and the API table, read from the catalog so they cannot drift from it.
function argTypes(schema) {
  // The input components put their own properties beside the shared `checks`, under allOf.
  const own = [schema, ...(schema.allOf ?? [])];
  const properties = Object.assign({}, ...own.map((part) => part.properties));
  const required = own.flatMap((part) => part.required ?? []);
  return Object.fromEntries(
    Object.entries(properties)
      .filter(([name]) => name !== "component")
      .map(([name, prop]) => [
        name,
        {
          description: prop.description,
          control: prop.enum ? {type: "select"} : {type: CONTROLS[prop.type] ?? "object"},
          ...(prop.enum ? {options: prop.enum} : {}),
          type: {name: prop.type ?? "other", value: prop.type, required: required.includes(name)},
          table: {category: "props"},
        },
      ]),
  );
}

/**
 * What the default export of a component's story file spreads. Storybook reads the title without running the file, so
 * it stays a literal there.
 *
 *     export default {title: "Catalog/fieldDisplay", ...componentMeta("fieldDisplay")};
 *     export const Text = {args: {label: "Title", value: "Annual review"}};
 *
 * A story adds the rest of its surface through `parameters`, which a meta may also set for all its stories:
 * - `data`: the data model the props bind to (`at("/detail/x")`);
 * - `children`: the other components, by id, that the props name;
 * - `wrap`: what the component sits in, outermost first. `"column"` (the default), `"page"`, `"panel"`, or a list of
 *   components, each without an id or children. A catalog may allow a component only in some parents;
 * - `width`: the width, in pixels, the surface gets. The narrow stories use 360.
 */
export function componentMeta(name, {parameters = {}, ...meta} = {}) {
  const schema = admin.components[name];
  if (!schema) throw new Error(`${name} is not in the admin catalog`);
  return {
    args: {onAction: fn()},
    argTypes: {onAction: {table: {disable: true}}, ...argTypes(schema)},
    parameters: {...parameters, docs: {description: {component: schema.description}, ...parameters.docs}},
    render: ({onAction, ...props}, {parameters}) =>
      renderMessages(componentMessages(name, props, parameters), {onAction, width: parameters.width}),
    // Every story also proves that the component drew: an unregistered element, or a second Lit, draws nothing.
    play: ({canvasElement}) => drawn(canvasElement),
    ...meta,
  };
}

const PAGE = {component: "entityPage", title: "Case"};
const WRAPS = {
  column: [{component: "Column", "@catalogId": BASIC}],
  page: [PAGE],
  panel: [PAGE, {component: "recordPanel", mode: "view", title: "Case 1042", recordId: "case-1042"}],
};

/** The messages for one component with `props`, inside the parents its story asks for. */
export function componentMessages(name, props, {wrap = "column", data = {}, children = []} = {}) {
  const parents = Array.isArray(wrap) ? wrap : WRAPS[wrap];
  const ids = [...parents, null].map((parent, index) => (index === 0 ? "root" : parent ? `parent_${index}` : "subject"));
  return createSurface(
    [
      ...parents.map((parent, index) => ({id: ids[index], children: [ids[index + 1]], ...parent})),
      {id: ids.at(-1), component: name, ...defined(props)},
      ...children,
    ],
    data,
  );
}

const defined = (props) => Object.fromEntries(Object.entries(props).filter(([, value]) => value !== undefined));

/**
 * Waits until the surface has drawn and settled, through every shadow root. Returns the surface element.
 *
 * Settled means nothing is waiting to update and two looks in a row find the same elements: a component inside another
 * renders a frame or more after its parent.
 */
export async function drawn(canvasElement) {
  const surface = canvasElement.querySelector("a2ui-surface");
  let before = -1;
  await waitFor(
    async () => {
      const elements = deepElements(surface);
      await Promise.all(elements.map((element) => element.updateComplete));
      // A page that the browser has not shown yet gets no frame, which the first story of a file can meet.
      await new Promise((resolve) => {
        requestAnimationFrame(resolve);
        setTimeout(resolve, 100);
      });
      const count = deepElements(surface).length;
      const same = count === before;
      before = count;
      expect(count, "the surface drew nothing").toBeGreaterThan(2);
      expect(same, "the surface is still drawing").toBe(true);
    },
    {timeout: 5000},
  );
  return surface;
}

/** The text a reader sees under `root`, through every shadow root, without the style sheets. */
export function textOf(root) {
  const skip = new Set(["STYLE", "SCRIPT"]);
  const read = (node) => {
    if (node.nodeType === Node.TEXT_NODE) return node.data;
    if (skip.has(node.nodeName)) return "";
    const own = node.nodeName === "SLOT" ? node.assignedNodes() : (node.shadowRoot ?? node).childNodes;
    return [...own].map(read).join(" ");
  };
  return read(root).replace(/\s+/g, " ").trim();
}

/** Every element under `root`, shadow roots included. */
export function deepElements(root) {
  const found = [];
  const visit = (node) => {
    for (const child of node.children ?? []) {
      found.push(child);
      visit(child);
    }
    if (node.shadowRoot) visit(node.shadowRoot);
  };
  visit(root);
  return found;
}

/** The first element under `root` (shadow roots included) that matches `selector`, waiting for it to appear. */
export async function find(root, selector) {
  let match;
  await waitFor(() => {
    match = deepElements(root).find((element) => element.matches(selector));
    expect(match, `no ${selector}`).toBeTruthy();
  });
  return match;
}

/** The lines that the words `value` are drawn in. */
export const linesOf = (surface, value) => {
  const words = deepElements(surface)
    .flatMap((element) => [...element.childNodes, ...(element.shadowRoot?.childNodes ?? [])])
    .find((node) => node.nodeType === Node.TEXT_NODE && node.data.trim() === value);
  if (!words) return 0;
  const range = document.createRange();
  range.selectNodeContents(words);
  return new Set([...range.getClientRects()].map((box) => Math.round(box.top))).size;
};
/** The basic Row of the component `id`. */
export const rowOf = (surface, id) =>
  deepElements(surface).find((element) => element.localName === "ash-a2ui-row" && element.context.componentModel.id === id);
