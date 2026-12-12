import {expect, userEvent} from "storybook/test";

import {at, componentMeta, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/DateTimeInput", ...componentMeta("DateTimeInput")};

const form = (values, errors = {}) => ({form: values, errors});

export const DateOnly = {
  args: {label: "Due on", value: at("/form/due_on"), enableDate: true},
  parameters: {data: form({due_on: "2027-03-18"})},
};

export const Empty = {
  args: {label: "Due on", value: at("/form/due_on"), enableDate: true},
  parameters: {data: form({due_on: ""})},
};

/** An ISO value with seconds and a zone is shown to the minute, without moving the clock. */
export const DateAndTime = {
  args: {label: "Appointment", value: at("/form/starts_at"), enableDate: true, enableTime: true},
  parameters: {data: form({starts_at: "2027-03-18T09:30:00Z"})},
};

export const TimeOnly = {
  args: {label: "Reminder at", value: at("/form/remind_at"), enableTime: true},
  parameters: {data: form({remind_at: "08:15"})},
};

/** The server refused the value: its message sits under the input. */
export const Refused = {
  args: {label: "Appointment", value: at("/form/starts_at"), enableDate: true, enableTime: true},
  parameters: {
    data: form({starts_at: "2027-03-18T09:30"}, {starts_at: "must be on a working day"}),
  },
};

export const LongText = {
  args: {
    label: "The date on which the second reviewer must have signed off the appointment letter and the booking",
    value: at("/form/due_on"),
    enableDate: true,
  },
  parameters: {data: form({due_on: "2027-03-18"}, {due_on: "must be before the booking date, which the clinic has not confirmed yet"})},
};

/** A person picks a date: the data model gets the ISO string. */
export const Pick = {
  args: {label: "Due on", value: at("/form/due_on"), enableDate: true},
  parameters: {data: form({due_on: ""})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const input = await find(surface, "input[type=date]");
    await userEvent.type(input, "2027-04-02");
    await expect(input).toHaveValue("2027-04-02");
    await expect(surface.surface.dataModel.get("/form/due_on")).toBe("2027-04-02");
  },
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};
