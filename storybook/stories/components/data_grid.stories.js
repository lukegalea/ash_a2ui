import {expect, userEvent, waitFor} from "storybook/test";

import {contrastOf} from "../../support/states.js";
import {at, basic, componentMeta, drawn, deepElements, find, textOf} from "../../support/surface.js";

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

/** The open menu: its items are told by the menu around them, and have no line of their own. */
export const MoreActions = {
  args: {rowActions: [EDIT, VIEW, {...EDIT, label: "Copy", action: "copy"}, DESTROY], actionsLabel: "Actions"},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const more = await find(surface, '[data-a2ui-reveal="actions"]');
    more.click();
    const item = await find(surface, '[role="menuitem"]');
    await expect(getComputedStyle(item).textDecorationLine).toBe("none");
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

const VISITED = [
  {id: "n1", title: "North depot", visited: "2 March 2026", places: ["Hall", "Yard"]},
  {id: "n2", title: "East depot", visited: null, places: [], _empty_visited: "Does not apply", _empty_places: "Closed"},
  {id: "n3", title: "South depot", visited: "", places: null},
  {id: "n4", title: "West depot", visited: "4 March 2026", places: ["Hall"], _empty_visited: "Does not apply"},
];
const doesNotApply = (layout, extra = {}) => ({
  args: {
    ...(layout ? {layout} : {}),
    columns: [
      {label: "Depot", path: "title"},
      {label: "Visited on", path: "visited", emptyReason: {path: "_empty_visited"}},
      {label: "Places", path: "places", emptyReason: {path: "_empty_places"}},
    ],
  },
  parameters: {data: data(VISITED), ...extra},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const seen = (selector) => deepElements(surface).filter((element) => element.matches(selector) && element.checkVisibility());
    const words = seen(".am-empty-text");
    expect(words.map(textOf)).toEqual(["Does not apply", "Closed"]);
    for (const element of words) expect(contrastOf(element)).toBeGreaterThanOrEqual(4.5);
    // What is missing keeps its dash, and a value that is there is what is drawn.
    expect(textOf(surface).split("—").length - 1).toBeGreaterThanOrEqual(2);
    expect(textOf(surface)).toContain("4 March 2026");
  },
});

/** 3.82: a value that does not apply says so, in a cell too, and one that is missing has a dash. */
export const DoesNotApply = doesNotApply();
export const DoesNotApplyRows = doesNotApply("rows");
export const DoesNotApplyCards = doesNotApply("cards");
export const DoesNotApplyNarrow = doesNotApply(undefined, {width: 360});

const LEFT_OUT = [
  {id: "h1", title: "North depot", visited: "2 March 2026", note: "Gate code changed"},
  {id: "h2", title: "East depot", visited: null, note: ""},
  {id: "h3", title: "South depot", visited: "", note: "Closed on Sundays", _empty_visited: "Does not apply"},
];
const leftOut = (layout, extra = {}) => ({
  args: {
    ...(layout ? {layout} : {}),
    columns: [
      {label: "Depot", path: "title"},
      {label: "Visited on", path: "visited", hideEmpty: true, emptyReason: {path: "_empty_visited"}},
      {label: "Note", path: "note", hideEmpty: true, emptyText: "No note"},
    ],
  },
  parameters: {data: data(LEFT_OUT), ...extra},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const seen = (selector) => deepElements(surface).filter((element) => element.matches(selector) && element.checkVisibility());
    const row = (id) => seen(`[data-a2ui-row-id="${id}"]`)[0];
    const captions = (id) => deepElements(row(id)).filter((element) => element.matches("dt")).map(textOf);
    // An empty value is left out, with its caption and its dash or its empty text.
    await expect(textOf(row("h2"))).not.toContain("No note");
    await expect(textOf(row("h2"))).not.toContain("—");
    if (layout) await expect(captions("h2")).toEqual([]);
    // A value that is there is drawn, and a reason for one that is not is still said.
    await expect(textOf(row("h1"))).toContain("Gate code changed");
    await expect(textOf(row("h3"))).toContain("Does not apply");
  },
});

