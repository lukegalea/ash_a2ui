import {expect, fn, userEvent, waitFor} from "storybook/test";

import {componentMessages, drawn, find, renderMessages, textOf} from "../../support/surface.js";

// The dialog is not part of a component tree. A data grid mounts it when a row action is destructive, so the stories
// draw a grid and open it, as a person does. `Blocking` sets the dialog's own properties, as no message can.
export default {
  title: "Catalog/confirmDialog",
  args: {onAction: fn()},
  argTypes: {onAction: {table: {disable: true}}},
  parameters: {docs: {description: {component: "Opened by a destructive row action of a dataGrid."}}},
};

const GRID = {
  label: "Reviews",
  children: [],
  columns: [{label: "Review", path: "title"}],
  rows: {"@path": "/rows"},
  rowId: "id",
};

const rowsData = {rows: [{id: "r1", title: "Annual review of the north clinic"}]};

function gridStory(rowAction, {width, data = rowsData} = {}) {
  return {
    render: ({onAction}) =>
      renderMessages(
        componentMessages("dataGrid", {...GRID, rowActions: [{action: "invoke", destructive: true, ...rowAction}]}, {
          data,
        }),
        {onAction, width},
      ),
    play: ({canvasElement}) => drawn(canvasElement),
    parameters: {width},
  };
}

const opener = (surface) => find(surface, "[data-a2ui-action] button");

async function openDialog(canvasElement) {
  const surface = await drawn(canvasElement);
  await userEvent.click(await opener(surface));
  const dialog = await find(surface, "ash-admin-confirm-dialog");
  await waitFor(() => expect(dialog.open).toBe(true));
  await dialog.updateComplete;
  return {surface, dialog};
}

const DELETE = {
  label: "Delete",
  context: {action: "destroy", recordId: {"@path": "id"}},
  confirmTitle: "Delete this review?",
  confirmBody: "This action cannot be undone.",
};

/** Closed, the grid shows only its Delete button. Opened, the dialog asks first. */
export const Closed = {
  ...gridStory(DELETE),
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Delete");
    await expect(textOf(surface)).not.toContain("cannot be undone");
  },
};

export const Opened = {
  ...gridStory(DELETE),
  play: async ({canvasElement, args}) => {
    const {dialog} = await openDialog(canvasElement);
    await expect(textOf(dialog.renderRoot)).toContain("Delete this review?");
    await expect(textOf(dialog.renderRoot)).toContain("This action cannot be undone.");
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};

/** Confirming sends the row's own action, unchanged. */
export const Confirmed = {
  ...gridStory(DELETE),
  play: async ({canvasElement, args}) => {
    const {dialog} = await openDialog(canvasElement);
    const confirm = [...dialog.renderRoot.querySelectorAll("button")].find((b) => b.textContent.trim() === "Delete");
    await userEvent.click(confirm);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
    await expect(args.onAction).toHaveBeenCalledWith(
      expect.objectContaining({context: expect.objectContaining({action: "destroy", recordId: "r1"})}),
    );
  },
};

/** Cancelling sends nothing. */
export const Cancelled = {
  ...gridStory(DELETE),
  play: async ({canvasElement, args}) => {
    const {surface, dialog} = await openDialog(canvasElement);
    const cancel = [...dialog.renderRoot.querySelectorAll("button")].find((b) => b.textContent.trim() === "Cancel");
    await userEvent.click(cancel);
    await waitFor(() => expect(textOf(surface)).not.toContain("cannot be undone"));
    await expect(args.onAction).not.toHaveBeenCalled();
  },
};

/** No body, and the server's own button words. */
export const OwnWordsNoBody = {
  ...gridStory({
    label: "Withdraw",
    context: {action: "withdraw", recordId: {"@path": "id"}},
    confirmTitle: "Withdraw the referral?",
    confirmCancelLabel: "Keep it",
  }),
  play: async ({canvasElement}) => {
    const {dialog} = await openDialog(canvasElement);
    await expect(textOf(dialog.renderRoot)).toContain("Keep it");
    await expect(dialog.renderRoot.querySelector(".dialog-body")).toBeNull();
  },
};

const LONG = {
  label: "Delete",
  context: {action: "destroy", recordId: {"@path": "id"}},
  confirmTitle:
    "Delete the review of the supplier's certificates for the northern clinic group and every note attached to it?",
  confirmBody:
    "The review, its eleven comments and the two uploaded certificates are removed for everyone. " +
    "Reference Averyveryverylongunbrokenreferencenumber-0000000000000001042-and-then-some. This action cannot be undone.",
  confirmCancelLabel: "No, keep the review and all its attachments",
};

export const LongText = {
  ...gridStory(LONG),
  play: async ({canvasElement}) => {
    const {dialog} = await openDialog(canvasElement);
    await expect(textOf(dialog.renderRoot)).toContain("Averyveryverylong");
  },
};

export const Narrow = {...gridStory(LONG, {width: 360}), play: LongText.play};

// 3.104: a row action that asks in its row's own words (`ask`), drawn as a link. The row carries its question.
const ASKING = {
  label: "Send reminder now",
  destructive: false,
  style: "link",
  ask: {path: "_ask_remind", confirmLabel: "Send reminder", cancelLabel: "Cancel"},
  context: {action: "remind", recordId: {"@path": "id"}},
};

const askingData = {
  rows: [
    {
      id: "r1",
      title: "Tom Becker",
      _ask_remind: {
        title: "Send a reminder to Tom Becker now?",
        body: "Tom Becker (ClearView Property Services) will get a reminder email now.",
      },
    },
  ],
};

/** The question names the row; its button is a link; confirming sends the row's action. */
export const AsksInTheRowsWords = {
  ...gridStory(ASKING, {data: askingData}),
  play: async ({canvasElement, args}) => {
    const {dialog} = await openDialog(canvasElement);
    await expect(textOf(dialog.renderRoot)).toContain("Send a reminder to Tom Becker now?");
    await expect(dialog.destructive).toBe(false);
    await expect(args.onAction).not.toHaveBeenCalled();
    const confirm = [...dialog.renderRoot.querySelectorAll("button")].find(
      (b) => b.textContent.trim() === "Send reminder",
    );
    await userEvent.click(confirm);
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(1));
  },
};
