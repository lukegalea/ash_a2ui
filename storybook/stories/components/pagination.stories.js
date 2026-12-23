import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

const turn = (pageDelta) => ({
  name: "query",
  context: {component: "cases", pageDelta, query: at("/query")},
});

const BOUND = {
  page: at("/query/page"),
  pageSize: at("/query/pageSize"),
  total: at("/query/totalCount"),
  hasNext: at("/query/hasMore"),
  visible: at("/query/paginationVisible"),
  previousVisible: at("/query/previousVisible"),
  nextVisible: at("/query/nextVisible"),
  rangeText: at("/query/_range_text"),
  previousAction: turn(-1),
  nextAction: turn(1),
};

const query = (state) => ({
  query: {page: 1, pageSize: 10, totalCount: 42, hasMore: true, paginationVisible: true, ...state},
});

// A pager sits under the grid it turns.
const GRID = {
  component: "dataGrid",
  label: "Cases",
  columns: [{label: "Case", path: "title"}],
  rows: at("/records"),
  rowId: "id",
  rowActions: [],
};
const RECORDS = [
  {id: "case-1042", title: "Supplier certificate check"},
  {id: "case-1043", title: "Annual policy review"},
  {id: "case-1044", title: "Contract renewal"},
];

const meta = componentMeta("pagination", {parameters: {wrap: [GRID], data: {records: RECORDS}}});

export default {title: "Catalog/pagination", ...meta, args: {...meta.args, ...BOUND}};

// The grid's row for its pager, and the room it takes under the table.
const pagerRow = (surface) => find(surface, ".grid-pagination");
const roomOf = (row) => row.getBoundingClientRect().height + parseFloat(getComputedStyle(row).marginTop);
const firstRowTop = async (surface) => (await find(surface, '[data-a2ui-row-id="case-1042"]')).getBoundingClientRect().top;

const ONE_PAGE = {totalCount: 3, hasMore: false, paginationVisible: false, previousVisible: false, nextVisible: false, _range_text: "1–3 of 3"};
const MANY_PAGES = {totalCount: 42, hasMore: true, paginationVisible: true, previousVisible: false, nextVisible: true, _range_text: "1–10 of 42"};

/** A refresh writes the query state again, as a host does when the records change. */
const refreshQuery = (canvasElement, state) =>
  canvasElement.firstElementChild.story.feed([
    {version: "1.0", updateDataModel: {surfaceId: "story", path: "/query", value: {page: 1, pageSize: 10, ...state}}},
  ]);

/** The first page of a known total: the numbered pages, Next on, Previous off. Its row has the room it needs. */
export const FirstPage = {
  parameters: {
    data: query({previousVisible: false, nextVisible: true, _range_text: "1–10 of 42"}),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const row = await pagerRow(surface);
    await expect(row.getBoundingClientRect().height).toBeGreaterThan(0);
    await expect(parseFloat(getComputedStyle(row).marginTop)).toBeGreaterThan(0);
  },
};

/** Turning a page sends the query envelope with a pageDelta. */
export const Middle = {
  parameters: {
    data: query({page: 3, previousVisible: true, nextVisible: true, _range_text: "21–30 of 42"}),
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, '[data-a2ui-page="next"] button'));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    const [call] = args.onAction.mock.calls[0];
    expect(call.name).toBe("query");
    expect(call.context.pageDelta).toBe(1);
    expect(call.context.component).toBe("cases");
  },
};

/** A page chip jumps by its distance from the current page. */
export const JumpToPage = {
  parameters: {
    data: query({page: 2, totalCount: 90, previousVisible: true, nextVisible: true, _range_text: "11–20 of 90"}),
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, 'button[aria-label="Page 9"]'));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    expect(args.onAction.mock.calls[0][0].context.pageDelta).toBe(7);
  },
};

export const LastPage = {
  parameters: {
    data: query({page: 5, totalCount: 42, hasMore: false, previousVisible: true, nextVisible: false, _range_text: "41–42 of 42"}),
  },
};

