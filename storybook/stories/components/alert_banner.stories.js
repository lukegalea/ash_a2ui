import {expect} from "storybook/test";

import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/alertBanner", ...componentMeta("alertBanner", {parameters: {wrap: "page"}})};

export const Info = {
  args: {
    variant: "info",
    layout: "inline",
    title: "Review in progress",
    message: at("/detail/case/review_note"),
  },
  parameters: {
    data: {detail: {case: {review_note: "A second reviewer is reading this case. Changes are saved as drafts."}}},
  },
  play: async ({canvasElement}) => {
    const alert = await find(await drawn(canvasElement), ".alert");
    await expect(alert).toHaveAttribute("role", "status");
    await expect(alert).toHaveAttribute("data-variant", "info");
  },
};

export const Success = {
  args: {variant: "success", layout: "inline", title: "Approved", message: "Both reviewers signed this case off."},
};

/** A warning with a link at the end, as a section alert spans the page. */
export const WarningWithLink = {
  args: {
    variant: "warning",
    layout: "section",
    title: "The review date has passed",
    message: at("/detail/case/overdue_note"),
    linkHref: at("/detail/case/overdue_href"),
    linkLabel: at("/detail/case/overdue_label"),
  },
  parameters: {
    data: {
      detail: {
        case: {
          overdue_note: "This case was due on 3 March and still has no decision.",
          overdue_href: "#decision",
          overdue_label: "Go to the decision",
        },
      },
    },
  },
  play: async ({canvasElement}) => {
    const alert = await find(await drawn(canvasElement), ".alert");
    await expect(alert).toHaveAttribute("role", "alert");
    await expect(alert).toHaveAttribute("data-layout", "section");
    await expect(await find(alert, "a.am-link")).toHaveAttribute("href", "#decision");
  },
};

export const Danger = {
  args: {
    variant: "danger",
    layout: "inline",
    title: "The decision could not be saved",
    message: "Another person changed this case first. Reload it and try again.",
  },
};

/** What the encoder sends for a closed record: a neutral alert with the closing note bound. */
export const ClosedNote = {
  args: {
    variant: "neutral",
    layout: "inline",
    title: "This case is closed",
    message: at("/detail/case/closed_note"),
  },
  parameters: {data: {detail: {case: {closed_note: "Closed on 12 May after the final appointment."}}}},
};

/** Content filled in for the person (ai): the link sits inside the message and opens in a new tab. */
export const AiWithMessageLink = {
  args: {
    variant: "ai",
    layout: "inline",
    title: "These values were filled in for you",
    messageLink: {
      before: "Filled in from the ",
      label: at("/detail/case/source_title"),
      href: at("/detail/case/source_url"),
      newTab: true,
      after: " request.",
    },
  },
  parameters: {data: {detail: {case: {source_title: "Spring audit", source_url: "/requests/7"}}}},
  play: async ({canvasElement}) => {
    const link = await find(await drawn(canvasElement), "a[data-a2ui-message-link]");
    await expect(link).toHaveAttribute("href", "/requests/7");
    await expect(link).toHaveAttribute("target", "_blank");
  },
};

/** A review summary: the count and the link both bind to the summary the server computed. */
export const ReviewSummary = {
  args: {
    variant: "warning",
    layout: "section",
    title: "Fields waiting for review",
    message: "Some fields still need a person to confirm them.",
    count: at("/detail/case/_review_summary_review/count"),
    linkHref: at("/detail/case/_review_summary_review/href"),
    linkLabel: at("/detail/case/_review_summary_review/label"),
  },
  parameters: {
    data: {
      detail: {
        case: {_review_summary_review: {count: 3, href: "#section_address", label: "Review the first field"}},
      },
    },
  },
  play: async ({canvasElement}) => {
    const alert = await find(await drawn(canvasElement), ".alert");
    await expect(alert).toHaveAttribute("data-count", "3");
    await expect(textOf(alert)).toContain("Review the first field");
  },
};

export const LongText = {
  args: {
    variant: "danger",
    layout: "section",
    title:
      "The two versions of the supplier's certificate name different legal entities and cannot be compared automatically",
    message:
      "A person has to confirm that both belong to the same group before this case can move on. " +
      "Reference Averyveryverylongunbrokenreferencenumber-0000000000000001042-and-then-some.",
    linkHref: "#certificates",
    linkLabel: "Open the certificate comparison for the supplier",
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};
