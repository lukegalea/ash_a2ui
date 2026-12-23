import {expect, userEvent} from "storybook/test";

import {at, basic, componentMeta, createSurface, drawn, find, renderMessages, textOf} from "../../support/surface.js";

// The bar belongs to a page of fields, so each story draws one: a page with two fields and the bar under them. The
// fields can be edited in place where a story sets `editable`.
function page({onAction, ...props}, {parameters}) {
  const field = (id, name, label) => ({
    id,
    component: "fieldDisplay",
    label,
    value: at(`/detail/case/_edit_${name}`),
    ...(parameters.editable ? editing(name) : {}),
  });
  const editing = (name) => ({
    edit: {component: "facts", field: name, recordId: at("/detail/case/id"), input: "text"},
    editValue: at(`/detail/case/_edit_${name}`),
    editVisible: at("/detail/case/_editable_facts"),
    editDraft: at(`/ui/edits/facts/values/${name}`),
    editError: at(`/ui/edit_errors/facts/${name}`),
  });
  const messages = createSurface(
    [
      {id: "root", component: "entityPage", title: "Case 1042", children: ["facts_card", "save_bar"]},
      basic("facts_card", "Card", {child: "facts_column"}),
      basic("facts_column", "Column", {children: ["facts_title", "facts_owner"]}),
      field("facts_title", "title", "Title"),
      field("facts_owner", "owner", "Owner"),
      {id: "save_bar", component: "saveBar", ...props},
    ],
    parameters.data,
  );
  return renderMessages(messages, {onAction, width: parameters.width});
}

export default {title: "Catalog/saveBar", ...componentMeta("saveBar", {render: page})};

const reviews = [
  {component: "facts", field: "title"},
  {component: "facts", field: "owner"},
];

const base = {
  message: "You have unsaved changes",
  saveLabel: "Save changes",
  discardLabel: "Discard changes",
  edits: at("/ui/edits"),
  record: at("/detail/case"),
  reviews,
  editReviews: true,
  action: {action: "save_changes", context: {edits: at("/ui/edits"), recordId: at("/detail/case/id")}},
};

const record = {
  id: "case-1042",
  _edit_title: "Annual review",
  _edit_owner: "Ana Whitfield",
  _editable_facts: true,
  _review_title: {state: "reviewed", stateLabel: "Checked"},
  _review_owner: {state: "reviewed", stateLabel: "Checked"},
  review_open: true,
};

const edited = {facts: {recordId: "case-1042", values: {title: "Annual review 2027"}}};
const dataWith = (edits = {}, extra = {}) => ({detail: {case: {...record, ...extra}}, ui: {edits}});

export const Changed = {
  args: base,
  parameters: {data: dataWith(edited)},
  play: async ({canvasElement}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    await expect(bar).not.toHaveAttribute("hidden");
    await expect(textOf(bar)).toContain("You have unsaved changes");
  },
};

/** With nothing changed the bar is not there at all. */
export const NothingToSave = {
  args: base,
  parameters: {data: dataWith()},
  play: async ({canvasElement}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    await expect(bar).toHaveAttribute("hidden");
  },
};

/** A person edits a value in place: the bar appears, and Discard takes the change away again. */
export const EditAndDiscard = {
  args: base,
  parameters: {editable: true, data: dataWith()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const bar = await find(surface, "ash-admin-save-bar");
    await expect(bar).toHaveAttribute("hidden");
    const value = await find(surface, "[data-a2ui-edit=title]");
    await userEvent.click(value);
    const input = await find(surface, "[data-a2ui-edit-input]");
    await userEvent.clear(input);
    await userEvent.type(input, "Annual review 2027{Enter}");
    await expect(bar).not.toHaveAttribute("hidden");
    const discard = await find(bar, "button.am-btn-quiet");
    await userEvent.click(discard);
    await expect(bar).toHaveAttribute("hidden");
  },
};

/** Save sends save_changes with the changes, and the bar is busy until the server answers. */
export const Saving = {
  args: base,
  parameters: {data: dataWith(edited)},
  play: async ({canvasElement, args}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    const save = await find(bar, "button.am-btn-primary");
    await userEvent.click(save);
    await expect(args.onAction).toHaveBeenCalledWith(expect.objectContaining({name: "save_changes"}));
    await expect(save).toBeDisabled();
    await expect(save).toHaveAttribute("aria-busy", "true");
    const discard = await find(bar, "button.am-btn-quiet");
    await expect(discard).toBeDisabled();
  },
};

