import {expect, userEvent} from "storybook/test";

import {at, componentMeta, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/filterPicker", ...componentMeta("filterPicker")};

const STATUSES = [
  {label: "All", value: ""},
  {label: "Open", value: "open"},
  {label: "Waiting", value: "waiting"},
  {label: "Closed", value: "closed"},
];

const FACETS = {open: 12, waiting: 4, closed: 31};

const query = (filters, extra = {}) => ({query: {filters, facets: {status: FACETS}, ...extra}});

/** One value: a select list. An empty-valued option stands for all. */
export const Single = {
  args: {
    label: "Status",
    options: STATUSES,
    value: at("/query/filters/status"),
    variant: "mutuallyExclusive",
    counts: at("/query/facets/status"),
  },
  parameters: {data: query({status: "waiting"})},
};

/** The binding is empty, so the list shows All. */
export const Unset = {
  args: Single.args,
  parameters: {data: query({})},
};

/** Several values, a count after each, and a line of help. */
export const Multiple = {
  args: {
    label: "Status",
    options: STATUSES.slice(1),
    value: at("/query/filters/status"),
    variant: "multipleSelection",
    counts: at("/query/facets/status"),
    hint: "Counts update every night.",
  },
  parameters: {data: query({status: ["open", "closed"]})},
};

/** A group heading selects or clears its leaves, and shows a dash when only some are chosen. */
export const Groups = {
  args: {
    label: "Review state",
    options: [
      {label: "Open", value: "open"},
      {label: "In progress", value: "progress", group: true},
      {label: "Waiting for the clinic", value: "waiting", parent: "progress"},
      {label: "Waiting for the patient", value: "patient", parent: "progress"},
      {label: "Closed", value: "closed"},
    ],
    value: at("/query/filters/state"),
    variant: "multipleSelection",
    counts: at("/query/facets/state"),
  },
  parameters: {
    data: {query: {filters: {state: ["waiting"]}, facets: {state: {open: 12, progress: 6, waiting: 4, patient: 2, closed: 31}}}},
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const group = await find(surface, "input.choice-group, label.choice-group input");
    await expect(group.indeterminate).toBe(true);
    await userEvent.click(group);
    await expect(surface.surface.dataModel.get("/query/filters/state")).toEqual(["waiting", "patient"]);
    await expect(group).toBeChecked();
    await userEvent.click(group);
    await expect(surface.surface.dataModel.get("/query/filters/state")).toEqual([]);
  },
};

/** The options come from the query state, after the static ones. */
export const DynamicOptions = {
  args: {
    label: "Clinic",
    options: [],
    dynamicOptions: at("/query/options/clinic"),
    value: at("/query/filters/clinic"),
    variant: "multipleSelection",
    counts: at("/query/facets/clinic"),
  },
  parameters: {
    data: {
      query: {
        filters: {clinic: ["Elm"]},
        facets: {clinic: {Elm: 2, Oak: 3, Pine: 1}},
        options: {clinic: [{label: "Elm", value: "Elm"}, {label: "Oak", value: "Oak"}, {label: "Pine", value: "Pine"}]},
      },
    },
  },
};

export const LongText = {
  args: {
    label: "The state of the review as the second reviewer last left it before the clinic replied",
    options: [
      {label: "Waiting for the clinic to confirm the appointment letter and the booking", value: "a"},
      {label: "Averyveryverylongunbrokenoptionname-0000000000000001042-0000000000000001043", value: "b"},
      {label: "Closed", value: "c"},
    ],
    value: at("/query/filters/state"),
    variant: "multipleSelection",
    counts: at("/query/facets/state"),
    hint: "A long line of help that explains how the counts are worked out, when they are refreshed and why.",
  },
  parameters: {data: {query: {filters: {state: ["b"]}, facets: {state: {a: 1204, b: 3, c: 1000000}}}}},
};

export const LongSelect = {
  args: {...LongText.args, variant: "mutuallyExclusive"},
  parameters: {data: {query: {filters: {state: "b"}, facets: {state: {a: 1204, b: 3, c: 1000000}}}}},
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};
