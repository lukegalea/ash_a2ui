// How a page uses its window (`page_flow`) and what its columns are for (`purpose`, `AshA2ui.Layout`). Each story has
// the page in a frame of the size of a window, which a page takes for its window as it would the browser's.

import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, basic, createSurface, deepElements, drawn, renderMessages, textOf} from "../../support/surface.js";

const range = (length, each) => Array.from({length}, (_, index) => each(index + 1));
const LONG = "The annex to the amended and restated agreement of the fourteenth of March, as it was read from a scan";

const ROWS = range(30, (n) => ({id: `case-${n}`, title: n === 2 ? LONG : `Case ${1000 + n}`, owner: n % 2 ? "Ana Whitfield" : "Bo Lindqvist"}));
const FACTS = range(14, (n) => ({id: `fact_${n}`, component: "fieldDisplay", label: `Fact ${n}`, value: n === 3 ? LONG : `Answer ${n}`}));
const MATRIX = {
  columns: ["Case", "Current", "Candidate"].map((text) => ({text, recorded: true})),
  rows: range(40, (n) => ({
    cells: [
      {text: `Check ${n}`, recorded: true},
      ...["Improved", "Degraded"].map((text) => ({text, recorded: true, mark: {mark: "admitted", label: "Admitted"}})),
    ],
  })),
};
const LOG = {
  status: "ok",
  live: true,
  readout: "Live: new lines appear here",
  notices: [],
  lines: range(60, (n) => ({
    at: new Date(Date.UTC(2026, 9, 17, 14, 3, n)).toISOString(),
    level: "info",
    levelText: "Info",
    source: "worker 2",
    text: `Read document ${n} of 60`,
  })),
};

const column = (name, label, more = {}) => ({
  id: `layout_${name}`,
  name,
  label,
  weight: 1,
  min: 240,
  expanded: false,
  collapse: false,
  childIds: [`${name}_section`],
  ...more,
});
const COLUMNS = [
  column("queue", "Queue"),
  column("record", "The case", {weight: 2, expanded: true}),
  column("output", "Output"),
];
const SECTIONS = {
  queue: [
    {
      id: "queue_section",
      component: "dataGrid",
      rows: at("/records"),
      rowId: "id",
      label: "Cases",
      columns: [
        {label: "Case", path: "title"},
        {label: "Owner", path: "owner"},
      ],
      rowActions: [],
      children: [],
    },
  ],
  record: [
    basic("record_section", "Column", {children: ["results", ...FACTS.map(({id}) => id)]}),
    {id: "results", component: "matrixGrid", label: "Results", matrix: at("/_matrix"), beside: ["mark"], strings: {unknown: "Not known"}},
    ...FACTS,
  ],
  output: [{id: "output_section", component: "logTail", label: "Output", log: at("/log_tail/output"), limit: 500, follow: true}],
};
const DATA = {records: ROWS, _matrix: MATRIX, log_tail: {output: LOG}};

const split = (flow, columns = COLUMNS) => ({
  id: "split",
  component: "splitView",
  ...(flow ? {flow} : {}),
  columns,
  listColumn: "queue",
  children: columns.flatMap(({childIds}) => childIds),
});
const page = (flow, children, components, data = DATA) =>
  createSurface([{id: "root", component: "entityPage", title: "Cases to decide", ...(flow ? {flow} : {}), children}, ...components], data);
const columns = (flow, {own = COLUMNS, above = [], sections = SECTIONS, data = DATA} = {}) =>
  page(flow, [...above.map(({id}) => id), "split"], [...above, split(flow, own), ...own.flatMap(({name}) => sections[name])], data);

/** A surface in a window of `size`, or in the browser's own. */
const inWindow = (messages, size, {style = {}} = {}) => ({onAction}) => {
  const host = renderMessages(messages, {onAction});
  if (!size) return host;
  const frame = document.createElement("div");
  frame.id = "window";
  const [width, height] = size;
  Object.assign(frame.style, {width: `${width}px`, height: `${height}px`, overflow: "auto", padding: "16px", boxSizing: "border-box", outline: "1px dashed #94a3b8"});
  for (const [name, value] of Object.entries(style)) frame.style.setProperty(name, value);
  frame.tabIndex = 0;
  frame.append(host);
  return frame;
};

const meta = {
  title: "Surfaces/Page shape",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  play: ({canvasElement}) => drawn(canvasElement),
};
export default meta;

const DESK = [1440, 900];
const PHONE = [390, 844];
// What a browser's zoom of 200 % leaves of the first.
const ZOOMED = [720, 450];