/** 3.87: a value that is empty is left out, with its caption, where the column says `hideEmpty`. */
export const LeftOutWhereEmpty = leftOut();
export const LeftOutWhereEmptyRows = leftOut("rows");
export const LeftOutWhereEmptyCards = leftOut("cards");
export const LeftOutWhereEmptyNarrow = leftOut(undefined, {width: 360});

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
/** 3.102: a status with a detail line that takes its value from the row, as "1 of 2 approved" under it. */
export const DetailWithItsValue = {
  args: {
    columns: [
      {label: "Case", path: "title"},
      {
        label: "Status",
        path: "status",
        badge: {path: "_badge_status", tonePath: "_badge_tone_status"},
        detail: {path: "_detail_status", valuePath: "approvals"},
      },
    ],
  },
  parameters: {
    data: data([
      {...CASES[0], status: "open", _badge_status: "Circulating", _badge_tone_status: "info", _detail_status: "{value} approved", approvals: "1 of 2"},
      {...CASES[1], _detail_status: "{value} approved", approvals: ""},
      {...CASES[2], _detail_status: ""},
    ]),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const details = deepElements(surface).filter((each) => each.matches(".am-cell-detail") && each.checkVisibility());
    expect(details.map((each) => textOf(each).trim())).toEqual(["1 of 2 approved"]);
  },
};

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

const ADDRESS = "_receipt_amount/0/address";

/** A value with a receipt has a button beside it, on the rows that have its address. It does not open the row. */
export const Receipts = {
  args: {
    ...BASE,
    columns: COLUMNS.map((column) =>
      column.path === "amount"
        ? {
            ...column,
            receipt: {
              label: "Receipt for Amount",
              action: "context_select",
              context: {context: "receipt", value: at(ADDRESS), contexts: at("/context")},
            },
            receiptAddress: {path: ADDRESS},
          }
        : column,
    ),
    rowClick: VIEW,
  },
  parameters: {
    data: {
      records: CASES.map((row, index) => ({...row, _receipt_amount: index === 1 ? [] : [{address: `amount/${row.id}`}]})),
      context: {},
    },
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    // The table and the cards are both there, one of them drawn.
    const buttons = deepElements(surface).filter(
      (element) => element.matches("[data-a2ui-action='context_select'] button") && element.checkVisibility(),
    );
    await expect(buttons).toHaveLength(2);
    await userEvent.click(buttons[1]);
    await expect(args.onAction).toHaveBeenCalledTimes(1);
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "context_select",
      context: {context: "receipt", value: "amount/case-1044", contexts: {}},
    });
  },
};

const WIDE = ["Depot", "Reviewer", "Opened", "Expires", "Reference", "Contract", "Region", "Renewal"];

/** A table wider than its frame is a tab stop, so the arrow keys can scroll it; one that fits is none. */
export const WiderThanItsFrame = {
  args: {columns: [{label: "Case", path: "title"}, ...WIDE.map((label) => ({label, path: label.toLowerCase()}))]},
  parameters: {
    width: 800,
    data: data(
      CASES.map((row) => ({...row, ...Object.fromEntries(WIDE.map((label) => [label.toLowerCase(), `${label}_${row.id.replace("-", "_")}_01`]))})),
    ),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = await find(surface, ".grid-frame");
    await waitFor(() => expect(frame).toHaveAttribute("tabindex", "0"));
    await expect(frame).toHaveAccessibleName("Cases");
    frame.focus();
    await userEvent.keyboard("{ArrowRight}");
    surface.parentElement.style.width = "2400px";
    await waitFor(() => expect(frame).toHaveAttribute("tabindex", "-1"));
    surface.parentElement.style.width = "800px";
    await waitFor(() => expect(frame).toHaveAttribute("tabindex", "0"));
  },
};

/** The first column wraps. It does not push the others away. */
export const LongFirstColumn = {
  parameters: {
    width: 900,
    data: data([
      {...CASES[0], title: "Follow-up on the certificate that names another legal entity than the one on the contract, kept open until a person confirms the group"},
      {...CASES[1], title: "Averyveryverylongunbrokenreferencenumber-0000000000000001042-0000000000000001043"},
    ]),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const frame = await find(surface, ".grid-frame");
    await expect(frame.scrollWidth).toBeLessThanOrEqual(frame.clientWidth);
  },
};

const compactGrid = (width, extra = {}) => ({
  args: {layout: "compact", rowActions: [EDIT, VIEW], ...extra},
  parameters: {width, data: data(CASES.map((row) => ({...row, _receipt_amount: [{address: `amount/${row.id}`}]})))},
});

const receiptColumns = COLUMNS.map((column) =>
  column.path === "amount"
    ? {
        ...column,
        receipt: {label: "Receipt for Amount", action: "context_select", context: {context: "receipt", value: at(ADDRESS)}},
        receiptAddress: {path: ADDRESS},
      }
    : column,
);

/** In a narrow column, the trailing columns go before the first one is too short to read. */
export const Compact = {
  ...compactGrid(420, {columns: receiptColumns}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const cell = await find(surface, 'tbody [data-col="0"]');
    await waitFor(() => expect(cell.clientWidth).toBeGreaterThanOrEqual(150));
  },
};

