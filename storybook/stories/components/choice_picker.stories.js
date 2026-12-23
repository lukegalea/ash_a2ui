import {expect, userEvent} from "storybook/test";

import {at, componentMeta, deepElements, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/ChoicePicker", ...componentMeta("ChoicePicker")};

const form = (values, errors = {}) => ({form: values, errors});

const KINDS = [
  {label: "Annual review", value: "annual"},
  {label: "Follow-up visit", value: "follow_up"},
  {label: "Referral check", value: "referral"},
];

/** One value: a select list. */
export const Single = {
  args: {label: "Kind of case", options: KINDS, value: at("/form/kind"), variant: "mutuallyExclusive"},
  parameters: {data: form({kind: ["follow_up"]})},
};

export const NothingChosen = {
  args: {label: "Kind of case", options: KINDS, value: at("/form/kind"), variant: "mutuallyExclusive"},
  parameters: {data: form({kind: []})},
};

/** Several values: a check box for each option. */
export const Multiple = {
  args: {label: "Reviews to include", options: KINDS, value: at("/form/kinds"), variant: "multipleSelection"},
  parameters: {data: form({kinds: ["annual", "referral"]})},
};

export const Refused = {
  args: {label: "Reviews to include", options: KINDS, value: at("/form/kinds"), variant: "multipleSelection"},
  parameters: {data: form({kinds: []}, {kinds: "Pick at least one kind of review."})},
};

export const RefusedSelect = {
  args: {label: "Kind of case", options: KINDS, value: at("/form/kind"), variant: "mutuallyExclusive"},
  parameters: {data: form({kind: []}, {kind: "Pick a kind of case."})},
};

export const LongText = {
  args: {
    label: "The kinds of review that the second reviewer is allowed to close without asking the first reviewer",
    options: [
      {label: "Annual review of the appointment letter and the booking, including every attachment", value: "annual"},
      {label: "Averyveryverylongunbrokenoptionname-0000000000000001042-0000000000000001043", value: "long"},
      {label: "Follow-up visit", value: "follow_up"},
    ],
    value: at("/form/kinds"),
    variant: "multipleSelection",
  },
  parameters: {data: form({kinds: ["long"]})},
};

export const LongSelect = {
  args: {...LongText.args, variant: "mutuallyExclusive", value: at("/form/kind")},
  parameters: {data: form({kind: ["long"]})},
};

/** A person ticks and clears options: the boxes and the data model follow. */
export const Pick = {
  args: Multiple.args,
  parameters: {data: form({kinds: ["annual"]})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await find(surface, "input[type=checkbox]");
    const boxes = () => deepElements(surface).filter((el) => el.matches("input[type=checkbox]"));
    const [annual, followUp] = boxes();
    await expect(annual).toBeChecked();
    await userEvent.click(followUp);
    await expect(followUp).toBeChecked();
    await expect(surface.surface.dataModel.get("/form/kinds")).toEqual(["annual", "follow_up"]);
    await userEvent.click(annual);
    await expect(surface.surface.dataModel.get("/form/kinds")).toEqual(["follow_up"]);
  },
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};
