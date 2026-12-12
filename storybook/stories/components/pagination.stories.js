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

/** The first page of a known total: the numbered pages, Next on, Previous off. */
export const FirstPage = {
  parameters: {
    data: query({previousVisible: false, nextVisible: true, _range_text: "1–10 of 42"}),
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

/** One page of results and nothing to turn: the bar is not drawn. */
export const Hidden = {
  parameters: {
    data: query({totalCount: 4, hasMore: false, paginationVisible: false, previousVisible: false, nextVisible: false, _range_text: "1–4 of 4"}),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(textOf(surface)).not.toContain("Next");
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