/** A button in a cell does not make its row higher than the others. */
export const CompactWithReceipts = {
  ...compactGrid(700, {columns: receiptColumns}),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await find(surface, "[data-a2ui-action='context_select'] button");
    for (const row of deepElements(surface).filter((element) => element.matches("tbody tr")))
      await expect(row.getBoundingClientRect().height).toBeLessThanOrEqual(33);
  },
};

const VISITS = [
  {id: "v1", site: "North depot", town: "Opened 2019", code: "PDF", title: "Certificate", kind: "Signed", note: "", price: "12.00", text: "Signed by the supplier on 2 March."},
  {id: "v2", site: "North depot", town: "Opened 2019", code: "DOC", title: "Contract", kind: "Draft", note: "Waits for the second signature", price: "0.00", text: "Two clauses changed since the last version."},
  {id: "v3", site: "East depot", town: "", code: "PDF", title: "Inspection report that covers both halls and the yard between them", kind: "Signed", note: "", price: "140.00", text: "No findings."},
].map((row) => ({...row, _badge_kind: row.kind, _badge_tone_kind: row.kind === "Draft" ? "warning" : "success"}));

const badge = {path: "_badge_kind", tonePath: "_badge_tone_kind"};

/** `layout: "rows"`: no table. The code first, the values at the end, the rest behind the disclosure, under group heads. */
export const Rows = {
  args: {
    layout: "rows",
    groupIcon: "home",
    expandLabel: "Show what it says",
    columns: [
      {label: "Document", path: "title"},
      {label: "State", path: "kind", badge},
      {label: "Note", path: "note", emptyText: "No note yet"},
      {label: "Price", path: "price", placement: "trailing", align: "end"},
      {label: "What it says", path: "text", placement: "expand"},
      {label: "Type", path: "code", placement: "leading"},
      {label: "Site", path: "site", placement: "group"},
      {label: "Site, more", path: "town", placement: "groupSubtitle"},
    ],
    rowClick: VIEW,
    rowActions: [VIEW],
  },
  parameters: {data: data(VISITS)},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const all = (selector) => deepElements(surface).filter((element) => element.matches(selector));
    await expect(all("table")).toHaveLength(0);
    await expect(all(".row-group-title").map(textOf)).toEqual(["North depot", "East depot"]);
    await expect(all(".row-group-head svg")).toHaveLength(2);
    await expect(all(".list-row")).toHaveLength(3);
    await expect(textOf(all(".list-row")[0])).toContain("No note yet");
    await expect(textOf(all(".list-row")[0])).toContain("Price : 12.00");
    // Opening the rest of a row is not choosing the row.
    const [summary] = all("summary");
    await userEvent.click(summary);
    await expect(summary.parentElement.open).toBe(true);
    await expect(args.onAction).not.toHaveBeenCalled();
    await userEvent.click(all(".row-title")[0]);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
  },
};

/** `layout: "cards"`: one card per row at every width, headed by its title and badge. */
export const Cards = {
  args: {
    layout: "cards",
    expandLabel: "Cited evidence",
    columns: [
      {label: "Document", path: "title"},
      {label: "State", path: "kind", badge},
      {label: "Note", path: "note", emptyText: "No note yet"},
      {label: "Price", path: "price", sortable: true},
      {label: "What it says", path: "text", placement: "expand"},
    ],
    sort: {path: "/query/sort", action: {name: "query", context: {component: "cases", page: 1, query: at("/query")}}},
    rowActions: [EDIT, VIEW],
  },
  parameters: {data: data(VISITS, {page: 1, sort: {field: "price", dir: "asc"}})},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const all = (selector) => deepElements(surface).filter((element) => element.matches(selector));
    await expect(all("table")).toHaveLength(0);
    await expect(all(".card").every((card) => card.checkVisibility())).toBe(true);
    await expect(textOf(all(".card-head")[1])).toContain("Contract");
    await expect(all("dt").map(textOf)).not.toContain("Document");
    // There is no header to sort by.
    const [sort] = all(".sort-button");
    await expect(sort).toHaveAttribute("aria-pressed", "true");
    await userEvent.click(sort);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    await expect(args.onAction.mock.calls[0][0].context.query.sort).toEqual({field: "price", dir: "desc"});
  },
};

export const CardsNarrow = {...Cards, parameters: {...Cards.parameters, width: 360}, play: undefined};
export const RowsNarrow = {...Rows, parameters: {...Rows.parameters, width: 360}, play: undefined};

const FOOTER = {footerNote: at("/detail/case/versions"), footerLink: {href: "#history", label: "All versions"}};

