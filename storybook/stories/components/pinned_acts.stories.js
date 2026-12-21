import {expect, fn, userEvent, waitFor} from "storybook/test";

import {at, basic, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

const LONG = "The annex to the amended and restated agreement of the fourteenth of March, as it was read from a scan";
const record = (more = {}) => ({
  id: "i7",
  number: "INV-2041",
  pdf_url: "/invoices/i7.pdf",
  _pinned_act_approve: true,
  _pinned_act_send_back: true,
  ...more,
});
/** What the surface holds while `chosen` is, and `detail` was read for it. */
const holding = (detail, chosen = "i7") => ({data: {detail: {invoice: detail}, context: {invoice: {value: chosen}}}});

export default {
  title: "Catalog/pinnedActs",
  ...componentMeta("pinnedActs", {parameters: {wrap: "page", ...holding(record())}}),
};

const run = (name, label, more = {}) => ({
  name,
  label,
  variant: "secondary",
  visible: `_pinned_act_${name}`,
  action: {
    label,
    action: "page_action",
    context: {action: name, place: "pinned_acts", recordId: at("/detail/invoice/id"), contexts: at("/context")},
  },
  ...more,
});
const args = {
  record: at("/detail/invoice"),
  chosen: at("/context/invoice/value"),
  label: "number",
  actions: [
    {name: "pdf", label: "Open the PDF", variant: "secondary", href: "pdf_url"},
    run("send_back", "Send back", {tone: "danger"}),
    run("approve", "Approve", {variant: "primary"}),
  ],
  strings: {
    name: "Acts",
    on: "Acts on %{record}",
    idle: "No act is offered on %{record}",
    unnamed: "Acts on the chosen record. Its name is not known.",
    none: "No invoice is chosen.",
    unread: "What is chosen could not be read.",
  },
};

const acts = (surface) => deepElements(surface).filter((element) => element.matches("[data-a2ui-action]"));
const says = async (canvasElement, words, names) => {
  const surface = await drawn(canvasElement);
  const bar = await find(surface, "[data-a2ui-pinned-acts]");
  await expect(bar).toHaveAttribute("aria-label", "Acts");
  await waitFor(() => expect(textOf(bar.querySelector("p"))).toBe(words));
  expect(acts(surface).map((element) => element.getAttribute("data-a2ui-action"))).toEqual(names);
  return surface;
};

/** The record by its name, and what can be done with it. */
export const Plain = {
  args,
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["pdf", "send_back", "approve"]);
    const link = await find(surface, '[data-a2ui-action="pdf"] a');
    await expect(link).toHaveAttribute("href", "/invoices/i7.pdf");
    (await find(surface, '[data-a2ui-action="approve"] button')).click();
    await expect(onAction).toHaveBeenCalledTimes(1);
    await expect(JSON.stringify(onAction.mock.calls[0])).toContain('"recordId":"i7"');
  },
};

/** Nothing is chosen: it says so, and there is nothing to press. */
export const NothingChosen = {
  args,
  parameters: holding(null, ""),
  play: ({canvasElement}) => says(canvasElement, "No invoice is chosen.", []),
};

/** The record has no name, or the reader may not see it: the bar does not leave out that it is not known. */
export const NameNotKnown = {
  args,
  parameters: holding(record({number: null})),
  play: ({canvasElement}) =>
    says(canvasElement, "Acts on the chosen record. Its name is not known.", ["pdf", "send_back", "approve"]),
};

/** A hidden value has a word in its place: it is not the name, and the hidden address is not one. */
export const NameHidden = {
  args,
  parameters: holding(
    record({
      number: "Hidden",
      pdf_url: "Hidden",
      _masked: {number: "You do not have access to this value.", pdf_url: "You do not have access to this value."},
    }),
  ),
  play: ({canvasElement}) => says(canvasElement, "Acts on the chosen record. Its name is not known.", ["send_back", "approve"]),
};

/** What is chosen was not read: no button, which would be run on something else. */
export const NotRead = {
  args,
  parameters: holding(null),
  play: ({canvasElement}) => says(canvasElement, "What is chosen could not be read.", []),
};

/** The record that was read is not the one that is chosen. */
export const AnotherRecord = {
  args,
  parameters: holding(record(), "i8"),
  play: ({canvasElement}) => says(canvasElement, "What is chosen could not be read.", []),
};

/** The person may run none of them, and the record has no file. */
export const NothingOffered = {
  args,
  parameters: holding(record({pdf_url: null, _pinned_act_approve: false, _pinned_act_send_back: null})),
  play: ({canvasElement}) => says(canvasElement, "No act is offered on INV-2041", []),
};

