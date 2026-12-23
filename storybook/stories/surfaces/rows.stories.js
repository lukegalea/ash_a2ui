// The basic Row where its line is short: the label of a button or a checkbox is read at a glance, so it stays in one
// piece and the Row goes on in another line. A label is broken only where it is longer than its line.

import {expect, userEvent, waitFor} from "storybook/test";

import {ashAction, at, basic, createSurface, drawn, find, linesOf, renderMessages, rowOf} from "../../support/surface.js";

export default {title: "Surfaces/Rows"};

const text = (id, words) => basic(id, "Text", {text: words});
const button = (id, label) => [basic(id, "Button", {child: `${id}_text`, action: ashAction(id)}), text(`${id}_text`, label)];
const box = (id, label) => basic(id, "CheckBox", {label, value: at(`/form/${id}`)});

/** A Row of `children` in `width` pixels. */
const row = (width, children, components) => ({
  render: () =>
    renderMessages(
      createSurface([basic("root", "Column", {children: ["row"]}), basic("row", "Row", {children}), ...components.flat()], {
        form: {},
      }),
      {width},
    ),
});

const fits = (element) => expect(element.scrollWidth).toBeLessThanOrEqual(element.clientWidth + 1);

const whole = (labels) => async ({canvasElement}) => {
  const surface = await drawn(canvasElement);
  for (const label of labels) await waitFor(() => expect(linesOf(surface, label)).toBe(1));
  await fits(rowOf(surface, "row"));
  await fits(surface);
};

/** A task in a list: all of it fits on one line only with its labels in two. */
export const Labels = {
  ...row(390, ["select", "title", "claim", "look"], [
    box("select", "Select task"),
    text("title", "Purchase"),
    button("claim", "Claim task"),
    button("look", "Show details"),
  ]),
  play: whole(["Select task", "Claim task", "Show details"]),
};

/** The same where a Column is between the Row and the buttons. */
export const LabelsInAColumn = {
  ...row(460, ["title", "acts"], [
    text("title", "Purchase order of the second quarter"),
    basic("acts", "Column", {children: ["hint", "buttons"]}),
    text("hint", "Yours to decide"),
    basic("buttons", "Row", {children: ["claim", "look", "send"]}),
    button("claim", "Claim task"),
    button("look", "Show details"),
    button("send", "Send it back"),
  ]),
  play: whole(["Claim task", "Show details", "Send it back"]),
};

/** A label longer than its line goes on in another, between its words, and the label beside it does not. */
const SENTENCE = "Approve the purchase order and send it to the supplier for a signature";
export const LabelLongerThanItsLine = {
  ...row(460, ["title", "claim", "approve", "agree"], [
    text("title", "Purchase"),
    button("claim", "Claim task"),
    button("approve", SENTENCE),
    box("agree", "I have compared the order with the quotation that the supplier sent"),
  ]),
  play: async (context) => {
    await whole(["Claim task"])(context);
    const surface = await drawn(context.canvasElement);
    await expect(linesOf(surface, SENTENCE)).toBeGreaterThan(1);
  },
};

/** So does a label of one word that is longer than its line. */
const WORD = "Averyveryverylongunbrokenreferencenumber-0000000000000001042";
export const WordLongerThanItsLine = {
  ...row(390, ["claim", "open"], [button("claim", "Claim task"), button("open", WORD)]),
  play: whole(["Claim task"]),
};

/** What a button of the Row opens is as wide as it is: a label in there is not the Row's. */
const TERMS = "I have compared the order with the quotation that the supplier sent";
export const LabelInAPrompt = {
  ...row(390, ["claim", "prompt"], [
    button("claim", "Claim task"),
    basic("prompt", "Modal", {trigger: "refuse", content: "asked"}),
    button("refuse", "Send it back"),
    basic("asked", "Column", {children: ["agree", "confirm"]}),
    box("agree", TERMS),
    button("confirm", SENTENCE),
  ]),
  play: async (context) => {
    await whole(["Claim task", "Send it back"])(context);
    const surface = await drawn(context.canvasElement);
    await userEvent.click(await find(surface, "ash-a2ui-modal button"));
    // The renderer's dialog is the viewport's, with the box in it (`.a2ui-modal-content`) as wide as its content; an
    // earlier one was the box itself.
    const asked = await find(surface, ".a2ui-modal-content, [role=dialog]");
    asked.style.width = "240px";
    asked.style.minWidth = "0";
    await waitFor(() => expect(linesOf(surface, SENTENCE)).toBeGreaterThan(1));
    await expect(linesOf(surface, TERMS)).toBeGreaterThan(1);
  },
};