/** A line and a link under the rows, in the table's card. */
export const WithFooter = {
  args: {heading: "Documents", ...FOOTER},
  parameters: {data: {...data(), detail: {case: {versions: "2 versions on file. Details shown come from the latest."}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const footer = await find(surface, ".grid-footer");
    await expect(textOf(footer)).toContain("2 versions on file");
    await expect(footer.querySelector("a")).toHaveAttribute("href", "#history");
  },
};

export const FooterWithoutHeading = {...WithFooter, args: FOOTER};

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

// A list beside the record it opens, as a split view lays a page out. The split view's column lets a long
// token break anywhere, which a table cell must not take as leave to split a word in its letters.
const CREDENTIALS = [
  ["cred-1", "Hale", "DEMO-RN-PROVENANCE", "Licence", "2027-12-14"],
  ["cred-2", "Ruiz", "DEMO-DT-0005", "Certification", "2028-12-13"],
  ["cred-3", "Larsson", "DEMO-OT-0003", "Certification", "2028-12-13"],
].map(([id, clinician, number, kind, expires]) => ({
  id,
  clinician,
  number,
  kind,
  expires_on: expires,
  registry_reference: null,
  status: "pending",
  _badge_status: "Pending",
  _badge_tone_status: "info",
}));

const SELECT = rowEnvelope("Select credential", "context_select");

const BESIDE_ITS_RECORD = [
  {
    component: "splitView",
    columns: [
      {id: "layout_list", name: "list", label: "Credentials", weight: 3, min: 0, childIds: ["subject"], expanded: true},
      {id: "layout_detail", name: "detail", label: "Credential detail", weight: 1, min: 240, childIds: ["chosen"]},
    ],
    listColumn: "list",
    activateOn: at("/context/credential/value"),
    children: ["subject", "chosen"],
  },
];

const besideItsRecord = (width) => ({
  args: {
    label: "Credentials",
    rowClick: VIEW,
    rowActions: [VIEW, SELECT, EDIT],
    actionsLabel: "Actions",
    columns: [
      {label: "Clinician", path: "clinician"},
      {label: "Status", path: "status", badge: {path: "_badge_status", tonePath: "_badge_tone_status"}},
      {label: "Number", path: "number"},
      {label: "Kind", path: "kind"},
      {label: "Expires", path: "expires_on", format: "datetime"},
      {label: "Registry reference", path: "registry_reference"},
    ],
  },
  parameters: {
    width,
    wrap: BESIDE_ITS_RECORD,
    children: [basic("chosen", "Text", {text: "Choose a credential to see it here."})],
    data: {...data(CREDENTIALS), context: {credential: {value: ""}}},
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const grid = await find(surface, "ash-admin-data-grid");
    const {checked, split} = splitWords(grid);
    await expect(checked).toBeGreaterThan(0);
    await expect(split).toEqual([]);
    // The buttons in a row stay on one line, and their column is no wider than they are.
    for (const buttons of deepElements(grid).filter((element) => element.matches(".grid-table .row-buttons"))) {
      const cell = buttons.closest("td");
      const tops = new Set([...buttons.querySelectorAll("button")].map((button) => Math.round(button.offsetTop)));
      await expect(tops.size).toBe(1);
      await expect(cell.getBoundingClientRect().width).toBeLessThanOrEqual(buttons.getBoundingClientRect().width + 32);
    }
  },
});

// Each word of the grid's shown cells drawn on more than one line, with the line count, and how many cells were looked
// at. A token breaks only between its parts.
function splitWords(grid) {
  const split = [];
  const cells = deepElements(grid).filter(
    (element) => element.matches("td, th[scope='row'], .card-field dd") && element.getClientRects().length > 0,
  );
  for (const cell of cells) {
    const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      for (const match of node.data.matchAll(/[^\s\-–—/]+/g)) {
        const range = document.createRange();
        range.setStart(node, match.index);
        range.setEnd(node, match.index + match[0].length);
        const rects = [...range.getClientRects()].filter((rect) => rect.width > 0);
        const lines = new Set(rects.map((rect) => Math.round(rect.top)));
        if (lines.size > 1) split.push(`${match[0]} (${lines.size} lines)`);
      }
    }
  }
  return {checked: cells.length, split};
}

/**
 * A list beside its record in a 1440 window, whose page is 1240 wide: each word stays whole, and the row's actions
 * leave the data its room.
 */
export const BesideItsRecord = besideItsRecord(1240);

/** The same list on a phone, where each row is a card. */
export const BesideItsRecordOnAPhone = besideItsRecord(390);