/** What cannot be done now stays in the bar and says why, over the bar. */
export const NotAvailableNow = {
  args: {
    ...args,
    actions: [
      args.actions[0],
      run("approve", "Approve", {
        variant: "primary",
        refusal: {path: "_refused_approve", label: "Not available now:", unknown: "Whether this can be done now is not known."},
      }),
    ],
  },
  parameters: holding(record({_refused_approve: ["The delivery is not confirmed."]})),
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["pdf", "approve"]);
    const button = await find(surface, '[data-a2ui-action="approve"] button');
    await expect(button).toHaveAttribute("aria-disabled", "true");
    button.click();
    await expect(button.getRootNode().getElementById(button.getAttribute("aria-describedby"))).toBeVisible();
    await expect(onAction).not.toHaveBeenCalled();
  },
};

/** Nothing leaves the bar. */
const keepsToItself = async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  const bar = await find(surface, "[data-a2ui-pinned-acts]");
  expect(bar.scrollWidth).toBeLessThanOrEqual(bar.clientWidth + 1);
};

export const LongText = {
  args: {...args, actions: [...args.actions, run("approve", "Approve it and send the counterparty a copy of every annex that was signed")]},
  parameters: holding(record({number: LONG})),
  play: keepsToItself,
};

export const Narrow = {
  args,
  parameters: {...holding(record({number: LONG})), width: 320},
  play: keepsToItself,
};

/** Pressed: the one that is run says so, and a second press sends nothing. */
export const Busy = {
  args,
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await drawn(canvasElement);
    const button = await find(surface, '[data-a2ui-action="approve"] button');
    button.click();
    await waitFor(() => expect(button).toHaveAttribute("aria-busy", "true"));
    (await find(surface, '[data-a2ui-action="send_back"] button')).click();
    expect(onAction).toHaveBeenCalledTimes(1);
  },
};

/** An act that says what it will do asks first (3.75), over the whole page, and is run from the bar. */
export const AsksFirst = {
  args: {
    ...args,
    onAction: fn((call) => (call.name === "act_effects" ? {known: true, effects: ["The supplier is paid on Friday."]} : undefined)),
    actions: [
      args.actions[0],
      run("approve", "Approve", {
        variant: "primary",
        effects: {
          title: "Approve this record?",
          cancelLabel: "Cancel",
          label: "What this does:",
          reading: "Reading what this does…",
          none: "Nothing besides the act itself.",
          unknown: "What this does is not known. It can have effects that are not shown here.",
        },
      }),
    ],
  },
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["pdf", "approve"]);
    (await find(surface, '[data-a2ui-action="approve"] button')).click();
    const told = await find(surface, '[data-effects="known"]');
    await expect(told.textContent).toContain("The supplier is paid on Friday.");
    await expect(told.closest("[popover]").matches(":popover-open")).toBe(true);
    const [asked] = onAction.mock.calls[0];
    await expect(asked).toEqual({name: "act_effects", context: expect.objectContaining({of: "page_action", place: "pinned_acts", recordId: "i7"})});
    await expect(onAction).toHaveBeenCalledTimes(1);
  },
};

/** An act whose action asks for values first (3.91) opens the grid's prompt dialog, and runs nothing until Confirm. */
export const AsksForValues = {
  args: {
    ...args,
    actions: [
      args.actions[0],
      run("send_back", "Send back", {
        tone: "danger",
        prompt: {
          content: "pinned_acts_send_back_prompt",
          title: "Send the invoice back",
          confirmLabel: "Confirm",
          cancelLabel: "Cancel",
          open: {
            action: "prompt",
            context: {action: "send_back", place: "pinned_acts", prompt: "send_back", recordId: at("/detail/invoice/id"), contexts: at("/context")},
          },
          confirm: {
            label: "Send back",
            action: "page_action",
            context: {
              action: "send_back",
              place: "pinned_acts",
              recordId: at("/detail/invoice/id"),
              contexts: at("/context"),
              values: at("/prompt/values/send_back"),
            },
          },
        },
      }),
    ],
  },
  parameters: {
    ...holding(record()),
    children: [
      basic("pinned_acts_send_back_prompt", "Column", {children: ["pinned_acts_send_back_reason"]}),
      {id: "pinned_acts_send_back_reason", component: "TextField", label: "Reason", value: at("/prompt/values/send_back/reason")},
    ],
  },
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["pdf", "send_back"]);
    (await find(surface, '[data-a2ui-action="send_back"] button')).click();
    const dialog = await find(surface, ".prompt-dialog");
    await expect(textOf(dialog.querySelector("[data-prompt-heading]"))).toBe("Send the invoice back");
    await expect(await find(dialog, "input")).toBeVisible();
    const [asked] = onAction.mock.calls[0];
    await expect(asked).toEqual({name: "prompt", context: expect.objectContaining({action: "send_back", place: "pinned_acts", recordId: "i7"})});
    await expect(onAction).toHaveBeenCalledTimes(1);
  },
};