/** The total is not known: only Previous and Next, with the range as the server words it. */
export const UnknownTotal = {
  parameters: {
    data: query({page: 2, totalCount: null, previousVisible: true, nextVisible: true, _range_text: "Showing 11–20"}),
  },
};

/** In the reader's language: the payload's words (`strings`, catalog 3.88) name the turns, the pages and the size. */
export const InFrench = {
  args: {
    pageSizeOptions: [10, 25, 50],
    pageSizeAction: {name: "query", context: {component: "cases", query: at("/query")}},
    strings: {previous: "Précédent", next: "Suivant", page: "Page %{page}", results: "Résultats", rowsPerPage: "Lignes par page"},
  },
  parameters: {
    data: query({page: 2, totalCount: 90, previousVisible: true, nextVisible: true, _range_text: "11–20 sur 90"}),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const pager = await find(surface, "nav.pager");
    await waitFor(() => expect(textOf(pager)).toContain("Suivant"));
    for (const english of ["Previous", "Next", "Rows per page"]) expect(textOf(pager)).not.toContain(english);
    expect(textOf(pager)).toContain("Précédent");
    expect(textOf(pager)).toContain("Lignes par page");
    expect(pager.getAttribute("aria-label")).toBe("Résultats");
    await find(surface, 'button[aria-label="Page 9"]');
  },
};

/** The reader may pick how many rows a page shows. */
export const PageSize = {
  args: {pageSizeOptions: [10, 25, 50], pageSizeAction: {name: "query", context: {component: "cases", query: at("/query")}}},
  parameters: {
    data: query({page: 1, totalCount: 120, previousVisible: false, nextVisible: true, _range_text: "1–10 of 120"}),
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const select = await find(surface, "select");
    await userEvent.selectOptions(select, "25");
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    const {context} = args.onAction.mock.calls[0][0];
    expect(context.query.pageSize).toBe(25);
    expect(context.query.page).toBe(1);
  },
};

/** One page of results and nothing to turn: the bar is not drawn, and its row leaves no space under the table. */
export const Hidden = {
  parameters: {
    data: query({totalCount: 4, hasMore: false, paginationVisible: false, previousVisible: false, nextVisible: false, _range_text: "1–4 of 4"}),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(textOf(surface)).not.toContain("Next");
    await waitFor(async () => expect(roomOf(await pagerRow(surface))).toBe(0));
  },
};

/** A refresh brings a second page: the pager comes back under the table, and the table does not move. */
export const RefreshAddsAPage = {
  parameters: {data: query(ONE_PAGE)},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const row = await pagerRow(surface);
    await waitFor(() => expect(roomOf(row)).toBe(0));
    const before = await firstRowTop(surface);

    refreshQuery(canvasElement, MANY_PAGES);
    await waitFor(() => expect(textOf(surface)).toContain("Next"));
    await waitFor(() => expect(row.getBoundingClientRect().height).toBeGreaterThan(0));
    await expect(parseFloat(getComputedStyle(row).marginTop)).toBeGreaterThan(0);
    await expect(await firstRowTop(surface)).toBe(before);
  },
};

/** A refresh leaves one page: the pager goes, and its row with it. */
export const RefreshLeavesOnePage = {
  parameters: {data: query(MANY_PAGES)},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const row = await pagerRow(surface);
    await waitFor(() => expect(row.getBoundingClientRect().height).toBeGreaterThan(0));
    const before = await firstRowTop(surface);

    refreshQuery(canvasElement, ONE_PAGE);
    await waitFor(() => expect(textOf(surface)).not.toContain("Next"));
    await waitFor(() => expect(roomOf(row)).toBe(0));
    await expect(await firstRowTop(surface)).toBe(before);
  },
};

/** The server words the range at length. */
export const LongText = {
  parameters: {
    data: query({
      page: 4,
      totalCount: 1234567,
      pageSize: 100,
      previousVisible: true,
      nextVisible: true,
      _range_text: "Showing cases 301 to 400 of 1,234,567 that match the open filters on the review queue",
    }),
  },
};

export const Narrow = {
  parameters: {
    ...PageSize.parameters,
    width: 360,
  },
  args: PageSize.args,
};