const all = (root, selector) => deepElements(root).filter((element) => element.matches(selector));
const one = (root, selector) => all(root, selector)[0];
const frameOf = (canvasElement) => canvasElement.querySelector("#window");
const pageOf = (surface) => one(surface, "ash-admin-entity-page");
const panes = (surface) => all(surface, "section[data-a2ui-tabpanel]").filter((element) => !element.hidden);
/** What has a scrollbar of its own from top to bottom. */
const scrollers = (surface) =>
  deepElements(surface).filter(
    (element) =>
      /^(auto|scroll)$/.test(getComputedStyle(element).overflowY) && element.clientHeight > 0 && element.scrollHeight > element.clientHeight + 1,
  );
const scrolls = (element) => element.scrollHeight > element.clientHeight + 1;
const settled = (check) => waitFor(check, {timeout: 3000});

const scrollsAsAPage = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const frame = frameOf(canvasElement);
  await settled(() => expect(scrolls(frame)).toBe(true));
  expect(scrollers(surface)).toEqual([]);
  expect(pageOf(surface).hasAttribute("data-fit")).toBe(false);
  // Nothing but a frame of its own is wider than the page.
  expect(frame.scrollWidth).toBeLessThanOrEqual(frame.clientWidth + 1);
};

/** It scrolls. The table, the matrix and the log are as high as what they hold. */
export const Page = {render: inWindow(columns("page"), DESK), play: scrollsAsAPage};
export const PageNarrow = {render: inWindow(columns("page"), PHONE), play: scrollsAsAPage};

/** A theme's heights are for a page that does not say: here nothing has a scrollbar of its own all the same. */
export const PageOfATheme = {
  render: inWindow(columns("page"), DESK, {
    style: {"--ash-admin-grid-max-height": "12rem", "--ash-admin-matrix-height": "12rem", "--ash-admin-log-height": "12rem"},
  }),
  play: scrollsAsAPage,
};

/** Without a flow each component keeps its own height, as before there was one. */
export const NotSaid = {
  render: inWindow(columns(null), DESK),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await settled(() => expect(scrollers(surface).map(({className}) => className)).toEqual(["region", "lines"]));
    const own = pageOf(surface);
    expect([own.hasAttribute("data-flow"), own.hasAttribute("data-fit"), own.style.length]).toEqual([false, false, 0]);
    expect(panes(surface).map(({tabIndex}) => tabIndex)).toEqual([-1, -1, -1]);
  },
};

const fits = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  const frame = frameOf(canvasElement);
  await settled(() => expect(pageOf(surface).hasAttribute("data-fit")).toBe(true));
  // The page is as high as its window, to a pixel, and does not scroll.
  await settled(() => expect(scrolls(frame)).toBe(false));
  const room = frame.getBoundingClientRect().bottom - 16 - pageOf(surface).getBoundingClientRect().bottom;
  expect(Math.abs(room)).toBeLessThanOrEqual(1);
  return surface;
};

/** It fills the window, and each column scrolls by itself, to its last row. */
export const Fit = {
  render: inWindow(columns("fit"), DESK),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    expect(scrollers(surface)).toEqual(panes(surface));
    expect(panes(surface)).toHaveLength(3);
    const [queue, record] = panes(surface);
    queue.scrollTop = queue.scrollHeight;
    const last = all(queue, "tbody tr").at(-1);
    expect(textOf(last)).toContain("Case 1030");
    expect(last.getBoundingClientRect().bottom).toBeLessThanOrEqual(queue.getBoundingClientRect().bottom + 1);
    expect(record.scrollTop).toBe(0);
    // The keyboard reaches each column, and the line round it is not cut.
    queue.focus();
    await userEvent.tab();
    expect(panes(surface).every(({tabIndex}) => tabIndex === 0)).toBe(true);
    queue.scrollTop = 0;
  },
};

/** Below the width for three, two of them, under the tabs. */
export const FitTabs = {
  render: inWindow(columns("fit"), [900, 700]),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    expect(panes(surface)).toHaveLength(2);
    expect(scrollers(surface)).toEqual(panes(surface));
  },
};

/** Two rows share the height. */
export const FitTwoRows = {
  render: inWindow(
    columns("fit", {own: [{...COLUMNS[0], row: 1}, {...COLUMNS[1], row: 1}, {...COLUMNS[2], row: 2}]}),
    DESK,
  ),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    const [queue, , output] = panes(surface).map((element) => element.clientHeight);
    expect(Math.abs(queue - output)).toBeLessThanOrEqual(2);
    expect(scrollers(surface)).toEqual(panes(surface));
  },
};

/** A window that is too small to be divided scrolls as a page. */
export const FitNarrow = {render: inWindow(columns("fit"), PHONE), play: scrollsAsAPage};
/** So does one that a browser's zoom makes small. */
export const FitZoomed = {render: inWindow(columns("fit"), ZOOMED), play: scrollsAsAPage};

