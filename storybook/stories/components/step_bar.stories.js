import {expect} from "storybook/test";

import {componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {
  title: "Catalog/stepBar",
  ...componentMeta("stepBar", {parameters: {wrap: "page", data: {page: {}, ui: {selected: {}}}}}),
};

const send = {
  name: "send",
  variant: "primary",
  label: "Send for review",
  action: {label: "Send for review", action: "invoke", context: {action: "send", component: "step"}},
};

const saveDraft = {
  name: "draft",
  variant: "secondary",
  label: "Save as draft",
  action: {label: "Save as draft", action: "invoke", context: {action: "save_draft", component: "step"}},
};

const previous = {label: "Previous: Pick a time", href: "/visits/new/time", live: "navigate"};

/** Back at the start; the secondary way, the separator, then the primary way at the end. */
export const Plain = {
  args: {label: "Step actions", previous, separator: "or", actions: [saveDraft, send]},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const group = await find(surface, "[data-a2ui-step-bar]");
    await expect(group).toHaveAttribute("aria-label", "Step actions");
    await expect(textOf(group)).toContain("Previous: Pick a time");
    await expect(textOf(await find(surface, "[data-a2ui-step-separator]"))).toBe("or");
    const button = await find(await find(surface, '[data-a2ui-step-action="send"]'), "button");
    button.click();
    await expect(args.onAction).toHaveBeenCalled();
  },
};

/** The first step has no way back. */
export const NoPrevious = {
  args: {
    label: "Step actions",
    actions: [{name: "next", variant: "primary", label: "Continue", href: "/visits/new/time", live: "patch"}],
  },
};

/** Ways on that read the selected row: disabled until a row is picked in the table. */
export const WaitingForSelection = {
  args: {
    label: "Step actions",
    previous,
    actions: [
      {name: "blank", variant: "secondary", label: "Start blank", href: "/visits/new/details"},
      {name: "open", variant: "primary", label: "Open selected", selection: "/ui/selected/table", hrefPath: "_step_open"},
    ],
  },
  parameters: {data: {page: {}, ui: {selected: {table: null}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const open = await find(await find(surface, '[data-a2ui-step-action="open"]'), "a");
    await expect(open).toHaveAttribute("aria-disabled", "true");
  },
};

/** The same bar once a row is selected: the way on is live and points at the row's address. */
export const RowSelected = {
  args: WaitingForSelection.args,
  parameters: {data: {page: {}, ui: {selected: {table: {id: "v1", _step_open: "/visits/v1"}}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const open = await find(await find(surface, '[data-a2ui-step-action="open"]'), "a");
    await expect(open).toHaveAttribute("href", "/visits/v1");
  },
};

/** An action that waits for a selection and is left out of the bar until one is made. */
export const HiddenUntilSelected = {
  args: {
    label: "Step actions",
    previous,
    actions: [
      saveDraft,
      {
        name: "withdraw",
        variant: "secondary",
        label: "Withdraw selected",
        selection: "/ui/selected/table",
        untilSelected: "hidden",
        action: {label: "Withdraw selected", action: "invoke", context: {action: "withdraw"}},
      },
      send,
    ],
  },
  parameters: {data: {page: {}, ui: {selected: {table: null}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await find(surface, '[data-a2ui-step-action="draft"]');
    await expect(surface.querySelector('[data-a2ui-step-action="withdraw"]')).toBeNull();
  },
};

/** An address with no value (the host page has not set it) draws the link disabled. */
export const NoAddress = {
  args: {
    label: "Step actions",
    previous: {label: "Previous: Pick a time", pagePath: "/page/previous"},
    actions: [{name: "next", variant: "primary", label: "Continue", pagePath: "/page/next"}],
  },
};

export const LongText = {
  args: {
    label: "The actions that move this visit request on to the next stage of the review",
    previous: {label: "Previous: Check which of the overlapping reviews should be kept and which one withdrawn", href: "/x"},
    separator: "or, if you would rather finish this later",
    actions: [
      {...saveDraft, label: "Save this request as a draft and come back to it later"},
      {...send, label: "Send for review, Averyveryverylongunbrokenreferencenumber-0000000000000001042"},
    ],
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};
