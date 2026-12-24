import {expect, userEvent} from "storybook/test";

import {at, componentMeta, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/TextField", ...componentMeta("TextField")};

const form = (values, errors = {}) => ({form: values, errors});

export const Plain = {
  args: {label: "Case title", value: at("/form/title"), placeholder: "Short name for the case"},
  parameters: {data: form({title: "Annual review"})},
};

export const Empty = {
  args: {label: "Case title", value: at("/form/title"), placeholder: "Short name for the case"},
  parameters: {data: form({title: ""})},
};

/** The server refused the value: its message sits under the input, which is outlined. */
export const Refused = {
  args: {label: "Case title", value: at("/form/title")},
  parameters: {data: form({title: "A"}, {title: "must be at least 3 characters"})},
};

export const LongText = {
  args: {
    label: "What the reviewer found when they compared the two versions of the appointment letter",
    value:
      "The appointment letter names a different clinic from the one on the booking, so the review stopped. " +
      "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
    placeholder: "A very long hint that tells the person everything they could possibly want to know before typing",
  },
};

export const NumberInput = {
  args: {label: "Days until the review is due", value: at("/form/days"), variant: "number"},
  parameters: {data: form({days: "14"})},
};

export const Obscured = {
  args: {label: "Access code for the review", value: at("/form/code"), variant: "obscured"},
  parameters: {data: form({code: "hunter2-review"})},
};

export const LongTextArea = {
  args: {label: "Notes", value: at("/form/notes"), variant: "longText", placeholder: "Anything the next reviewer needs"},
  parameters: {
    data: form({
      notes:
        "Called the clinic twice.\nThe booking was moved to the following week at the patient's request.\n" +
        "Waiting for the signed consent form before the review can go on. ".repeat(3),
    }),
  },
};

/** A person types: the input shows it and the data model follows. */
export const Typing = {
  args: {label: "Case title", value: at("/form/title"), placeholder: "Short name for the case"},
  parameters: {data: form({title: ""})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const input = await find(surface, "input");
    await userEvent.type(input, "Follow-up visit");
    await expect(input).toHaveValue("Follow-up visit");
    await expect(surface.surface.dataModel.get("/form/title")).toBe("Follow-up visit");
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};

/** 3.101: long text with a character limit: a counter under it, and no more than the limit can be typed. */
export const WithLimit = {
  args: {
    label: "Message (optional)",
    value: at("/form/message"),
    variant: "longText",
    placeholder: "Type a message for the signer…",
    maxLength: 500,
    counterLabel: "%{count} of %{max} characters",
    help: "The signer reads it in the email that asks them to sign.",
  },
  parameters: {data: form({message: ""})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const area = await find(surface, "textarea");
    await expect(area).toHaveAttribute("maxlength", "500");
    await userEvent.type(area, "Please sign by Friday.");
    const counter = await find(surface, "[data-a2ui-counter]");
    await expect(counter).toHaveTextContent("22 / 500");
    await expect(surface.surface.dataModel.get("/form/message")).toBe("Please sign by Friday.");
  },
};

/** 3.101: at the limit the counter stands out. */
export const AtLimit = {
  args: {...WithLimit.args, help: undefined, value: at("/form/message")},
  parameters: {data: form({message: "x".repeat(500)})},
};

export const NarrowWithLimit = {args: WithLimit.args, parameters: {data: form({message: ""}), width: 360}};

/** 3.103: a field the form marks required: an asterisk after its label, and aria-required on the input. */
export const Required = {
  args: {
    label: "Full name",
    value: at("/form/signer_name"),
    placeholder: "Enter their full name",
    required: true,
  },
  parameters: {data: form({signer_name: ""})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const input = await find(surface, "input");
    await expect(input).toHaveAttribute("aria-required", "true");
    const mark = await find(surface, "[data-a2ui-required]");
    await expect(mark).toHaveAttribute("aria-hidden", "true");
  },
};
