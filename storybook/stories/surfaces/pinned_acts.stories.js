// The acts of a page that stay in view (`pinned_acts`, `AshA2ui.PinnedActs`), in a page that is in a frame of the size
// of a window: they cover neither the last row of the page nor the control that has the focus.

import {expect, fn, waitFor} from "storybook/test";

import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

const range = (length, each) => Array.from({length}, (_, index) => each(index + 1));
const LONG = "The annex to the amended and restated agreement of the fourteenth of March, as it was read from a scan";
const NAMES = {approve: "Approve", send_back: "Send back"};

const run = (name, more = {}) => ({
  name,
  label: NAMES[name] ?? name,
  variant: "secondary",
  visible: `_pinned_act_${name}`,
  action: {label: name, action: "page_action", context: {action: name, place: "pinned_acts", recordId: at("/detail/invoice/id")}},
  ...more,
});
const BAR = {
  id: "pinned_acts",
  component: "pinnedActs",
  record: at("/detail/invoice"),
  chosen: at("/context/invoice/value"),
  label: "number",
  actions: [run("send_back", {tone: "danger"}), run("approve", {variant: "primary"})],
  strings: {
    name: "Acts",
    on: "Acts on %{record}",
    idle: "No act is offered on %{record}",
    unnamed: "Acts on the chosen record. Its name is not known.",
    none: "No invoice is chosen.",
    unread: "What is chosen could not be read.",
  },
};
const FACTS = range(30, (n) => ({id: `fact_${n}`, component: "fieldDisplay", label: `Fact ${n}`, value: n === 3 ? LONG : `Answer ${n}`}));
const NOTES = range(6, (n) => basic(`note_${n}`, "TextField", {label: `Note ${n}`, value: at(`/form/note_${n}`)}));
for (const note of NOTES) delete note["@catalogId"];
// Controls among the facts, and one after the last.
const BODY = FACTS.flatMap((fact, index) => (index % 6 === 5 ? [fact, NOTES[(index - 5) / 6]] : [fact])).concat(NOTES[5]);
const DATA = {
  context: {invoice: {value: "i7"}},
  detail: {invoice: {id: "i7", number: "INV-2041", _pinned_act_approve: true, _pinned_act_send_back: true}},
  form: {},
  page: {},
  ui: {edits: {}, selected: {}},
};

const surfaceOf = ({flow = "page", bar = BAR, after = [], data = DATA} = {}) =>
  createSurface(
    [
      {
        id: "root",
        component: "entityPage",
        title: "Invoice to approve",
        ...(flow ? {flow} : {}),
        pinned: "pinned_acts",
        children: [...BODY.map(({id}) => id), ...after.map(({id}) => id)],
      },
      ...BODY,
      ...after,
      bar,
    ],
    data,
  );

/** A surface in a window of `size`, or in the browser's own. */
const inWindow = (messages, size, style = {}) => ({onAction}) => {
  if (!size) return renderMessages(messages, {onAction});
  const [width, height] = size;
  const frame = document.createElement("div");
  frame.id = "window";
  Object.assign(frame.style, {width: `${width}px`, height: `${height}px`, overflow: "auto", padding: "0 16px", boxSizing: "border-box", outline: "1px dashed #94a3b8"});
  for (const [name, value] of Object.entries(style)) frame.style.setProperty(name, value);
  frame.tabIndex = 0;
  frame.append(renderMessages(messages, {onAction}));
  return frame;
};

export default {
  title: "Surfaces/Pinned acts",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};

const DESK = [1440, 900];
const PHONE = [390, 844];
// What a browser's zoom of 200 % leaves of each.
const DESK_ZOOMED = [720, 450];
const PHONE_ZOOMED = [195, 422];

const all = (root, selector) => deepElements(root).filter((element) => element.matches(selector));
const one = (root, selector) => all(root, selector)[0];
const box = (element) => element.getBoundingClientRect();
const frameOf = (canvasElement) => canvasElement.querySelector("#window");
const barOf = (surface) => one(surface, "ash-admin-pinned-acts");
const isPinned = async (surface) => {
  const bar = barOf(surface);
  await waitFor(() => expect(bar.hasAttribute("data-pinned")).toBe(true));
  return bar;
};

/** In view from the first row to the last, over neither the last row nor any control that gets the focus. */
const coversNothing = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const frame = frameOf(canvasElement);
  const bar = await isPinned(surface);
  const bottom = box(frame).bottom;
  for (const to of [0, 300, frame.scrollHeight]) {
    frame.scrollTop = to;
    await waitFor(() => expect(Math.abs(box(bar).bottom - bottom)).toBeLessThanOrEqual(1));
  }
  expect(box(one(surface, ".page-body")).bottom).toBeLessThanOrEqual(box(bar).top);
  expect(frame.scrollWidth).toBeLessThanOrEqual(frame.clientWidth + 1);

  const controls = all(surface, "input");
  expect(controls).toHaveLength(6);
  for (const control of controls) {
    // Under the bar, where the browser thinks that it is in view.
    frame.scrollTop = 0;
    frame.scrollTop = box(control).bottom - bottom + 4;
    const wasUnder = box(control).bottom > box(bar).top;
    control.focus({preventScroll: true});
    expect(box(control).bottom).toBeLessThanOrEqual(box(bar).top);
    expect(box(control).top).toBeGreaterThanOrEqual(box(frame).top);
    expect(wasUnder || frame.scrollTop === 0 || control === controls.at(-1)).toBe(true);
    control.blur();
  }
  // One that is in view stays where it is.
  frame.scrollTop = 0;
  const [first] = controls;
  frame.scrollTop = box(first).top - box(frame).top - 40;
  const before = frame.scrollTop;
  first.focus({preventScroll: true});
  expect(frame.scrollTop).toBe(before);
  first.blur();
  frame.scrollTop = 0;
};

