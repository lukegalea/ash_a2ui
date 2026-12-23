import {expect, userEvent, waitFor} from "storybook/test";

import {at, basic, componentMeta, drawn, find, textOf} from "../../support/surface.js";

const clear = {
  label: "Clear filters",
  action: {name: "query", context: {component: "cases", page: 1, query: at("/query")}},
};

// The state sits in the grid whose rows came back empty.
const GRID = {
  component: "dataGrid",
  label: "Cases",
  columns: [{label: "Case", path: "title"}],
  rows: at("/records"),
  rowId: "id",
  rowActions: [],
};

const meta = componentMeta("emptyState", {parameters: {wrap: [GRID], data: {records: []}}});

export default {title: "Catalog/emptyState", ...meta, args: {...meta.args, children: []}};

export const Plain = {args: {message: "No cases yet."}};

/** A declared empty state: a title, an icon and a hint. */
export const WithTitleAndIcon = {
  args: {
    title: "Nothing to review",
    message: "New cases appear here as soon as they are filed.",
    icon: "inbox",
  },
};

/** Words and icon bound to the query state, as the encoder sends them. */
export const Bound = {
  args: {title: at("/query/emptyState/title"), message: at("/query/emptyState/message"), icon: at("/query/emptyState/icon")},
  parameters: {
    data: {
      query: {emptyState: {title: "No archived cases", message: "Closed cases move here after 90 days.", icon: "archive"}},
    },
  },
};

/** The search found nothing: Clear filters empties the query state and sends the query at page 1. */
export const NoMatches = {
  args: {
    title: "No matching cases",
    message: "Try a different search or remove a filter.",
    icon: "search",
    clearAction: clear,
    clearVisible: at("/query/emptyState/clear"),
  },
  parameters: {
    data: {query: {page: 3, search: "overdue", filters: {status: "open"}, emptyState: {clear: true}}},
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, "button"));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    const [call] = args.onAction.mock.calls[0];
    expect(call.name).toBe("query");
    expect(call.context.query.search).toBe("");
    expect(call.context.query.filters.status).toBe("");
  },
};

/** No search or filter is active, so there is nothing to clear and the button stays away. */
export const ClearHidden = {
  args: {...NoMatches.args},
  parameters: {data: {query: {search: "", filters: {}, emptyState: {clear: false}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect(textOf(surface)).not.toContain("Clear filters");
  },
};

/** A child button offers the next step. */
export const WithAction = {
  args: {
    title: "No appointments",
    message: "Nobody has booked a visit for this week.",
    icon: "inbox",
    children: ["book"],
  },
  parameters: {
    children: [
      basic("book", "Button", {
        child: "book_text",
        variant: "primary",
        action: {
          functionCall: {
            "@call": "ashAction",
            catalogId: "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1",
            args: {name: "start_create", context: {}, sourceComponentId: "book"},
          },
        },
      }),
      basic("book_text", "Text", {text: "Book a visit"}),
    ],
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await userEvent.click(await find(surface, "button"));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledWith({name: "start_create", context: {}}));
  },
};

/** 3.79: the rows could not be read. The words, the icon and the buttons for no rows are not for that. */
export const Failed = {
  args: {
    ...NoMatches.args,
    title: "No matching cases",
    message: "This table could not be read, so none of its records are shown.",
    clearVisible: true,
    failed: at("/_read_failed"),
  },
  parameters: {data: {_read_failed: true, query: {search: "overdue", filters: {}, emptyState: {clear: true}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    expect((await find(surface, '[role="alert"]')).textContent).toContain("could not be read");
    expect(textOf(surface)).not.toContain("No matching cases");
    expect(textOf(surface)).not.toContain("Clear filters");
  },
};

export const LongText = {
  args: {
    title: "No reviews match the combination of filters that was chosen for this queue",
    message:
      "Nothing was found for the supplier, the period and the reviewer you picked, so widen one of them or look at " +
      "the archive. Averyveryverylongunbrokenreferencenumber-0000000000000001042.",
    icon: "search",
    clearAction: clear,
    clearVisible: true,
  },
  parameters: {data: {query: {search: "", filters: {}}}},
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};
