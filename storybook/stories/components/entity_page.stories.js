import {expect} from "storybook/test";

import {at, basic, componentMeta, drawn, find, textOf} from "../../support/surface.js";

// The page is the root of its surface, so it has no wrapping parent.
export default {title: "Catalog/entityPage", ...componentMeta("entityPage", {parameters: {wrap: []}})};

/** The body of a page: a card of fields about one case. */
const facts = [
  basic("facts_card", "Card", {child: "facts_column"}),
  basic("facts_column", "Column", {children: ["facts_title", "facts_owner", "facts_due"]}),
  {id: "facts_title", component: "fieldDisplay", label: "Title", value: at("/detail/case/title")},
  {id: "facts_owner", component: "fieldDisplay", label: "Owner", value: at("/detail/case/owner")},
  {id: "facts_due", component: "fieldDisplay", label: "Review due", value: at("/detail/case/due")},
];

const caseData = {
  id: "case-1042",
  title: "Annual review of the harbour lease",
  owner: "Ana Whitfield",
  due: "2027-03-31",
  state_text: "Open",
  state_tone: "info",
  state_help: "Still being worked on",
  file_url: "#evidence",
  _header_action_close: true,
  _header_action_reopen: false,
};

const sections = [
  basic("section_facts", "Column", {children: ["section_facts_heading", "facts_card"]}),
  basic("section_facts_heading", "Text", {text: "## Facts"}),
  basic("section_notes", "Column", {children: ["section_notes_heading", "notes_card"]}),
  basic("section_notes_heading", "Text", {text: "## Notes"}),
  basic("notes_card", "Card", {child: "notes_column"}),
  basic("notes_column", "Column", {children: ["notes_field"]}),
  {id: "notes_field", component: "fieldDisplay", label: "Notes", value: at("/detail/case/notes")},
];

const header = {
  context: "case",
  path: "/detail/case",
  title: "title",
  breadcrumbLabel: "Breadcrumb",
  breadcrumb: [
    {label: "Cases", href: "#cases"},
    {label: "Leases", href: "#leases"},
  ],
  tags: [{field: "state_text", tone: "state_tone", helpField: "state_help"}],
  meta: [{field: "owner", help: "Who looks after it", icon: "user"}],
  actions: [
    {name: "open_file", label: "Open file", variant: "secondary", href: "file_url"},
    {
      name: "close",
      label: "Close case",
      variant: "primary",
      visible: "_header_action_close",
      action: {
        label: "Close case",
        action: "page_action",
        context: {action: "close", recordId: at("/detail/case/id")},
      },
    },
  ],
};

export const Plain = {
  args: {
    title: "Case 1042",
    description: "Everything known about this case, as of this morning.",
    children: ["facts_card"],
  },
  parameters: {children: facts, data: {detail: {case: caseData}}},
};

/** A flow page: a top bar with a way back and the steps, an eyebrow, and a description that follows the host page. */
export const Flow = {
  args: {
    title: "Review the lease",
    eyebrow: at("/flow/eyebrow"),
    description: "Check the terms before you go on.",
    descriptionPagePath: "/page/stage",
    descriptions: [{value: "sign", text: "Both parties sign on the next step."}],
    topBar: {progress: "flow_progress", back: {label: "Back to cases", href: "#cases"}},
    children: ["facts_card"],
  },
  parameters: {
    children: [
      ...facts,
      {
        id: "flow_progress",
        component: "flowProgress",
        label: "Steps of the review",
        steps: at("/flow/steps"),
      },
    ],
    data: {
      detail: {case: caseData},
      page: {stage: "sign"},
      flow: {
        eyebrow: "Step 2 of 3",
        steps: [
          {name: "intake", label: "Intake", state: "done", stateLabel: "Done", number: 1},
          {name: "review", label: "Review", state: "current", stateLabel: "Current", number: 2},
          {name: "sign", label: "Sign", state: "todo", stateLabel: "To do", number: 3},
        ],
      },
    },
  },
};

/** A declared header with an alert lead above the body. The close button sends its page action. */
export const DeclaredHeader = {
  args: {
    title: "Case",
    description: "The lease is reviewed once a year.",
    header,
    lead: ["closed_alert", "review_alert"],
    leadVisible: {closed_alert: "/detail/case/closed?", review_alert: "/detail/case/review_due?"},
    children: ["facts_card"],
  },
  parameters: {
    children: [
      ...facts,
      {
        id: "closed_alert",
        component: "alertBanner",
        layout: "inline",
        variant: "neutral",
        title: "This case is closed",
        message: at("/detail/case/closed_note"),
      },
      {
        id: "review_alert",
        component: "alertBanner",
        layout: "inline",
        variant: "warning",
        title: "The review is due this month",
        message: at("/detail/case/review_note"),
      },
    ],
    data: {
      detail: {
        case: {
          ...caseData,
          "closed?": false,
          "review_due?": true,
          review_note: "Send the signed copy to the owner before the end of March.",
        },
      },
    },
  },
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("The review is due this month");
    await expect(textOf(surface)).not.toContain("This case is closed");
    const button = await find(surface, "[data-a2ui-action=close] button");
    button.click();
    await expect(args.onAction).toHaveBeenCalledWith(
      expect.objectContaining({name: "page_action", context: expect.objectContaining({action: "close"})}),
    );
  },
};

