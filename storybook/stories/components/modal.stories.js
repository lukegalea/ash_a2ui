import {expect, userEvent, waitFor} from "storybook/test";

import {ashAction, at, basic, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/Modal", ...componentMeta("Modal")};

// What the encoder sends for a row action that collects values first: a Button opens it, and its content ends in a
// Confirm Button that sends `invoke`. This Modal closes on a success outcome and stays open on any other.
const prompt = ({title = "### Decline referral", label = "Notes", confirm = "Confirm"} = {}) => [
  basic("open_button", "Button", {child: "open_text", action: ashAction("prompt", {action: "decline"})}),
  basic("open_text", "Text", {text: "Decline"}),
  basic("prompt", "Column", {children: ["prompt_title", "prompt_input", "prompt_error", "confirm_button"]}),
  basic("prompt_title", "Text", {text: title}),
  basic("prompt_input", "TextField", {label, value: at("/prompt/values/decline/notes")}),
  basic("prompt_error", "Text", {text: at("/errors/notes"), variant: "caption"}),
  basic("confirm_button", "Button", {
    child: "confirm_text",
    variant: "primary",
    action: ashAction("invoke", {action: "decline", values: at("/prompt/values/decline")}),
  }),
  basic("confirm_text", "Text", {text: confirm}),
];

const ARGS = {trigger: "open_button", content: "prompt"};
const DATA = {prompt: {values: {decline: {notes: ""}}}, errors: {notes: ""}};

const open = async (canvasElement) => {
  const surface = await drawn(canvasElement);
  await userEvent.click(await find(surface, "button"));
  const modal = await find(surface, "ash-a2ui-modal");
  await waitFor(() => expect(modal.isOpen).toBe(true));
  return {surface, modal};
};

/** Closed, only the trigger shows. */
export const Closed = {
  args: ARGS,
  parameters: {children: prompt(), data: DATA},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(surface)).toContain("Decline");
    await expect(textOf(surface)).not.toContain("Confirm");
  },
};

const shows = (text) => async ({canvasElement}) => {
  const {surface, modal} = await open(canvasElement);
  await expect(modal.renderRoot.querySelector("dialog, [role=dialog]")).toHaveAttribute("aria-label");
  await waitFor(() => expect(textOf(surface)).toContain(text));
};

export const Opened = {
  args: ARGS,
  parameters: {children: prompt(), data: DATA},
  play: shows("Decline referral"),
};

const confirmButton = (modal) =>
  waitFor(() => {
    const found = deepElements(modal.renderRoot).find(
      (element) => element.matches("button") && element.textContent.trim() === "Confirm",
    );
    expect(found).toBeTruthy();
    return found;
  });

/** Confirming sends the invoke action with the typed values, and the dialog waits for the server's outcome. */
export const Confirming = {
  args: ARGS,
  parameters: {children: prompt(), data: DATA},
  play: async ({canvasElement, args}) => {
    const {modal} = await open(canvasElement);
    await userEvent.type(await find(modal.renderRoot, "input"), "Out of area");
    await userEvent.click(await confirmButton(modal));
    // The first call was the trigger's own `prompt`, which asks the server to pre-fill the values.
    await waitFor(() => expect(args.onAction).toHaveBeenCalledTimes(2));
    const sent = args.onAction.mock.calls[1][0];
    await expect(sent.name).toBe("invoke");
    await expect(sent.context.values.notes).toBe("Out of area");
  },
};

/** The server refused: the field's own message shows under it, the outcome line below, and the dialog stays open. */
export const Refused = {
  args: ARGS,
  parameters: {children: prompt(), data: DATA},
  play: async ({canvasElement}) => {
    const {surface, modal} = await open(canvasElement);
    await userEvent.click(await confirmButton(modal));
    const write = (path, value) =>
      canvasElement.querySelector("a2ui-surface").parentElement.story.feed([
        {version: "1.0", updateDataModel: {surfaceId: "story", path, value}},
      ]);
    write("/errors/notes", "Notes are required.");
    write("/ui/feedback", {kind: "error", message: "Validation failed. Please review the field errors."});
    await waitFor(() => expect(textOf(surface)).toContain("Notes are required."));
    await waitFor(() => expect(textOf(surface)).toContain("Validation failed."));
    await expect(modal.isOpen).toBe(true);
  },
};

export const LongText = {
  args: ARGS,
  parameters: {
    children: prompt({
      title: "### Decline the referral from the northern clinic group and notify everyone who commented on it",
      label: "Why the referral is declined, in the words the sender will read in their notification",
      confirm: "Decline the referral and notify the sender",
    }),
    data: {...DATA, errors: {notes: "Averyveryverylongunbrokenreferencenumber-0000000000000001042 is not a valid reason."}},
  },
  play: shows("Averyveryverylong"),
};

export const Narrow = {args: ARGS, parameters: {...LongText.parameters, width: 360}, play: LongText.play};
