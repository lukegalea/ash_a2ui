import {expect, userEvent} from "storybook/test";

import {at, basic, componentMeta, drawn, find} from "../../support/surface.js";

// A form section sits in a panel that is open for create or edit.
const edit = [
  {component: "entityPage", title: "Case"},
  {component: "recordPanel", mode: "edit", title: "Edit case 1042", recordId: "case-1042"},
];

export default {title: "Catalog/formSection", ...componentMeta("formSection", {parameters: {wrap: edit}})};

const kinds = [
  {label: "Lease", value: "lease"},
  {label: "Appointment", value: "appointment"},
  {label: "Review", value: "review"},
];

/** The inputs of a form and the error text the encoder pairs with each. */
function inputs({kindLabel = "Kind", titleLabel = "Title", options = kinds} = {}) {
  return [
    {id: "form_input_title", component: "TextField", label: titleLabel, value: at("/form/title")},
    basic("form_error_title", "Text", {text: at("/errors/title"), variant: "caption"}),
    {id: "form_input_kind", component: "ChoicePicker", label: kindLabel, variant: "mutuallyExclusive", options, value: at("/form/kind")},
    basic("form_error_kind", "Text", {text: at("/errors/kind"), variant: "caption"}),
    {id: "form_input_due_on", component: "DateTimeInput", label: "Due on", enableDate: true, enableTime: false, value: at("/form/due_on")},
    basic("form_error_due_on", "Text", {text: at("/errors/due_on"), variant: "caption"}),
    {id: "form_input_notes", component: "TextField", label: "Notes", variant: "longText", value: at("/form/notes")},
    basic("form_error_notes", "Text", {text: at("/errors/notes"), variant: "caption"}),
    {id: "form_input_pinned", component: "CheckBox", label: "Pinned", value: at("/form/pinned")},
    basic("form_error_pinned", "Text", {text: at("/errors/pinned"), variant: "caption"}),
  ];
}

const fields = [
  "form_input_title",
  "form_error_title",
  "form_input_kind",
  "form_error_kind",
  "form_input_due_on",
  "form_error_due_on",
  "form_input_notes",
  "form_error_notes",
  "form_input_pinned",
  "form_error_pinned",
];

const filled = {
  title: "Annual review of the harbour lease",
  kind: ["review"],
  due_on: "2027-03-31",
  notes: "The owner asked for a call before the review.",
  pinned: true,
};

export const Empty = {
  args: {title: "Case details", children: fields},
  parameters: {children: inputs(), data: {form: {title: "", kind: [], due_on: "", notes: "", pinned: false}, errors: {}}},
};

export const Filled = {
  args: {title: "Case details", columns: 2, children: fields},
  parameters: {children: inputs(), data: {form: filled, errors: {}}},
};

/** Typing writes to the form's data model, so the input keeps what the person wrote. */
export const Typing = {
  args: Empty.args,
  parameters: Empty.parameters,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const input = await find(surface, "#form_input_title-input");
    await userEvent.type(input, "Lease review");
    await expect(input).toHaveValue("Lease review");
  },
};

/** The server refused the save: each message sits under its own input, and the values stay. */
export const Refused = {
  args: Filled.args,
  parameters: {
    children: inputs(),
    data: {
      form: {...filled, title: "A", due_on: "2020-01-01"},
      errors: {title: "must be at least 3 characters", due_on: "must be in the future"},
    },
  },
};

/** A section with no title is only a group of fields. */
export const Untitled = {
  args: {children: fields.slice(0, 4)},
  parameters: {children: inputs(), data: {form: filled, errors: {}}},
};

export const LongText = {
  args: {
    title: "Everything the reviewer needs to confirm before the case can move to the next stage of the review",
    columns: 2,
    children: fields,
  },
  parameters: {
    children: inputs({
      titleLabel: "The title the owner will see on the letter that is sent when the review is finished",
      kindLabel: "The kind of case, as the harbour authority's legal and property team names it",
      options: [
        {label: "Lease of a berth, a mooring or any other part of the harbour that is let for money", value: "lease"},
        {label: "Appointment", value: "appointment"},
      ],
    }),
    data: {
      form: {
        ...filled,
        title:
          "The supplier's certificate names a different legal entity from the one on the contract. " +
          "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
        kind: ["lease"],
      },
      errors: {notes: "The notes are longer than the letter can hold, so the last paragraph would be cut off."},
    },
  },
};

/** Two columns are asked for, and the section gives one when it is narrow. */
export const Narrow = {
  args: Filled.args,
  parameters: {...Filled.parameters, width: 360},
  play: async ({canvasElement}) => {
    const grid = await find(await drawn(canvasElement), ".fs-grid");
    await expect(getComputedStyle(grid).gridTemplateColumns.split(" ")).toHaveLength(1);
  },
};