/** Without columns the body is what scrolls, under the title. */
export const FitWithoutColumns = {
  render: inWindow(page("fit", ["record_section"], SECTIONS.record), DESK),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    const body = one(surface, ".page-body");
    expect(scrollers(surface)).toEqual([body]);
    expect([body.tabIndex, body.getAttribute("role"), body.getAttribute("aria-label")]).toEqual([0, "region", "Cases to decide"]);
  },
};

/** What is over the columns leaves them too little: they keep a height that can be read, and the body scrolls to them. */
export const FitCrowded = {
  render: inWindow(columns("fit", {above: [basic("above", "Column", {children: FACTS.map(({id}) => id)})]}), DESK),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    const body = one(surface, ".page-body");
    expect(scrolls(body)).toBe(true);
    for (const pane of panes(surface)) expect(pane.clientHeight).toBeGreaterThan(300);
  },
};

/** Nothing to show yet: the page still fills the window, and nothing scrolls. */
export const FitEmpty = {
  render: inWindow(
    columns("fit", {
      sections: Object.fromEntries(COLUMNS.map(({name, label}) => [name, [basic(`${name}_section`, "Text", {text: `${label}: nothing yet`})]])),
    }),
    DESK,
  ),
  play: async ({canvasElement}) => {
    const surface = await fits(canvasElement);
    expect(scrollers(surface)).toEqual([]);
  },
};

/** In the browser's own window, under whatever it has over the page. */
export const FitBrowser = {
  render: inWindow(columns("fit"), null),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const root = document.scrollingElement;
    const own = pageOf(surface);
    const room = innerHeight - own.getBoundingClientRect().top - root.scrollTop;
    if (own.clientWidth >= 768 && room >= 480) {
      await settled(() => expect(own.hasAttribute("data-fit")).toBe(true));
      expect(own.getBoundingClientRect().bottom + root.scrollTop).toBeLessThanOrEqual(innerHeight);
    }
  },
};

const PURPOSES = [
  column("queue", "Queue", {purpose: "watch"}),
  column("record", "The case", {weight: 2, expanded: true, purpose: "evidence"}),
  column("output", "Output", {purpose: "act"}),
];
const SHORT = {
  queue: [basic("queue_section", "Text", {text: "12 cases wait. The oldest has waited for two days."})],
  record: [basic("record_section", "Column", {children: ["fact_1", "fact_2", "fact_3"]}), ...FACTS.slice(0, 3)],
  output: [basic("output_section", "Text", {text: "Accept the report, or send it back with a reason."})],
};
const look = (element) => {
  const {backgroundColor, padding, borderWidth, width, height} = getComputedStyle(element);
  return [backgroundColor, padding, borderWidth, width, height].join();
};

/** What a column is for changes nothing until a theme says how it looks. */
export const Purposes = {
  render: ({onAction}) => {
    const both = document.createElement("div");
    const parts = ({createSurface: {components, ...rest}, ...message}) => ({
      ...message,
      createSurface: {...rest, components: components.map((each) => (each.id === "root" ? {...each, headerVisible: false} : each))},
    });
    both.append(...[PURPOSES, COLUMNS].map((own) => renderMessages(columns(null, {own, sections: SHORT}).map(parts), {onAction})));
    return both;
  },
  play: async ({canvasElement}) => {
    const [said, not] = [...canvasElement.querySelectorAll("a2ui-surface")];
    await Promise.all([said, not].map((surface) => drawn(surface.parentElement)));
    expect(panes(said).map((element) => element.dataset.purpose)).toEqual(["watch", "evidence", "act"]);
    expect(panes(said).map(look)).toEqual(panes(not).map(look));
  },
};

/** The same with a ground and a line for each. */
export const PurposesOfATheme = {
  render: inWindow(columns(null, {own: PURPOSES, sections: SHORT}), [1200, 400], {
    style: {
      "--ash-admin-pane-act-ground": "light-dark(#ecfdf5, #022c22)",
      "--ash-admin-pane-act-padding": "1rem",
      "--ash-admin-pane-act-edge": "2px",
      "--ash-admin-pane-act-edge-color": "#059669",
      "--ash-admin-pane-evidence-padding": "1rem",
      "--ash-admin-pane-evidence-edge": "1px",
      "--ash-admin-pane-watch-ground": "light-dark(#f1f5f9, #1e293b)",
      "--ash-admin-pane-watch-padding": "1rem",
    },
  }),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(panes(surface).map((element) => getComputedStyle(element).borderTopWidth)).toEqual(["0px", "1px", "2px"]);
    expect(panes(surface).map((element) => getComputedStyle(element).paddingTop)).toEqual(["16px", "16px", "16px"]);
  },
};
