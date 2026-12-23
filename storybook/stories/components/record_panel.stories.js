import {expect} from "storybook/test";

import {ashAction, at, basic, componentMeta, drawn, find, textOf} from "../../support/surface.js";

// A panel sits in a page. Its mode, title and record id are bound to /ui/panel, as the encoder binds them.
export default {title: "Catalog/recordPanel", ...componentMeta("recordPanel", {parameters: {wrap: "page"}})};

const panelProps = {
  mode: at("/ui/panel/mode"),
  title: at("/ui/panel/title"),
  recordId: at("/ui/panel/record_id"),
};

const shown = ["show_title", "show_status", "show_owner", "show_closed", "show_notes"];

/** What a panel shows in view mode: one fieldDisplay per field, and a bar whose only button closes it. */
const viewParts = [
  {id: "show_title", component: "fieldDisplay", label: "Title", value: at("/ui/panel/record/title")},
  {
    id: "show_status",
    component: "fieldDisplay",
    label: "Status",
    value: at("/ui/panel/record/status"),
    badge: at("/ui/panel/record/_badge_status"),
    badgeTone: at("/ui/panel/record/_badge_tone_status"),
  },
  {id: "show_owner", component: "fieldDisplay", label: "Owner", value: at("/ui/panel/record/owner")},
  {
    id: "show_closed",
    component: "fieldDisplay",
    label: "Closed on",
    value: at("/ui/panel/record/closed_on"),
    emptyText: "Not closed yet",
  },
  {
    id: "show_notes",
    component: "fieldDisplay",
    label: "Reviewer notes",
    value: at("/ui/panel/record/notes"),
    masked: at("/ui/panel/record/_masked/notes"),
  },
];

/** What a panel shows in create and edit mode: a form section and an action bar. */
const formParts = [
  {
    id: "form_section",
    component: "formSection",
    children: ["form_input_title", "form_error_title", "form_input_kind", "form_input_due_on", "form_error_due_on", "form_input_pinned"],
  },
  {id: "form_input_title", component: "TextField", label: "Title", value: at("/form/title")},
  basic("form_error_title", "Text", {text: at("/errors/title"), variant: "caption"}),
  {
    id: "form_input_kind",
    component: "ChoicePicker",
    label: "Kind",
    variant: "mutuallyExclusive",
    options: [
      {label: "Lease", value: "lease"},
      {label: "Appointment", value: "appointment"},
      {label: "Review", value: "review"},
    ],
    value: at("/form/kind"),
  },
  {id: "form_input_due_on", component: "DateTimeInput", label: "Due on", enableDate: true, enableTime: false, value: at("/form/due_on")},
  basic("form_error_due_on", "Text", {text: at("/errors/due_on"), variant: "caption"}),
  {id: "form_input_pinned", component: "CheckBox", label: "Pinned", value: at("/form/pinned")},
  {
    id: "action_bar",
    component: "actionBar",
    primaryLabel: at("/ui/panel/primary_label"),
    busy: false,
    action: ashAction("submit_form", {values: at("/form"), recordId: at("/form/id")}),
    children: ["cancel_button"],
  },
  basic("cancel_button", "Button", {child: "cancel_text", action: ashAction("cancel_record_task")}),
  basic("cancel_text", "Text", {text: "Cancel"}),
];

const closeBar = [
  {
    id: "view_bar",
    component: "actionBar",
    primaryLabel: at("/ui/panel/primary_label"),
    busy: false,
    action: ashAction("submit_form"),
    children: ["close_button"],
  },
  basic("close_button", "Button", {child: "close_text", action: ashAction("cancel_record_task")}),
  basic("close_text", "Text", {text: "Close"}),
];

const record = {
  title: "Annual review of the harbour lease",
  status: "overdue",
  _badge_status: "Overdue",
  _badge_tone_status: "danger",
  owner: "Ana Whitfield",
  closed_on: null,
  notes: "Restricted",
  _masked: {notes: "Reviewer notes are visible to the review team only."},
};

const viewPanel = {mode: "view", title: "Case 1042", record_id: "case-1042", primary_label: "", record};
const form = {id: "case-1042", title: "Annual review of the harbour lease", kind: ["lease"], due_on: "2027-03-31", pinned: true};

export const View = {
  args: {...panelProps, children: [...shown, "view_bar"]},
  parameters: {children: [...viewParts, ...closeBar], data: {ui: {panel: viewPanel}}},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Not closed yet");
    await expect(textOf(surface)).toContain("Close");
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};

export const Edit = {
  args: {...panelProps, children: ["form_section", "action_bar"]},
  parameters: {
    children: formParts,
    data: {form, errors: {}, ui: {panel: {mode: "edit", title: "Edit case 1042", record_id: "case-1042", primary_label: "Save case"}}},
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const heading = await find(surface, "[data-panel-heading]");
    await expect(heading.textContent.trim()).toBe("Edit case 1042");
  },
};

export const Create = {
  args: {...panelProps, children: ["form_section", "action_bar"]},
  parameters: {
    children: formParts,
    data: {form: {title: "", kind: [], due_on: "", pinned: false}, errors: {}, ui: {panel: {mode: "create", title: "New case", record_id: null, primary_label: "Create case"}}},
  },
};

/** The server refused the save: each message sits at its input, and the person's values stay. */
export const EditRefused = {
  args: Edit.args,
  parameters: {
    children: formParts,
    data: {
      form: {...form, title: "A", due_on: "2020-01-01"},
      errors: {title: "must be at least 3 characters", due_on: "must be in the future"},
      ui: {panel: {mode: "edit", title: "Edit case 1042", record_id: "case-1042", primary_label: "Save case"}},
    },
  },
};

/** A panel that is part of the page, not a task opened from it: opening it leaves focus where it was. */
export const Inline = {
  args: {...Edit.args, inline: true},
  parameters: Edit.parameters,
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const heading = await find(surface, "[data-panel-heading]");
    await expect(heading.getRootNode().activeElement).not.toBe(heading);
  },
};

/** With no mode the panel is closed and draws nothing. */
export const Closed = {
  args: {...panelProps, children: [...shown, "view_bar"]},
  parameters: {children: [...viewParts, ...closeBar], data: {ui: {panel: {...viewPanel, mode: null, title: ""}}}},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).not.toContain("Annual review");
    await expect(textOf(surface)).not.toContain("Close");
  },
};

export const LongText = {
  args: View.args,
  parameters: {
    children: [...viewParts, ...closeBar],
    data: {
      ui: {
        panel: {
          ...viewPanel,
          title: "Case 1042: annual review of the harbour lease and of every sub-lease signed under it",
          record: {
            ...record,
            title:
              "The supplier's certificate names a different legal entity from the one on the contract, so the review " +
              "stopped until a person confirmed that both belong to the same group. " +
              "Averyveryverylongunbrokenreferencenumber-0000000000000001042.",
            owner: "Ana Whitfield-Montgomery of the harbour authority's legal and property team",
          },
        },
      },
    },
  },
};

export const Narrow = {
  args: Edit.args,
  parameters: {...Edit.parameters, width: 360},
};
