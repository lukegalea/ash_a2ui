import {expect} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {
  title: "Catalog/flowProgress",
  ...componentMeta("flowProgress", {parameters: {wrap: "page"}}),
};

const base = {label: "Steps to book the appointment", steps: at("/flow/steps")};

const step = (name, label, state, stateLabel, number) => ({name, label, state, stateLabel, ...(number ? {number} : {})});

/** The middle of a flow: one step done, this one current, two to come. */
export const Plain = {
  args: base,
  parameters: {
    data: {
      flow: {
        steps: [
          step("kind", "Choose a visit type", "done", "Done", 1),
          step("time", "Pick a time", "current", "Current step", 2),
          step("details", "Check the details", "todo", "Not started", 3),
          step("confirm", "Confirm", "todo", "Not started", 4),
        ],
      },
    },
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const current = await find(surface, '[aria-current="step"]');
    await expect(textOf(current)).toContain("Pick a time");
    await expect(await find(surface, "nav")).toHaveAttribute("aria-label", "Steps to book the appointment");
  },
};

/** A step left out on this visit keeps its place, struck through, with no number. */
export const Skipped = {
  args: base,
  parameters: {
    data: {
      flow: {
        steps: [
          step("kind", "Choose a visit type", "done", "Done", 1),
          step("referral", "Attach a referral", "skipped", "Skipped"),
          step("time", "Pick a time", "current", "Current step", 2),
          step("confirm", "Confirm", "todo", "Not started", 3),
        ],
      },
    },
  },
  play: async ({canvasElement}) => {
    const skipped = await find(await drawn(canvasElement), '[data-state="skipped"]');
    await expect(textOf(skipped)).toContain("Skipped");
    await expect(skipped.querySelector(".flow-number")).toBeNull();
  },
};

export const FirstStep = {
  args: base,
  parameters: {
    data: {
      flow: {
        steps: [
          step("kind", "Choose a visit type", "current", "Current step", 1),
          step("time", "Pick a time", "todo", "Not started", 2),
          step("confirm", "Confirm", "todo", "Not started", 3),
        ],
      },
    },
  },
};

export const AllDone = {
  args: base,
  parameters: {
    data: {
      flow: {
        steps: [
          step("kind", "Choose a visit type", "done", "Done", 1),
          step("time", "Pick a time", "done", "Done", 2),
          step("confirm", "Confirm", "done", "Done", 3),
        ],
      },
    },
  },
};

/** A flow with no steps draws nothing. */
export const Empty = {
  args: base,
  parameters: {data: {flow: {steps: []}}},
  // Nothing of the component is drawn, so there is no surface to wait for.
  play: async () => {},
};

export const LongText = {
  args: {...base, label: "The steps a person goes through to rebook a review that was cancelled by the other party"},
  parameters: {
    data: {
      flow: {
        steps: [
          step("kind", "Confirm which of the two overlapping reviews should be kept and which one withdrawn", "done", "Done", 1),
          step("ref", "Averyveryverylongunbrokenreferencenumber-0000000000000001042", "current", "Current step, waiting for the other party to reply", 2),
          step("time", "Pick a new time that works for everyone who must attend the review", "todo", "Not started", 3),
          step("old", "Notify attendees of the earlier booking", "skipped", "Skipped because nobody was invited"),
        ],
      },
    },
  },
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}};
