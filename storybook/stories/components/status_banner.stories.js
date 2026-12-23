import {expect, waitFor} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/statusBanner", ...componentMeta("statusBanner", {parameters: {wrap: "page"}})};

const feedback = (kind, message) => ({ui: {feedback: {kind, message}}});
const BOUND = {kind: at("/ui/feedback/kind"), message: at("/ui/feedback/message")};

export const Success = {
  args: BOUND,
  parameters: {data: feedback("success", "Appointment saved.")},
  play: async ({canvasElement}) => {
    const banner = await find(await drawn(canvasElement), ".banner");
    await expect(banner).toHaveAttribute("role", "status");
    await expect(textOf(banner)).toBe("Appointment saved.");
    // The kind's icon is drawn, not only its space.
    await expect(banner.querySelector("svg path").getBoundingClientRect().width).toBeGreaterThan(0);
  },
};

/** A bulk run that finished only in part. */
export const Warning = {
  args: BOUND,
  parameters: {data: feedback("warning", "4 of 5 reviews closed; 1 was refused.")},
  play: async ({canvasElement}) => {
    await expect(await find(await drawn(canvasElement), ".banner-warning")).toHaveAttribute("role", "status");
  },
};

/** An error asserts itself to a screen reader, where the other kinds are polite. */
export const Failed = {
  args: BOUND,
  parameters: {data: feedback("error", "Validation failed. Please review the field errors.")},
  play: async ({canvasElement}) => {
    const banner = await find(await drawn(canvasElement), ".banner-error");
    await expect(banner).toHaveAttribute("role", "alert");
  },
};

/** A kind the banner does not know is drawn in the plain tone. */
export const UnknownKind = {
  args: BOUND,
  parameters: {data: feedback("notice", "The report is being prepared and will be ready in a few minutes.")},
};

/** The server writes feedback after a person acts; the banner goes when it is cleared and returns with the next one. */
export const AppearsWithFeedback = {
  args: {...BOUND},
  parameters: {data: feedback("success", "Review closed.")},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Review closed.");
    const host = canvasElement.querySelector("a2ui-surface").parentElement;
    const write = (value) =>
      host.story.feed([{version: "1.0", updateDataModel: {surfaceId: "story", path: "/ui/feedback", value}}]);
    write({kind: null, message: ""});
    await find(surface, "ash-admin-status-banner[hidden]");
    await expect(textOf(surface)).not.toContain("Review closed.");
    write({kind: "warning", message: "Review closed, but 1 reminder could not be sent."});
    await waitFor(() => expect(textOf(surface)).toContain("1 reminder could not be sent"));
  },
};

export const LongText = {
  args: BOUND,
  parameters: {
    data: feedback(
      "error",
      "The appointment could not be moved because the clinic's calendar already holds a booking for the same room " +
        "between those hours, and the booking Averyveryverylongunbrokenreferencenumber-0000000000000001042 is locked.",
    ),
  },
};

export const Narrow = {args: BOUND, parameters: {...LongText.parameters, width: 360}};