/** The section nav marks the section a person chose. */
export const SectionNav = {
  args: {
    title: "Case 1042",
    nav: {
      label: "Sections",
      items: [
        {label: "Facts", anchor: "facts", target: "section_facts"},
        {label: "Notes", anchor: "notes", target: "section_notes"},
      ],
    },
    children: ["section_facts", "section_notes"],
  },
  parameters: {
    children: [...facts, ...sections],
    data: {detail: {case: {...caseData, notes: "The owner asked for a call before the review."}}},
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const notes = await find(surface, "[data-a2ui-nav-item='1']");
    notes.click();
    await expect(notes).toHaveAttribute("selected");
    await expect(notes).toHaveAttribute("aria-current", "location");
    history.replaceState(null, "", location.pathname + location.search);
  },
};

/** 3.106: a section whose components are all gated is left out while no gate is open, with its nav entry. */
export const GatedSection = {
  args: {
    title: "Case 1042",
    nav: {
      label: "Sections",
      items: [
        {label: "Facts", anchor: "facts", target: "section_facts"},
        {label: "Notes", anchor: "notes", target: "section_notes", gates: ["/detail/case/_record_shown"]},
      ],
    },
    sectionGates: {section_notes: ["/detail/case/_record_shown"]},
    children: ["section_facts", "section_notes"],
  },
  parameters: {children: [...facts, ...sections], data: {detail: {case: {...caseData}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const page = await find(surface, "ash-admin-entity-page");
    const body = page.renderRoot.querySelector(".page-body");
    await expect(textOf(body)).toContain("Annual review");
    await expect(body.children.length).toBe(1);
    const entry = await find(surface, "[data-a2ui-nav-item='1']");
    await expect(entry.hidden).toBe(true);
  },
};

/** The server refused something: the page shows its banner and the rest of the body stays. */
export const Refused = {
  args: {title: "Case 1042", children: ["feedback", "facts_card"]},
  parameters: {
    children: [
      ...facts,
      {
        id: "feedback",
        component: "statusBanner",
        kind: at("/ui/feedback/kind"),
        message: at("/ui/feedback/message"),
      },
    ],
    data: {
      detail: {case: caseData},
      ui: {feedback: {kind: "error", message: "You do not have access to close this case."}},
    },
  },
};

/** The host owns the heading, so the page leaves its own out. A body part with no words draws nothing, not a gap. */
export const HeaderOwnedByHost = {
  args: {title: "Case 1042", headerVisible: false, children: ["result_panel", "facts_card"]},
  parameters: {
    children: [
      ...facts,
      basic("result_panel", "Column", {children: ["result_text"]}),
      basic("result_text", "Text", {text: at("/ui/feedback/resultText")}),
    ],
    data: {detail: {case: caseData}, ui: {feedback: {resultText: ""}}},
  },
};

export const LongText = {
  args: {
    title:
      "Annual review of the harbour lease and of every sub-lease signed under it since the building changed hands, " +
      "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
    description:
      "This page gathers the lease, its sub-leases and the letters sent about them, so that a reviewer who has never " +
      "seen the case can follow it from the first letter to the last without asking anyone.",
    header: {
      ...header,
      breadcrumb: [
        {label: "All cases that belong to the harbour authority and its tenants", href: "#cases"},
        {label: "Leases", href: "#leases"},
      ],
      actions: [{...header.actions[0], label: "Open the complete file with every attachment"}, header.actions[1]],
    },
    children: ["facts_card"],
  },
  parameters: {
    children: facts,
    data: {
      detail: {
        case: {
          ...caseData,
          title:
            "Annual review of the harbour lease and of every sub-lease signed under it since the building changed hands, " +
            "Averyveryverylongunbrokenreferencenumber-0000000000000001042",
          owner: "Ana Whitfield-Montgomery of the harbour authority's legal and property team",
          state_text: "Waiting for the owner to confirm both signatures",
        },
      },
    },
  },
};

export const Narrow = {
  args: {...DeclaredHeader.args, nav: SectionNav.args.nav, children: ["section_facts", "section_notes"]},
  parameters: {
    children: [...DeclaredHeader.parameters.children, ...sections],
    data: {detail: {case: {...DeclaredHeader.parameters.data.detail.case, notes: "Call the owner first."}}},
    width: 360,
  },
};