const draft = {...base, messageSaved: "All changes saved", showAlways: true};

/** 3.93: kept on a record being drafted, with nothing changed the bar says so and Save is disabled. */
export const Saved = {
  args: draft,
  parameters: {data: dataWith()},
  play: async ({canvasElement}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    await expect(bar).not.toHaveAttribute("hidden");
    await expect(textOf(bar)).toContain("All changes saved");
    await expect(textOf(bar)).not.toContain("Discard changes");
    await expect(await find(bar, "button.am-btn-primary")).toBeDisabled();
  },
};

/** 3.93: on a record being drafted, an edit turns the bar unsaved and Discard turns it back. */
export const DraftEditAndDiscard = {
  args: draft,
  parameters: {editable: true, data: dataWith()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const bar = await find(surface, "ash-admin-save-bar");
    await expect(textOf(bar)).toContain("All changes saved");
    const value = await find(surface, "[data-a2ui-edit=title]");
    await userEvent.click(value);
    const input = await find(surface, "[data-a2ui-edit-input]");
    await userEvent.clear(input);
    await userEvent.type(input, "Annual review 2027{Enter}");
    await expect(textOf(bar)).toContain("You have unsaved changes");
    await expect(await find(bar, "button.am-btn-primary")).toBeEnabled();
    await userEvent.click(await find(bar, "button.am-btn-quiet"));
    await expect(bar).not.toHaveAttribute("hidden");
    await expect(textOf(bar)).toContain("All changes saved");
  },
};

const review = {
  ...base,
  message: "You have unsaved changes",
  messageWaiting: "Checking the case",
  status: "%{count} to check",
  statusOne: "1 to check",
  statusReviewed: "%{count} checked",
  statusReviewedOne: "1 checked",
  showWhileWaiting: true,
  editReviews: false,
  confirm: {
    title: "Save with %{count} values not checked?",
    titleOne: "Save with 1 value not checked?",
    message: "%{count} values still need a check. You can save what you have and come back to the rest.",
    messageOne: "1 value still needs a check. You can save what you have and come back to it.",
    cancelLabel: "Keep checking",
    saveLabel: "Save what I have",
    thenLabel: "Save and finish",
    then: true,
    thenVisible: "review_open",
  },
};

const waiting = (title, owner) => dataWith({}, {_review_title: {state: title}, _review_owner: {state: owner}});

/** Values still wait for a check: the bar shows before any change, counts them, and has no Discard. */
export const Waiting = {
  args: review,
  parameters: {data: waiting("pending", "reviewed")},
  play: async ({canvasElement}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    await expect(bar).not.toHaveAttribute("hidden");
    await expect(textOf(bar)).toContain("1 to check");
    await expect(textOf(bar)).toContain("1 checked");
    await expect(textOf(bar)).not.toContain("Discard changes");
  },
};

/** Save while values wait opens a dialog first. Cancel sends nothing. */
export const ConfirmWhileWaiting = {
  args: review,
  parameters: {data: waiting("pending", "pending")},
  play: async ({canvasElement, args}) => {
    const bar = await find(await drawn(canvasElement), "ash-admin-save-bar");
    await userEvent.click(await find(bar, "button.am-btn-primary"));
    const dialog = await find(bar, "dialog");
    await expect(dialog).toHaveAttribute("open");
    await expect(textOf(dialog)).toContain("Save with 2 values not checked?");
    await expect(textOf(dialog)).toContain("Save and finish");
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};

export const LongText = {
  args: {
    ...review,
    messageWaiting: "The reviewer is still checking every value on the case against the letters the owner sent us",
    status: "%{count} values from the harbour authority's legal and property team to check",
    saveLabel: "Save the changes and tell every owner named on the lease",
    discardLabel: "Discard everything Averyveryverylongunbrokenreferencenumber-0000000000000001042",
  },
  parameters: {data: dataWith(edited, {_review_title: {state: "pending"}, _review_owner: {state: "pending"}})},
};

export const Narrow = {
  args: {...LongText.args, saveLabel: "Save changes", discardLabel: "Discard changes"},
  parameters: {...LongText.parameters, width: 360},
};
