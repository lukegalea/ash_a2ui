import {expect, waitFor} from "storybook/test";

import {componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {title: "Catalog/helpArticle", ...componentMeta("helpArticle")};

const run = (text, strong = false) => (strong ? {text, strong} : {text});

const figure = (label, caption) => ({
  src:
    "data:image/svg+xml," +
    encodeURIComponent(
      '<svg xmlns="http://www.w3.org/2000/svg" width="320" height="120" viewBox="0 0 320 120">' +
        '<rect width="320" height="120" fill="#e8eef7"/><rect x="16" y="16" width="288" height="24" rx="4" fill="#9db4d6"/>' +
        '<rect x="16" y="52" width="180" height="16" rx="4" fill="#c3d1e6"/><rect x="16" y="80" width="120" height="16" rx="4" fill="#c3d1e6"/></svg>',
    ),
  alt: label,
  width: 320,
  height: 120,
  ...(caption ? {caption} : {}),
});

const showMe = {label: "Show me on the page", action: {name: "show_help", context: {article: "assign_reviewer"}}};

const steps = [
  {
    number: 1,
    actor: "Case officer",
    text: [[run("Open the case and choose "), run("Assign reviewer", true), run(" from the toolbar.")]],
    figures: [figure("The case toolbar with the Assign reviewer button", "The toolbar of an open case.")],
  },
  {
    number: 2,
    actor: "Case officer",
    text: [
      [run("Pick a reviewer from the list. Only people with the reviewer role are shown.")],
      [run("Press "), run("Save", true), run(" when you are done.")],
    ],
    notes: [
      {kind: "tip", label: "Tip", text: "Start typing a name to narrow the list."},
      {kind: "warning", label: "Careful", text: "A reviewer cannot be changed once the review has started."},
    ],
  },
  {
    number: 3,
    actor: "Reviewer",
    text: [[run("The reviewer gets a message and finds the case under "), run("My reviews", true), run(".")]],
    notes: [{kind: "info", label: "Note", text: "The message is sent at once and cannot be recalled."}],
  },
];

export const Plain = {
  args: {
    title: "Assign a reviewer to a case",
    goal: "By the end, the case has one named reviewer who has been told about it.",
    steps,
    outcome: "The case shows the reviewer's name and moves to In review.",
    proof: "Checked against version 4.2 of the case workflow.",
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const article = await find(surface, "article");
    await expect(textOf(article)).toContain("Assign a reviewer to a case");
    await expect(article.querySelectorAll("ol > li").length).toBe(3);
    await expect(article.querySelectorAll("aside[role=note]").length).toBe(3);
    // The figure loads lazily: wait for it so the picture is complete.
    const image = article.querySelector("img");
    await waitFor(() => expect(image.complete && image.naturalWidth > 0).toBe(true));
  },
};

/** The button asks the server to show the steps on the page; the story logs the action. */
export const ShowMe = {
  args: {title: "Assign a reviewer to a case", steps: steps.slice(0, 2), showMe},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    const holder = await find(surface, '[data-a2ui-action="show_help"]');
    const button = holder.querySelector("button") ?? (await find(holder, "button"));
    button.click();
    await expect(args.onAction).toHaveBeenCalled();
  },
};

/** The smallest article: a title and one step. */
export const Minimal = {
  args: {title: "Close a case", steps: [{number: 1, text: [[run("Choose "), run("Close case", true), run(" and confirm.")]]}]},
};

/** Notes of each kind, and a step whose number does not start at one. */
export const Notes = {
  args: {
    title: "Withdraw a review request",
    steps: [
      {
        number: 4,
        actor: "Requester",
        text: [[run("Open the request and choose "), run("Withdraw", true), run(".")]],
        notes: [
          {kind: "info", text: "A note with no label draws only its text."},
          {kind: "tip", label: "Tip", text: "Add a short reason so the reviewer knows why."},
          {kind: "warning", label: "Warning", text: "A withdrawn request cannot be opened again."},
        ],
      },
    ],
  },
};

export const LongText = {
  args: {
    title: "How a supplier's certificate is compared with the contract when the legal names do not match exactly",
    goal:
      "The reviewer will have confirmed, in writing, whether the certificate and the contract belong to the same group of companies.",
    steps: [
      {
        number: 1,
        actor: "A reviewer who has been assigned to the case by the case officer for the current quarter",
        text: [
          [
            run("Open the document called "),
            run("Averyveryverylongunbrokenreferencenumber-0000000000000001042-certificate-of-incorporation.pdf", true),
            run(" and read the first page, where the legal entity is named, before you go on to the next step."),
          ],
        ],
        notes: [
          {
            kind: "warning",
            label: "A label that is also quite long",
            text: "If the two names differ only by a suffix such as Ltd or Limited, do not stop the review. Ask the case officer first, and write down who you asked.",
          },
        ],
      },
    ],
    outcome: "The certificate is marked Confirmed or Disputed, and the reason is stored with the case.",
    proof: "Checked against the review run of the first of March, version 4.2.0-rc1-with-a-very-long-build-identifier.",
    showMe: {label: "Show me where the certificate is on this very page", action: {name: "show_help"}},
  },
};

export const Narrow = {args: LongText.args, parameters: {width: 360}};
