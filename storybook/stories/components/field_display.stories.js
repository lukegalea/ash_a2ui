import {expect} from "storybook/test";

import {at, componentMeta, drawn, find} from "../../support/surface.js";

export default {title: "Catalog/fieldDisplay", ...componentMeta("fieldDisplay")};

export const Text = {args: {label: "Title", value: "Annual review"}};

/** An empty value says so in words, not with a blank. */
export const Empty = {args: {label: "Closed on", value: at("/detail/case/closed_on"), emptyText: "Not closed yet"}};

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

export const LongText = {
  args: {
    label: "What the reviewer found when they compared the two versions",
    value:
      "The supplier's certificate names a different legal entity from the one on the contract, so the review stopped " +
      "until a person confirmed that both belong to the same group. Averyveryverylongunbrokenreferencenumber-0000000000000001042.",
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};
