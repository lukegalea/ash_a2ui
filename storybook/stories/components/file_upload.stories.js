import {expect, waitFor} from "storybook/test";

import {forgetFiles} from "../../../priv/js/ash_a2ui_uploads.js";
import {at, componentMeta, drawn, find, textOf} from "../../support/surface.js";

export default {
  title: "Catalog/fileUpload",
  ...componentMeta("fileUpload", {
    parameters: {wrap: "column"},
    // The chosen files live in a store that outlives a story: start each one with none.
    beforeEach: () => forgetFiles(() => true),
  }),
};

const texts = {
  choose: "Add documents",
  drop: "or drag and drop them here",
  preview: "Preview",
  remove: "Remove",
  close: "Close",
  noPreview: "This file can't be shown here.",
  notAccepted: "This file type isn't accepted.",
  tooLarge: "This file is larger than 1 MB.",
  tooMany: "Only 3 files can be attached.",
  failed: "This file couldn't be uploaded. Try again.",
};

const base = {
  label: "Supporting documents",
  field: "attachments",
  value: at("/form/attachments"),
  multiple: true,
  accept: [".pdf", "text/plain"],
  maxFileSize: 1_000_000,
  maxFiles: 3,
  hint: "PDF or text, up to 1 MB each",
  texts,
};

const data = (errors = {}) => ({form: {attachments: []}, errors});

const file = (name, type, size = 24) => new File(["x".repeat(size)], name, {type});

/** Chooses files as a person does: through the field's own file input. */
async function choose(canvasElement, files) {
  const surface = await drawn(canvasElement);
  const input = await find(surface, "[data-a2ui-upload-input]");
  const transfer = new DataTransfer();
  files.forEach((item) => transfer.items.add(item));
  input.files = transfer.files;
  input.dispatchEvent(new Event("change", {bubbles: true}));
  return surface;
}

const rows = (surface) => deepRows(surface, "[data-a2ui-upload-file]");
const deepRows = (surface, selector) => {
  const found = [];
  const visit = (node) => {
    for (const child of node.children ?? []) {
      if (child.matches(selector)) found.push(child);
      visit(child);
    }
    if (node.shadowRoot) visit(node.shadowRoot);
  };
  visit(surface);
  return found;
};

/** The empty field: a drop zone in the server's words. */
export const Empty = {
  args: base,
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    const zone = await find(surface, "[data-a2ui-upload-zone]");
    await expect(textOf(zone)).toContain("Add documents");
    await expect(rows(surface)).toHaveLength(0);
  },
};

/** Two files chosen: each is listed with its kind and size. */
export const Chosen = {
  args: base,
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [
      file("referral-letter.pdf", "application/pdf", 86_000),
      file("visit-notes.txt", "text/plain", 1_200),
    ]);
    await waitFor(() => expect(rows(surface)).toHaveLength(2));
    await expect(textOf(rows(surface)[0])).toContain("PDF");
  },
};

/** Remove takes a file off at once. */
export const Remove = {
  args: base,
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [
      file("referral-letter.pdf", "application/pdf", 86_000),
      file("visit-notes.txt", "text/plain", 1_200),
    ]);
    await waitFor(() => expect(rows(surface)).toHaveLength(2));
    (await find(rows(surface)[0], "[data-a2ui-upload-remove]")).click();
    await waitFor(() => expect(rows(surface)).toHaveLength(1));
    await expect(textOf(rows(surface)[0])).toContain("visit-notes.txt");
  },
};

/** Preview opens a text file in a drawer. */
export const Preview = {
  args: base,
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [file("visit-notes.txt", "text/plain", 300)]);
    await waitFor(() => expect(rows(surface)).toHaveLength(1));
    (await find(rows(surface)[0], "[data-a2ui-upload-preview]")).click();
    await find(surface, "[data-a2ui-upload-drawer]");
  },
};

/** A file of the wrong type, a file too large and one too many: each is listed with its own error. */
export const Refused = {
  args: {...base, maxFileSize: 1000, maxFiles: 1, texts: {...texts, tooLarge: "This file is larger than 1 KB.", tooMany: "Only 1 file can be attached."}},
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [
      file("referral-letter.pdf", "application/pdf", 500),
      file("setup.exe", "application/x-msdownload", 10),
      file("scan.pdf", "application/pdf", 5000),
      file("second.pdf", "application/pdf", 20),
    ]);
    await waitFor(() => expect(deepRows(surface, "[data-a2ui-upload-refused]")).toHaveLength(3));
    await expect(rows(surface)).toHaveLength(1);
  },
};

/** The server's error for the field sits under the drop zone. */
export const FieldError = {
  args: base,
  parameters: {data: data({attachments: "Attach at least one document."})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(textOf(await find(surface, ".error"))).toContain("Attach at least one document.");
  },
};

/** One file only: a new choice replaces the old one. */
export const Single = {
  args: {...base, label: "Referral letter", field: "referral", value: at("/form/referral"), multiple: false, maxFiles: undefined},
  parameters: {data: {form: {referral: []}, errors: {}}},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [file("referral-letter.pdf", "application/pdf", 86_000)]);
    await waitFor(() => expect(rows(surface)).toHaveLength(1));
  },
};

export const LongText = {
  args: {
    ...base,
    label: "Every document that supports the claim that the certificate and the contract name the same group of companies",
    hint: "Documents must be signed and dated, and each must name the legal entity as it is written on the contract. PDF or text only.",
    texts: {...texts, choose: "Add the supporting documents from your computer", drop: "or drag them from another window and drop them on this area"},
  },
  parameters: {data: data()},
  play: async ({canvasElement}) => {
    const surface = await choose(canvasElement, [
      file("Averyveryverylongunbrokenreferencenumber-0000000000000001042-certificate-of-incorporation-signed.pdf", "application/pdf", 86_000),
      file("a-very-long-file-name-with-many-words-that-should-wrap-or-be-cut-at-the-edge-of-the-row.txt", "text/plain", 3_000),
    ]);
    await waitFor(() => expect(rows(surface)).toHaveLength(2));
  },
};

export const Narrow = {args: LongText.args, parameters: {...LongText.parameters, width: 360}, play: LongText.play};