/** An act sends what the page shows of its record (`inputs`), read when it is pressed, so the action can refuse a record that changed since. */
export const SendsWhatWasShown = {
  args: {
    ...args,
    actions: [
      run("approve", "Approve", {
        variant: "primary",
        action: {
          label: "Approve",
          action: "page_action",
          context: {
            action: "approve",
            place: "pinned_acts",
            recordId: at("/detail/invoice/id"),
            inputs: {digest: at("/detail/invoice/shown_digest")},
            contexts: at("/context"),
          },
        },
      }),
    ],
  },
  parameters: holding(record({shown_digest: "9f2c41"})),
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["approve"]);
    (await find(surface, '[data-a2ui-action="approve"] button')).click();
    await expect(onAction).toHaveBeenCalledTimes(1);
    await expect(JSON.stringify(onAction.mock.calls[0])).toContain('"inputs":{"digest":"9f2c41"}');
  },
};

/** An act of `run` that asks for a reason: its prompt opens on the record of the bar, and Confirm sends the values. */
const asking = (name, label, title, more = {}) =>
  run(name, label, {
    prompt: {
      content: `pinned_acts_${name}_prompt`,
      title,
      confirmLabel: "Confirm",
      cancelLabel: "Cancel",
      open: {
        action: "prompt",
        context: {action: name, place: "pinned_acts", prompt: name, recordId: at("/detail/invoice/id"), contexts: at("/context")},
      },
      confirm: {
        label,
        action: "page_action",
        context: {
          action: name,
          place: "pinned_acts",
          recordId: at("/detail/invoice/id"),
          contexts: at("/context"),
          values: at(`/prompt/values/${name}`),
        },
      },
    },
    ...more,
  });
const reasonFor = (name) => [
  basic(`pinned_acts_${name}_prompt`, "Column", {children: [`pinned_acts_${name}_reason`]}),
  {id: `pinned_acts_${name}_reason`, component: "TextField", label: "Reason", value: at(`/prompt/values/${name}/reason`)},
];

/**
 * Three verdicts on the record, each asking for its reason (an update or a generic action of the record alike: the
 * wire does not say which). The one in red confirms in red, and Confirm sends the reason typed, on the bar's record.
 */
export const EachAsksForAReason = {
  args: {
    ...args,
    actions: [
      asking("approve", "Approve", "Approve the invoice", {variant: "primary"}),
      asking("send_back", "Send back", "Send the invoice back", {tone: "danger"}),
      asking("hold", "Not sure", "Hold the invoice"),
    ],
  },
  parameters: {
    ...holding(record({_pinned_act_hold: true})),
    children: [...reasonFor("approve"), ...reasonFor("send_back"), ...reasonFor("hold")],
  },
  play: async ({canvasElement, args: {onAction}}) => {
    const surface = await says(canvasElement, "Acts on INV-2041", ["approve", "send_back", "hold"]);
    (await find(surface, '[data-a2ui-action="send_back"] button')).click();
    const dialog = await find(surface, ".prompt-dialog");
    await expect(textOf(dialog.querySelector("[data-prompt-heading]"))).toBe("Send the invoice back");
    const confirm = deepElements(dialog).find((element) => element.matches("button") && textOf(element) === "Confirm");
    await expect(confirm).toHaveClass("am-btn-destructive");
    await userEvent.type(await find(dialog, "input"), "Billed twice");
    await userEvent.click(confirm);
    // The first call was the button's own `prompt`, which asks the server to fill the values.
    await waitFor(() => expect(onAction).toHaveBeenCalledTimes(2));
    const [sent] = onAction.mock.calls[1];
    await expect(sent.name).toBe("page_action");
    await expect(sent.context).toEqual(
      expect.objectContaining({action: "send_back", place: "pinned_acts", recordId: "i7", values: expect.objectContaining({reason: "Billed twice"})}),
    );
  },
};
