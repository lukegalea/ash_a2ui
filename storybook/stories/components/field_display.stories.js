import {expect, userEvent} from "storybook/test";

import {contrastOf} from "../../support/states.js";
import {at, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/fieldDisplay", ...componentMeta("fieldDisplay")};

export const Text = {args: {label: "Title", value: "Annual review"}};

/** An empty value says so in words, not with a blank. */
export const Empty = {args: {label: "Closed on", value: at("/detail/case/closed_on"), emptyText: "Not closed yet"}};

/** 3.82: a record says why it has no value. Where it says nothing, the value is missing, and the row is a blank as before. */
export const DoesNotApply = {
  args: {label: "Visited on", value: at("/detail/case/visited_on"), emptyReason: at("/detail/case/_empty_visited_on")},
  parameters: {data: {detail: {case: {visited_on: null, _empty_visited_on: "Does not apply"}}}},
  play: async ({canvasElement}) => {
    const value = await find(await drawn(canvasElement), ".field-value");
    expect(textOf(value)).toBe("Does not apply");
    expect(contrastOf(value)).toBeGreaterThanOrEqual(4.5);
  },
};
/** Words for an absence are not drawn in place of a value. */
export const DoesNotApplyWithValue = {
  args: DoesNotApply.args,
  parameters: {data: {detail: {case: {visited_on: "2 March 2026", _empty_visited_on: "Does not apply"}}}},
  play: async ({canvasElement}) => expect(textOf(await find(await drawn(canvasElement), ".field-value"))).toBe("2 March 2026"),
};
/** The reason goes when the record changes to one that has none. */
export const Missing = {
  args: {...DoesNotApply.args, emptyText: "Not recorded"},
  parameters: {data: {detail: {case: {visited_on: null}}}},
  play: async ({canvasElement}) => expect(textOf(await find(await drawn(canvasElement), ".field-value"))).toBe("Not recorded"),
};

/**
 * 3.95: a value the application wrote into the document. Its state is a neutral badge beside its page tag; the value is
 * not highlighted, as there is nothing to review.
 */
export const Placed = {
  args: {label: "Annual fee", value: at("/detail/case/fee"), review: at("/detail/case/_review_fee")},
  parameters: {
    data: {
      detail: {
        case: {
          fee: "$14,400",
          _review_fee: {state: "placed", stateLabel: "Placed in the document", page: 2, pageLabel: "p. 2", href: "#document=fee"},
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(await find(surface, ".field-review .am-badge")).toHaveAttribute("data-tone", "neutral");
    await expect(textOf(await find(surface, "a.field-review-page"))).toBe("p. 2");
    const value = await find(surface, ".field-value");
    await expect(getComputedStyle(value).backgroundColor).toBe("rgba(0, 0, 0, 0)");
  },
};

export const Badge = {
  args: {
    label: "Status",
    value: at("/detail/case/status"),
    badge: at("/detail/case/_badge_status"),
    badgeTone: at("/detail/case/_badge_tone_status"),
    badgeHelp: at("/detail/case/_badge_help_status"),
  },
  parameters: {
    data: {
      detail: {
        case: {
          status: "overdue",
          _badge_status: "Overdue",
          _badge_tone_status: "danger",
          _badge_help_status: "The review date has passed.",
        },
      },
    },
  },
};

/** A value the reader may not see: the server sends a word in its place, and the reason is its description. */
export const Masked = {
  args: {label: "Salary", value: at("/detail/case/salary"), masked: at("/detail/case/_masked/salary")},
  parameters: {
    data: {detail: {case: {salary: "Restricted", _masked: {salary: "You do not have access to this value."}}}},
  },
  play: async ({canvasElement}) => {
    const value = await find(await drawn(canvasElement), "[data-a2ui-masked]");
    await expect(value).toHaveAttribute("aria-description", "You do not have access to this value.");
  },
};

/** The server refused the edit: its message sits at the input, and the person's value is kept. */
export const EditRefused = {
  args: {
    label: "Title",
    value: at("/detail/case/title"),
    edit: {component: "facts", field: "title", recordId: at("/detail/case/id"), input: "text"},
    editValue: at("/detail/case/title"),
    editVisible: at("/detail/case/_editable_facts"),
    editDraft: at("/ui/edits/facts/values/title"),
    editError: at("/ui/edit_errors/facts/title"),
  },
  parameters: {
    data: {
      detail: {case: {id: "case-1042", title: "Annual review", _editable_facts: true}},
      ui: {edits: {facts: {values: {title: "A"}}}, edit_errors: {facts: {title: "must be at least 3 characters"}}},
    },
  },
};

const named = async (canvasElement, {value, note = ""}) => {
  const surface = await drawn(canvasElement);
  const [label] = deepElements(surface).filter((element) => element.matches("dt"));
  const [shown] = deepElements(surface).filter((element) => element.matches("dd"));
  // A screen reader has the name before the value, as ever.
  await expect(textOf(label)).toBe(["What was decided", note].filter(Boolean).join(" "));
  await expect(textOf(shown)).toContain(value);
  const hidden = label.matches(".sr-only") ? label : label.querySelector(".sr-only");
  const {width, height} = hidden.getBoundingClientRect();
  await expect([width, height]).toEqual([1, 1]);
  // And the value has the whole width.
  await expect(shown.getBoundingClientRect().width).toBeGreaterThan(label.closest("dl").clientWidth * 0.9);
};

/** The label is the name of the value, and is not drawn (`hide_label`): for a value that says what it is. */
export const HiddenLabel = {
  args: {label: "What was decided", value: "Approved, for one year", hideLabel: true},
  play: ({canvasElement}) => named(canvasElement, {value: "Approved, for one year"}),
};

/** Its note is for everyone. */
export const HiddenLabelWithNote = {
  args: {...HiddenLabel.args, note: "Calculated"},
  play: ({canvasElement}) => named(canvasElement, {value: "Approved, for one year", note: "Calculated"}),
};

/** Its name is also that of the control that edits it, and the message at it is under the value. */
export const HiddenLabelEdited = {
  args: {...EditRefused.args, label: "What was decided", hideLabel: true},
  parameters: {...EditRefused.parameters, width: 420},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const [control] = deepElements(surface).filter((element) => element.matches("[data-a2ui-edit], [data-a2ui-edit-input]"));
    await expect(control).toHaveAccessibleName(/What was decided/);
    const error = await find(surface, ".field-edit-error");
    const value = await find(surface, "dd");
    await expect(error.getBoundingClientRect().left).toBe(value.getBoundingClientRect().left);
  },
};

const RECEIPT = {
  label: "Receipt for Risk score",
  action: "context_select",
  context: {context: "receipt", value: at("/detail/case/_receipt_score/0/address"), contexts: at("/context")},
};

/** A value that can say where it came from has a button beside it. */
export const WithReceipt = {
  args: {
    label: "Risk score",
    value: at("/detail/case/score"),
    receipt: RECEIPT,
    receiptAddress: at("/detail/case/_receipt_score/0/address"),
  },
  parameters: {data: {detail: {case: {score: 72, _receipt_score: [{address: "score/1042"}]}}, context: {}}},
  play: async ({canvasElement, args}) => {
    const button = await find(canvasElement, "[data-a2ui-action='context_select'] button");
    await expect(button).toHaveAccessibleName("Receipt for Risk score");
    await userEvent.click(button);
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "context_select",
      context: {context: "receipt", value: "score/1042", contexts: {}},
    });
  },
};

/** The record has no address for the value, so there is no button. */
export const WithoutAddress = {
  args: WithReceipt.args,
  parameters: {data: {detail: {case: {score: 72, _receipt_score: []}}, context: {}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(deepElements(surface).filter((element) => element.matches("button"))).toHaveLength(0);
  },
};

/** Where the label sits over the value. */
export const NarrowReceipt = {
  args: {
    ...WithReceipt.args,
    label: "The score of the supplier as the review first recorded it",
    value: "Seventy-two, and not settled until the second certificate has been compared with the first",
  },
  parameters: {...WithReceipt.parameters, width: 360},
};

export const LongText = {
  args: {
    label: "What the reviewer found when they compared the two versions",
    value:
      "The supplier's certificate names a different legal entity from the one on the contract, so the review stopped " +
      "until a person confirmed that both belong to the same group. Averyveryverylongunbrokenreferencenumber-0000000000000001042.",
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};

const REMIND = {
  label: "Reminders",
  action: "field_action",
  context: {component: "signers", field: "remind", recordId: at("/detail/contract/id"), contexts: at("/context")},
};

/** 3.101: a field action turned with a switch: turning it sends the action with the value. */
export const Switch = {
  args: {
    label: "Remind every 3 days",
    value: at("/detail/contract/remind"),
    format: "boolean",
    action: REMIND,
    switch: true,
    actionVisible: at("/detail/contract/_switch_remind"),
    help: "A reminder goes out every 3 days until it is answered.",
  },
  parameters: {data: {detail: {contract: {id: "c1", remind: true, _switch_remind: true}}, context: {}}},
  play: async ({canvasElement, args}) => {
    const toggle = await find(canvasElement, "[data-a2ui-switch]");
    await expect(toggle).toHaveAccessibleName("Remind every 3 days");
    await expect(toggle).toBeChecked();
    await userEvent.click(toggle);
    await expect(args.onAction).toHaveBeenCalledWith({
      name: "field_action",
      context: {component: "signers", field: "remind", recordId: "c1", contexts: {}, value: false},
    });
  },
};

/** 3.101: a switch the person may not turn: drawn disabled, with its value. */
export const SwitchNotOffered = {
  args: Switch.args,
  parameters: {data: {detail: {contract: {id: "c1", remind: false, _switch_remind: false}}, context: {}}},
};

/** 3.106: a field action drawn as a link under the value, asking first in the card's record's words. */
export const LinkThatAsks = {
  args: {
    label: "Next reminder",
    value: at("/detail/request/next"),
    action: {
      label: "Send reminder now",
      action: "field_action",
      style: "link",
      ask: {path: "/detail/request/_ask_remind", confirmLabel: "Send reminder", cancelLabel: "Cancel"},
      context: {component: "request", field: "next", recordId: at("/detail/request/id"), contexts: at("/context")},
    },
    actionVisible: at("/detail/request/_action_next"),
  },
  parameters: {
    data: {
      detail: {
        request: {
          id: "q1",
          next: "Oct 19",
          _action_next: true,
          _ask_remind: {title: "Send a reminder to Tom Becker now?", body: "He will get a reminder email now."},
        },
      },
      context: {},
    },
  },
  play: async ({canvasElement, args}) => {
    const link = await find(canvasElement, "[data-a2ui-action='field_action'][data-style='link'] button");
    await userEvent.click(link);
    const dialog = await find(canvasElement, "ash-admin-confirm-dialog");
    await dialog.updateComplete;
    await expect(textOf(dialog.renderRoot)).toContain("Send a reminder to Tom Becker now?");
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};
