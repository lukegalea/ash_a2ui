import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, drawn, deepElements, find, textOf} from "../../support/surface.js";

const ASH = "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1";

const CASES = [
  {
    id: "case-1042",
    title: "Supplier certificate check",
    reviewer: "A. Reviewer",
    amount: 12400,
    opened_at: "2026-03-02T09:30:00Z",
    status: "overdue",
    _badge_status: "Overdue",
    _badge_tone_status: "danger",
    _badge_help_status: "The review date has passed.",
  },
  {
    id: "case-1043",
    title: "Annual policy review",
    reviewer: "B. Reviewer",
    amount: 830,
    opened_at: "2026-03-04T14:05:00Z",
    status: "open",
    _badge_status: "Open",
    _badge_tone_status: "info",
  },
  {
    id: "case-1044",
    title: "Contract renewal",
    reviewer: "C. Reviewer",
    amount: 56000,
    opened_at: "2026-03-09T08:00:00Z",
    status: "closed",
    _badge_status: "Closed",
    _badge_tone_status: "success",
  },
];

const COLUMNS = [
  {label: "Case", path: "title"},
  {label: "Opened", path: "opened_at", format: "datetime"},
  {label: "Amount", path: "amount", format: "number", align: "end"},
  {label: "Status", path: "status", badge: {path: "_badge_status", tonePath: "_badge_tone_status", helpPath: "_badge_help_status"}},
];

const rowEnvelope = (label, action, extra = {}) => ({
  label,
  action,
  context: {recordId: at("id"), component: "cases", ...extra},
});

const VIEW = rowEnvelope("View", "view_record");
const EDIT = rowEnvelope("Edit", "start_edit");
const DESTROY = {
  ...rowEnvelope("Delete", "invoke", {action: "destroy"}),
  destructive: true,
  confirmTitle: "Delete this case?",
  confirmBody: "This action cannot be undone.",
};

const BASE = {rows: at("/records"), rowId: "id", label: "Cases", columns: COLUMNS, rowActions: [], children: []};
const data = (records = CASES, query = {page: 1, sort: null}) => ({records, query});

const meta = componentMeta("dataGrid", {parameters: {data: data()}});
export default {title: "Catalog/dataGrid", ...meta, args: {...meta.args, ...BASE}};

/** Cells, a status pill, and row actions: the first two sit in the row, the rest in More actions. */
export const Plain = {
  args: {rowClick: VIEW, rowActions: [EDIT, VIEW, DESTROY], actionsLabel: "Actions"},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(textOf(surface)).toContain("Supplier certificate check");
    await find(surface, '[data-a2ui-action="start_edit"] button');
  },
};

/** A row action sends its envelope with the row's values filled in. */
export const RowAction = {
  args: {rowActions: [EDIT, VIEW]},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, '[data-a2ui-action="start_edit"] button'));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    expect(args.onAction.mock.calls[0][0]).toEqual({
      name: "start_edit",
      context: {recordId: "case-1042", component: "cases"},
    });
  },
};

/** The empty state child shows while the rows list is empty. */
export const Empty = {
  args: {children: ["empty"], heading: "Cases", description: "Everything filed this quarter"},
  parameters: {
    data: data([]),
    children: [{id: "empty", component: "emptyState", children: [], title: "No cases yet", message: "New cases appear here once filed.", icon: "inbox"}],
  },
};

/** Without an emptyState child the grid says so itself. */
export const EmptyPlain = {parameters: {data: data([])}};

/** Search found nothing: the empty state offers to clear it. */
export const NoMatches = {
  args: {children: ["empty"]},
  parameters: {
    data: {records: [], query: {page: 1, search: "overdue", filters: {status: "open"}, emptyState: {clear: true}}},
    children: [
      {
        id: "empty",
        component: "emptyState",
        children: [],
        title: "No matching cases",
        message: "Try a different search or remove a filter.",
        icon: "search",
        clearAction: {label: "Clear filters", action: {name: "query", context: {component: "cases", page: 1, query: at("/query")}}},
        clearVisible: at("/query/emptyState/clear"),
      },
    ],
  },
};

/** Sortable headers show the current sort and send the query envelope with the new one. */
export const Sortable = {
  args: {
    columns: COLUMNS.map((column) => (column.path === "status" ? column : {...column, sortable: true})),
    sort: {path: "/query/sort", action: {name: "query", context: {component: "cases", page: 1, query: at("/query")}}},
  },
  parameters: {data: data(CASES, {page: 1, sort: {field: "opened_at", dir: "desc"}})},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const header = await find(surface, '[data-a2ui-sort="title"]');
    await expect(header.closest("th")).toHaveAttribute("aria-sort", "none");
    await userEvent.click(header);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    const {name, context} = args.onAction.mock.calls[0][0];
    expect(name).toBe("query");
    expect(context.query.sort).toEqual({field: "title", dir: "asc"});
  },
};

