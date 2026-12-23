// The checkbox on each row of a dataGrid with bulk actions (`bulkSelect`), in every layout.

import {expect, userEvent, waitFor} from "storybook/test";

import {at, componentMeta, deepElements, drawn, textOf} from "../../support/surface.js";

const REQUESTS = [
  {id: "r-1", title: "Two weeks in July", filed_at: "2026-03-02T09:30:00Z", days: 10, state: "waiting", _badge_state: "Waiting", _badge_tone_state: "info", _selected: false},
  {id: "r-2", title: "Study leave", filed_at: "2026-03-04T14:05:00Z", days: 5, state: "approved", _badge_state: "Approved", _badge_tone_state: "success", _selected: true},
  {id: "r-3", title: "Moving house", filed_at: "2026-03-09T08:00:00Z", days: 1, state: "waiting", _badge_state: "Waiting", _badge_tone_state: "info", _selected: false},
];
const COLUMNS = [
  {label: "Request", path: "title"},
  {label: "State", path: "state", badge: {path: "_badge_state", tonePath: "_badge_tone_state"}},
  {label: "Filed", path: "filed_at", format: "datetime"},
  {label: "Days", path: "days", format: "number", align: "end"},
];
const OPEN = {label: "Open", action: "view_record", context: {recordId: at("id"), component: "requests"}};
const APPROVE = {label: "Approve", action: "invoke", context: {recordId: at("id"), component: "requests", action: "approve"}};

const data = (records = REQUESTS) => ({records: structuredClone(records)});
const meta = componentMeta("dataGrid", {parameters: {data: data()}});
export default {
  title: "Catalog/dataGrid bulk selection",
  ...meta,
  args: {
    ...meta.args,
    rows: at("/records"),
    rowId: "id",
    label: "Requests",
    columns: COLUMNS,
    rowActions: [],
    children: [],
    bulkSelect: {path: "_selected", label: "Select"},
  },
};

const boxes = (surface) =>
  deepElements(surface).filter((element) => element.matches("input[data-a2ui-bulk-select]") && element.checkVisibility());
const records = (canvasElement) => canvasElement.firstElementChild.story.surface().dataModel.get("/records");
const ticked = (canvasElement) => records(canvasElement).filter((row) => row._selected).map((row) => row.id);

/** A tick is kept at the row, from the mouse and from the keyboard, and says of which row it is. */
export const Ticked = {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    const [first, second, third] = boxes(surface);
    await expect(boxes(surface).map((box) => box.getAttribute("aria-label"))).toEqual([
      "Select: Two weeks in July",
      "Select: Study leave",
      "Select: Moving house",
    ]);
    await expect(second).toBeChecked();
    await userEvent.click(first);
    third.focus();
    await userEvent.keyboard(" ");
    await waitFor(() => expect(ticked(canvasElement)).toEqual(["r-1", "r-2", "r-3"]));
    await userEvent.click(second);
    await waitFor(() => expect(ticked(canvasElement)).toEqual(["r-1", "r-3"]));
    await waitFor(() => expect(first.closest("tr")).toHaveClass("is-selected"));
    await expect(second.closest("tr")).not.toHaveClass("is-selected");
  },
};

/** Ticking a row is neither opening it nor one of its actions. */
export const RowsThatOpen = {
  args: {rowClick: OPEN, rowActions: [APPROVE, OPEN], actionsLabel: "Actions"},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    const [first] = boxes(surface);
    await userEvent.click(first);
    await userEvent.keyboard(" ");
    await userEvent.keyboard("{Enter}");
    await userEvent.click(first.closest("label"));
    await userEvent.click(first.closest("td"));
    await expect(args.onAction).not.toHaveBeenCalled();
    await waitFor(() => expect(ticked(canvasElement)).toEqual(["r-1", "r-2"]));
    await userEvent.click(deepElements(surface).find((element) => element.matches('th[scope="row"]')));
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
  },
};