export const Page = {render: inWindow(surfaceOf(), DESK), play: coversNothing};
export const PageNarrow = {render: inWindow(surfaceOf(), PHONE), play: coversNothing};
export const PageZoomed = {render: inWindow(surfaceOf(), DESK_ZOOMED), play: coversNothing};

/** A page that does not say how it uses its window has the bar all the same. */
export const FlowNotSaid = {render: inWindow(surfaceOf({flow: null}), DESK), play: coversNothing};

/** A phone at 200 %: the bar would take more than a third of it, so it is at the end of the page only. */
export const TooHighToPin = {
  render: inWindow(surfaceOf({bar: {...BAR, actions: [...BAR.actions, run("Ask the supplier for a credit note")]}, data: {...DATA, detail: {invoice: {...DATA.detail.invoice, number: LONG, "_pinned_act_Ask the supplier for a credit note": true}}}}), PHONE_ZOOMED),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = frameOf(canvasElement);
    const bar = barOf(surface);
    expect(bar.offsetHeight).toBeGreaterThan(frame.clientHeight / 3);
    expect(bar.hasAttribute("data-pinned")).toBe(false);
    expect(box(bar).top).toBeGreaterThan(box(frame).bottom);
    frame.scrollTop = frame.scrollHeight;
    expect(box(bar).bottom).toBeLessThanOrEqual(box(frame).bottom + 1);
  },
};

/** Nothing is chosen. */
export const NothingChosen = {
  render: inWindow(surfaceOf({data: {...DATA, context: {invoice: {value: ""}}, detail: {invoice: null}}}), DESK),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(textOf(await isPinned(surface))).toContain("No invoice is chosen.");
    expect(all(surface, "[data-a2ui-action]")).toEqual([]);
  },
};

/** In a page that fits its window the bar is under what scrolls. */
export const InAPageThatFits = {
  render: inWindow(surfaceOf({flow: "fit"}), DESK),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = frameOf(canvasElement);
    const bar = barOf(surface);
    await waitFor(() => expect(one(surface, "ash-admin-entity-page").hasAttribute("data-fit")).toBe(true));
    await waitFor(() => expect(frame.scrollHeight).toBeLessThanOrEqual(frame.clientHeight + 1));
    expect(box(one(surface, ".page-body")).bottom).toBeLessThanOrEqual(box(bar).top);
    expect(Math.abs(box(bar).bottom - box(frame).bottom)).toBeLessThanOrEqual(1);
  },
};

/** A page with changes that are not saved has two bars, one over the other. */
export const WithASaveBar = {
  render: inWindow(
    surfaceOf({
      after: [
        {
          id: "save_bar",
          component: "saveBar",
          saveLabel: "Save",
          discardLabel: "Discard",
          message: "Not saved yet",
          edits: at("/ui/edits"),
          record: at("/detail/invoice"),
          reviews: [],
          editReviews: false,
          action: {action: "save_changes", context: {}},
        },
      ],
      data: {...DATA, ui: {edits: {facts: {values: {number: "INV-2042"}}}, selected: {}}},
    }),
    DESK,
  ),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const bar = await isPinned(surface);
    const save = one(surface, "ash-admin-save-bar");
    await waitFor(() => expect(Math.abs(box(save).bottom - box(bar).top)).toBeLessThanOrEqual(1));
    const frame = frameOf(canvasElement);
    expect(box(bar).bottom).toBeLessThanOrEqual(box(frame).bottom + 1);
    // What has the focus is over both.
    const [, control] = all(surface, "input");
    frame.scrollTop = 0;
    frame.scrollTop = box(control).bottom - box(frame).bottom + 4;
    control.focus({preventScroll: true});
    expect(box(control).bottom).toBeLessThanOrEqual(box(save).top);
    control.blur();
    frame.scrollTop = 0;
  },
};

/** As a theme sets it. */
export const OfATheme = {
  render: inWindow(surfaceOf(), DESK, {
    "--ash-admin-pinned-ground": "#eef2ff",
    "--ash-admin-pinned-ink": "#1e1b4b",
    "--ash-admin-pinned-edge": "3px",
    "--ash-admin-pinned-edge-color": "#4338ca",
  }),
  play: async ({canvasElement}) => {
    const bar = one(await drawn(canvasElement), "[data-a2ui-pinned-acts]");
    const {backgroundColor, color, borderBlockStartWidth} = getComputedStyle(bar);
    expect([backgroundColor, color, borderBlockStartWidth]).toEqual(["rgb(238, 242, 255)", "rgb(30, 27, 75)", "3px"]);
  },
};

/** In the browser's own window, whose size it has. */
export const InTheBrowser = {
  render: inWindow(surfaceOf()),
  play: async ({canvasElement}) => {
    const bar = await isPinned(await drawn(canvasElement));
    expect(box(bar).bottom).toBeLessThanOrEqual(window.innerHeight + 1);
  },
};
