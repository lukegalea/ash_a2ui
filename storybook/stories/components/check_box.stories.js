import {expect, userEvent} from "storybook/test";

import {at, componentMeta, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/CheckBox", ...componentMeta("CheckBox")};

const form = (values, errors = {}) => ({form: values, errors});

export const Unchecked = {
  args: {label: "Send me a reminder the day before", value: at("/form/reminder")},
  parameters: {data: form({reminder: false})},
};

export const Checked = {
  args: {label: "Send me a reminder the day before", value: at("/form/reminder")},
  parameters: {data: form({reminder: true})},
};

/** The server refused the form: its message sits under the box. */
export const Refused = {
  args: {label: "I have read the review terms", value: at("/form/accepted")},
  parameters: {data: form({accepted: false}, {accepted: "You must accept the terms to continue."})},
};

export const LongText = {
  args: {
    label:
      "I confirm that the second reviewer has compared the signed copy with the version filed on the case and found " +
      "no differences, and that any change since then has been recorded in the appointment notes. " +
      "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
    value: at("/form/confirmed"),
  },
  parameters: {data: form({confirmed: true})},
};

/** A person ticks the box: the box is checked and the value in the data model follows. */
export const Toggle = {
  args: {label: "Mark the review as urgent", value: at("/form/urgent")},
  parameters: {data: form({urgent: false})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const box = await find(surface, "input[type=checkbox]");
    await expect(box).not.toBeChecked();
    await userEvent.click(box);
    await expect(box).toBeChecked();
    await expect(surface.surface.dataModel.get("/form/urgent")).toBe(true);
    await userEvent.click(box);
    await expect(box).not.toBeChecked();
  },
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};

/** 3.101: a boolean drawn as a switch, with a line of help beside it. */
export const Switch = {
  args: {
    label: "Send a reminder every 3 days until they sign or decline",
    value: at("/form/remind"),
    variant: "switch",
    help: "A reminder goes out every 3 days until it is answered.",
  },
  parameters: {data: form({remind: true})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const toggle = await find(surface, "input[role=switch]");
    await expect(toggle).toBeChecked();
    await userEvent.click(toggle);
    await expect(toggle).not.toBeChecked();
    await expect(surface.surface.dataModel.get("/form/remind")).toBe(false);
  },
};

export const SwitchOff = {args: {...Switch.args, help: undefined}, parameters: {data: form({remind: false})}};

export const NarrowSwitch = {args: Switch.args, parameters: {data: form({remind: true}), width: 360}};