/** The rows that the server writes come without a tick: none is left for a row that is gone. */
export const NextPage = {
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    const [stale] = boxes(surface);
    const next = {id: "r-4", title: "Parental leave", filed_at: "2026-03-10T08:00:00Z", days: 60, state: "waiting", _badge_state: "Waiting", _selected: false};
    canvasElement.firstElementChild.story.feed([
      {version: "1.0", updateDataModel: {surfaceId: "story", path: "/records", value: [next]}},
    ]);
    // The old rows are still drawn: a tick that comes now was for one of them, and is not given to the new one.
    const name = stale.getAttribute("aria-label");
    stale.click();
    await expect(name).toBe("Select: Two weeks in July");
    await waitFor(() => expect(boxes(surface)).toHaveLength(1));
    await expect(boxes(surface)[0]).not.toBeChecked();
    await expect(ticked(canvasElement)).toEqual([]);
  },
};

/** "Clear" writes the rows as they were first drawn: the ticks go although nothing else is new. */
export const Cleared = {
  parameters: {data: data(REQUESTS.map((row) => ({...row, _selected: false})))},
  play: async ({canvasElement, parameters}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    await userEvent.click(boxes(surface)[0]);
    await waitFor(() => expect(boxes(surface)[0].closest("tr")).toHaveClass("is-selected"));
    canvasElement.firstElementChild.story.feed([
      {version: "1.0", updateDataModel: {surfaceId: "story", path: "/records", value: parameters.data.records}},
    ]);
    await waitFor(() => expect(boxes(surface)[0]).not.toBeChecked());
    await expect(boxes(surface)[0].closest("tr")).not.toHaveClass("is-selected");
  },
};

export const Empty = {parameters: {data: data([])}};

/** A row whose name the reader may not see has the word for that as its name, and one without a name has none. */
export const Masked = {
  parameters: {
    data: data([
      {...REQUESTS[0], title: "Not shown to you", _masked_title: "Not shown to you"},
      {...REQUESTS[2], title: null},
    ]),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() =>
      expect(boxes(surface).map((box) => box.getAttribute("aria-label"))).toEqual(["Select: Not shown to you", "Select"]),
    );
  },
};

const LONG = data([
  {...REQUESTS[0], title: "Parental leave, to be taken in three parts over the year, with the second part joined to the summer closure of the workshop"},
  {...REQUESTS[1], title: "Averyveryverylongunbrokenreferencenumber-0000000000000001042"},
]);
export const LongText = {args: {rowActions: [APPROVE, OPEN], actionsLabel: "Actions"}, parameters: {data: LONG}};

export const Narrow = {
  args: {rowActions: [APPROVE, OPEN]},
  parameters: {width: 360},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    const label = boxes(surface)[0].closest("label");
    await expect(textOf(label)).toBe("Select");
    // Large enough for a thumb.
    await expect(label.getBoundingClientRect().height).toBeGreaterThanOrEqual(44);
    await userEvent.click(label);
    await waitFor(() => expect(ticked(canvasElement)).toEqual(["r-1", "r-2"]));
  },
};
export const LongTextNarrow = {args: {rowActions: [APPROVE, OPEN]}, parameters: {data: LONG, width: 360}};

export const Compact = {
  args: {layout: "compact", rowClick: OPEN, rowActions: [APPROVE, OPEN]},
  parameters: {width: 480},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    const name = deepElements(surface).find((element) => element.matches('th[scope="row"]'));
    await expect(name.getBoundingClientRect().width).toBeGreaterThan(120);
  },
};

const ticksIn = (layout) => ({
  args: {layout, rowClick: OPEN, rowActions: [APPROVE]},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await waitFor(() => expect(boxes(surface)).toHaveLength(3));
    await userEvent.click(boxes(surface)[2]);
    await waitFor(() => expect(ticked(canvasElement)).toEqual(["r-2", "r-3"]));
    await expect(args.onAction).not.toHaveBeenCalled();
  },
});
export const Rows = ticksIn("rows");
export const RowsNarrow = {...Rows, parameters: {width: 360}};
export const Cards = ticksIn("cards");
export const CardsNarrow = {...Cards, parameters: {width: 360}};