/** A destructive row action asks first, and sends its envelope only once confirmed. */
export const ConfirmDelete = {
  args: {rowActions: [DESTROY]},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, '[data-a2ui-action="destroy"] button'));
    expect(args.onAction).not.toHaveBeenCalled();
    const dialog = await find(surface, "ash-admin-confirm-dialog");
    await waitFor(() => expect(textOf(dialog)).toContain("This action cannot be undone."));
    const confirm = deepElements(dialog).find((el) => el.matches("button") && textOf(el) === "Delete");
    await userEvent.click(confirm);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    expect(args.onAction.mock.calls[0][0].context).toEqual({action: "destroy", recordId: "case-1042", component: "cases"});
  },
};

/** A value the reader may not see: the server sends a word in its place and the reason as its description. */
export const Masked = {
  args: {
    columns: COLUMNS.map((column) =>
      column.path === "amount" ? {...column, masked: {path: "_masked/amount"}} : column,
    ),
  },
  parameters: {
    data: data(
      CASES.map((row, index) =>
        index === 1 ? row : {...row, amount: "Restricted", _masked: {amount: "You do not have access to this value."}},
      ),
    ),
  },
  play: async ({canvasElement}) => {
    const value = await find(await drawn(canvasElement), "[data-a2ui-masked]");
    await expect(value).toHaveAttribute("aria-description", "You do not have access to this value.");
  },
};

/** What a cell can carry beside its value: an icon, a tag, a second line, a count of more values and a detail. */
export const RichCells = {
  args: {
    columns: [
      {
        label: "Case",
        path: "title",
        mono: false,
        icon: {path: "_icon_title", labelPath: "_icon_label_title", tonePath: "_icon_tone_title"},
        subtitle: {path: "subtitle"},
        tag: {path: "_tag_title", tonePath: "_tag_tone_title"},
      },
      {
        label: "Sites",
        path: "site",
        more: {path: "site_count", textPath: "_more_text_site", valuesPath: "_more_values_site", labelPath: "_more_label_site"},
        moreNoun: "sites",
      },
      {label: "Due", path: "due", detail: {path: "_detail_due", datePath: "due_at"}},
      {label: "Id", path: "id", mono: true},
    ],
  },
  parameters: {
    data: data([
      {
        id: "case-1042",
        title: "Supplier certificate check",
        subtitle: "Filed by the procurement team",
        _icon_title: "alert",
        _icon_label_title: "Needs attention",
        _icon_tone_title: "danger",
        _tag_title: "Escalated",
        _tag_tone_title: "warning",
        site: "North depot",
        site_count: 3,
        _more_text_site: "+2 more",
        _more_values_site: ["North depot", "East depot", "West depot"],
        _more_label_site: "+2 more: show all 3 sites",
        due: "Late",
        _detail_due: "Due {date}",
        due_at: "2026-03-01T00:00:00Z",
      },
      {
        id: "case-1043",
        title: "Annual policy review",
        subtitle: "",
        _icon_title: "check",
        _icon_label_title: "Done",
        _icon_tone_title: "success",
        _tag_title: "",
        site: "East depot",
        site_count: 1,
        due: "On time",
        _detail_due: "",
      },
    ]),
  },
};

/** A heading and description make the grid one card; a pagination child sits in its footer. */
export const WithHeadingAndPager = {
  args: {
    heading: "Open cases",
    description: "Filed this quarter, oldest first",
    children: ["pager"],
  },
  parameters: {
    data: {...data(CASES, {page: 2, pageSize: 3, totalCount: 9, hasMore: true, paginationVisible: true, previousVisible: true, nextVisible: true, _range_text: "4–6 of 9"})},
    children: [
      {
        id: "pager",
        component: "pagination",
        page: at("/query/page"),
        pageSize: at("/query/pageSize"),
        total: at("/query/totalCount"),
        hasNext: at("/query/hasMore"),
        visible: at("/query/paginationVisible"),
        previousVisible: at("/query/previousVisible"),
        nextVisible: at("/query/nextVisible"),
        rangeText: at("/query/_range_text"),
        previousAction: {name: "query", context: {component: "cases", pageDelta: -1, query: at("/query")}},
        nextAction: {name: "query", context: {component: "cases", pageDelta: 1, query: at("/query")}},
      },
    ],
  },
};

/** Long labels and values, and one token with no break in it. */
export const LongText = {
  args: {
    columns: [
      {label: "Case", path: "title"},
      {label: "What the reviewer found when they compared the two versions", path: "finding"},
      {label: "Reference", path: "ref", mono: true},
    ],
    rowActions: [EDIT, VIEW],
  },
  parameters: {
    data: data([
      {
        id: "case-1",
        title: "Supplier check",
        finding:
          "The supplier's certificate names a different legal entity from the one on the contract, so the review " +
          "stopped until a person confirmed that both belong to the same group.",
        ref: "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
      },
    ]),
  },
};

export const Narrow = {
  args: {rowClick: VIEW, rowActions: [EDIT, VIEW, DESTROY]},
  parameters: {width: 360},
};
