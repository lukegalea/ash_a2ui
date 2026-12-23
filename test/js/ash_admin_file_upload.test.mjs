// The admin catalog's fileUpload (3.41), drawn from the encoder's own output
// (test/fixtures/file_upload/surface.json, pinned by upload_test.exs): each
// file checked on its own as it is chosen, the chosen files listed with
// their kind and size, Preview in a drawer, Remove at once, the files kept
// in the upload store across a redraw, and the hook sending them with the
// form's submit.

import test from "node:test";
import assert from "node:assert/strict";

import {admin, mergedCatalog} from "./catalogs.mjs";
import {mountHook, sent} from "./harness.mjs";
import {readJson} from "./support.mjs";
import {
  accepts,
  addFiles,
  checkFile,
  chosenFiles,
  describe as describeFiles,
  fileIcon,
  forgetFiles,
  kindText,
  sizeText,
  sortChosen,
  uploadKey,
} from "../../priv/js/ash_a2ui_uploads.js";

const fixture = readJson("test/fixtures/file_upload/surface.json");
const component = fixture.components[0];
const SURFACE = "packet";
const KEY = uploadKey(SURFACE, "attachments");

const pdf = (name = "a.pdf", size = 10) => new File(["x".repeat(size)], name, {type: "application/pdf"});
const text = (name = "notes.txt", size = 10) => new File(["x".repeat(size)], name, {type: "text/plain"});
const exe = () => new File(["x"], "setup.exe", {type: "application/x-msdownload"});

async function settle() {
  for (let i = 0; i < 5; i++) await new Promise((resolve) => setTimeout(resolve, 0));
}

function deep(root, selector) {
  const found = root.querySelector(selector);
  if (found) return found;
  for (const node of root.querySelectorAll("*")) {
    const inner = node.shadowRoot && deep(node.shadowRoot, selector);
    if (inner) return inner;
  }
  return null;
}

async function mount({uploads = []} = {}) {
  const hook = mountHook({catalogs: [mergedCatalog, admin]});
  hook.upload = (name, files) => uploads.push({name, files: [...files]});
  hook.processMessages([
    {
      version: "1.0",
      createSurface: {
        surfaceId: SURFACE,
        catalogId: admin.id,
        components: [{id: "root", component: "Column", children: [component.id]}, component],
        dataModel: {...structuredClone(fixture.dataModel), ui: {feedback: {kind: "", message: ""}}},
      },
    },
  ]);
  const surface = document.createElement("a2ui-surface");
  document.body.replaceChildren(surface);
  surface.surface = hook.processor.getSurface(SURFACE);
  await settle();
  const element = deep(surface, "ash-admin-file-upload");
  assert.ok(element, "the field renders");
  const dataModel = hook.processor.getSurface(SURFACE).dataModel;
  return {hook, element, root: element.renderRoot, dataModel, uploads};
}

test.beforeEach(() => forgetFiles(() => true));

// --- the pure helpers -------------------------------------------------------

test("a file is taken by its extension, its type or a type family", () => {
  assert.equal(accepts([".pdf", "text/plain"], pdf()), true);
  assert.equal(accepts([".pdf"], new File(["x"], "A.PDF", {type: ""})), true);
  assert.equal(accepts(["text/plain"], text()), true);
  assert.equal(accepts(["image/*"], new File(["x"], "p.png", {type: "image/png"})), true);
  assert.equal(accepts([".pdf", "text/plain"], exe()), false);
  assert.equal(accepts([], exe()), true);
});

test("each file is checked on its own: type, size, then how many", () => {
  const spec = {accept: [".pdf"], maxFileSize: 100, maxFiles: 2, multiple: true};
  assert.equal(checkFile(spec, pdf()), null);
  assert.equal(checkFile(spec, exe()), "notAccepted");
  assert.equal(checkFile(spec, pdf("big.pdf", 101)), "tooLarge");
  assert.equal(checkFile(spec, pdf(), 2), "tooMany");

  const {taken, refused} = sortChosen(spec, [pdf("one.pdf"), exe(), pdf("big.pdf", 500), pdf("two.pdf"), pdf("three.pdf")]);
  assert.deepEqual(taken.map((file) => file.name), ["one.pdf", "two.pdf"]);
  assert.deepEqual(
    refused.map(({file, problem}) => [file.name, problem]),
    [
      ["setup.exe", "notAccepted"],
      ["big.pdf", "tooLarge"],
      ["three.pdf", "tooMany"],
    ],
  );
});

test("a single-file field takes the last good file", () => {
  const {taken} = sortChosen({accept: [], multiple: false}, [pdf("one.pdf"), pdf("two.pdf")]);
  assert.deepEqual(taken.map((file) => file.name), ["two.pdf"]);
});

test("sizes, kinds and icons read as the server writes them", () => {
  assert.equal(sizeText(512), "512 B");
  assert.equal(sizeText(86_000), "86 KB");
  assert.equal(sizeText(1_200_000), "1.2 MB");
  assert.equal(sizeText(100_000_000), "100 MB");
  assert.equal(kindText(pdf("Site map.PDF")), "PDF");
  assert.equal(fileIcon(pdf()), "file_pdf");
  assert.equal(fileIcon(new File(["x"], "scope.docx", {type: ""})), "file_doc");
  assert.equal(fileIcon(new File(["x"], "p.png", {type: "image/png"})), "file_image");
  assert.equal(fileIcon(exe()), "file");
});

// --- the element ------------------------------------------------------------

const rows = (root) => [...root.querySelectorAll("[data-a2ui-upload-file]")];

test("draws the drop zone in the server's words", async () => {
  const {root} = await mount();
  const zone = root.querySelector("[data-a2ui-upload-zone]");
  assert.match(zone.textContent, /Add documents/);
  assert.match(zone.textContent, /or drag and drop them here/);
  assert.match(zone.textContent, /PDF or text, up to 1 KB each/);
  const input = root.querySelector("[data-a2ui-upload-input]");
  assert.equal(input.getAttribute("accept"), ".pdf,text/plain");
  assert.equal(input.multiple, true);
  assert.equal(rows(root).length, 0);
});

test("a chosen file is listed with its kind and size, and its description written to the form", async () => {
  const {element, root, dataModel} = await mount();
  element.choose([pdf("Certificate.pdf", 120), text("notes.txt", 86)]);
  await settle();

  assert.deepEqual(rows(root).map((row) => row.querySelector(".file-name").textContent), ["Certificate.pdf", "notes.txt"]);
  assert.match(rows(root)[0].querySelector(".file-meta").textContent, /PDF · 120 B/);
  assert.match(rows(root)[1].querySelector(".file-meta").textContent, /TXT · 86 B/);

  const value = dataModel.get("/form/attachments");
  assert.deepEqual(
    value.map(({name, type, size}) => [name, type, size]),
    [
      ["Certificate.pdf", "application/pdf", 120],
      ["notes.txt", "text/plain", 86],
    ],
  );
  assert.deepEqual(value.map(({id}) => id), chosenFiles(KEY).map(({id}) => id));
});

test("a refused file shows its own error and the others are kept", async () => {
  const {element, root, dataModel} = await mount();
  element.choose([pdf("good.pdf")]);
  await settle();
  element.choose([exe(), pdf("big.pdf", 2000), text("fine.txt")]);
  await settle();

  const refused = [...root.querySelectorAll("[data-a2ui-upload-refused]")];
  assert.deepEqual(
    refused.map((row) => [row.querySelector(".file-name").textContent, row.querySelector(".file-error").textContent]),
    [
      ["setup.exe", "This file type isn't accepted."],
      ["big.pdf", "This file is larger than 1 KB."],
    ],
  );
  assert.deepEqual(rows(root).map((row) => row.querySelector(".file-name").textContent), ["good.pdf", "fine.txt"]);
  assert.equal(dataModel.get("/form/attachments").length, 2);
  assert.ok(root.querySelector("[data-a2ui-upload-zone]").hasAttribute("data-invalid"));

  // one too many: the field takes three
  element.choose([pdf("third.pdf"), pdf("fourth.pdf")]);
  await settle();
  assert.equal(rows(root).length, 3);
  assert.match(root.querySelector("[data-a2ui-upload-refused]").textContent, /Only 3 files can be attached\./);

  // dismissing a refused file leaves the chosen ones alone
  root.querySelector("[data-a2ui-upload-refused] [data-a2ui-upload-remove]").click();
  await settle();
  assert.equal(root.querySelectorAll("[data-a2ui-upload-refused]").length, 0);
  assert.equal(rows(root).length, 3);
});

test("Remove takes a file off at once", async () => {
  const {element, root, dataModel} = await mount();
  element.choose([pdf("one.pdf"), pdf("two.pdf")]);
  await settle();
  rows(root)[0].querySelector("[data-a2ui-upload-remove]").click();
  await settle();
  assert.deepEqual(rows(root).map((row) => row.querySelector(".file-name").textContent), ["two.pdf"]);
  assert.deepEqual(dataModel.get("/form/attachments").map(({name}) => name), ["two.pdf"]);
  assert.equal(chosenFiles(KEY).length, 1);
});

test("Preview opens the file in a drawer, and Close or Escape shuts it", async () => {
  const urls = [];
  const revoked = [];
  const {createObjectURL, revokeObjectURL} = URL;
  URL.createObjectURL = (file) => {
    urls.push(file.name);
    return `about:blank#${file.name}`;
  };
  URL.revokeObjectURL = (url) => revoked.push(url);
  try {
    const {element, root} = await mount();
    // a file whose type the browser does not know is not shown
    element.choose([pdf("one.pdf"), new File(["x"], "scan.pdf", {type: ""})]);
    await settle();

    rows(root)[0].querySelector("[data-a2ui-upload-preview]").click();
    await settle();
    const drawer = root.querySelector("[data-a2ui-upload-drawer]");
    assert.ok(drawer, "the drawer opens");
    assert.equal(drawer.getAttribute("role"), "dialog");
    assert.equal(drawer.querySelector(".drawer-title").textContent, "one.pdf");
    assert.equal(drawer.querySelector("iframe").getAttribute("src"), "about:blank#one.pdf");
    assert.deepEqual(urls, ["one.pdf"]);

    drawer.querySelector(".drawer-close").click();
    await settle();
    assert.equal(root.querySelector("[data-a2ui-upload-drawer]"), null);
    assert.deepEqual(revoked, ["about:blank#one.pdf"]);

    // a file the browser cannot show says so
    rows(root)[1].querySelector("[data-a2ui-upload-preview]").click();
    await settle();
    assert.match(root.querySelector("[data-a2ui-upload-no-preview]").textContent, /This file can't be shown here\./);
    root
      .querySelector("[data-a2ui-upload-drawer]")
      .dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}));
    await settle();
    assert.equal(root.querySelector("[data-a2ui-upload-drawer]"), null);
  } finally {
    URL.createObjectURL = createObjectURL;
    URL.revokeObjectURL = revokeObjectURL;
  }
});

test("the files outlive the surface: a page drawn again finds them", async () => {
  const first = await mount();
  first.element.choose([pdf("kept.pdf")]);
  await settle();

  // a live navigation away and back draws a new surface, its /form empty
  const again = await mount();
  assert.deepEqual(rows(again.root).map((row) => row.querySelector(".file-name").textContent), ["kept.pdf"]);
  assert.deepEqual(again.dataModel.get("/form/attachments").map(({name}) => name), ["kept.pdf"]);
});

test("the field's error shows under the zone", async () => {
  const {root, dataModel} = await mount();
  dataModel.set("/errors/attachments", "big.pdf: This file is larger than 1 KB.");
  await settle();
  assert.match(root.querySelector(".error").textContent, /big\.pdf: This file is larger than 1 KB\./);
});

// --- the hook ---------------------------------------------------------------

const submitCall = (functionCallId, surfaceId = SURFACE) => ({
  version: "1.0",
  callAgentFunction: {
    surfaceId,
    functionCallId,
    callFunction: {"@call": "ashAction", catalogId: "x", args: {name: "submit_form", context: {values: {}}}},
  },
});

test("a submit hands the files to the upload inputs and goes after them", async () => {
  const {hook, uploads} = await mount();
  addFiles(KEY, [pdf("one.pdf"), pdf("two.pdf")]);
  addFiles(uploadKey(SURFACE, "cover"), [text("cover.txt")]);
  addFiles(uploadKey("elsewhere", "attachments"), [pdf("other.pdf")]);

  hook.send(submitCall("call-1"));
  const [message] = sent(hook);
  assert.deepEqual(message._uploads, {attachments: 2, cover: 1});
  assert.deepEqual(
    uploads.map(({name, files}) => [name, files.map((file) => file.name)]),
    [
      ["attachments", ["one.pdf", "two.pdf"]],
      ["cover", ["cover.txt"]],
    ],
  );
});

test("a carried document's submit (3.43) sends the page's files too", async () => {
  const {hook, uploads} = await mount();
  addFiles(KEY, [pdf("one.pdf")]);
  const call = submitCall("call-1");
  call.callAgentFunction.callFunction.args = {name: "document_submit", context: {document: "agreement", draft: {}}};
  hook.send(call);
  assert.deepEqual(sent(hook)[0]._uploads, {attachments: 1});
  assert.deepEqual(
    uploads.map(({name, files}) => [name, files.map((file) => file.name)]),
    [["attachments", ["one.pdf"]]],
  );
});

test("a submit without files, and any other call, goes as it is", async () => {
  const {hook, uploads} = await mount();
  hook.send(submitCall("call-1"));
  addFiles(KEY, [pdf()]);
  const other = submitCall("call-2");
  other.callAgentFunction.callFunction.args.name = "wizard_next";
  hook.send(other);
  assert.equal(sent(hook)[0]._uploads, undefined);
  assert.equal(sent(hook)[1]._uploads, undefined);
  assert.equal(uploads.length, 0);
});

test("a successful submit forgets the surface's files; a refused one keeps them", async () => {
  const {hook} = await mount();
  addFiles(KEY, [pdf()]);
  hook.send(submitCall("call-1"));
  hook.processMessages([{version: "1.0", agentFunctionResponse: {functionCallId: "call-1", error: {code: "VALIDATION_FAILED", message: "no"}}}]);
  assert.equal(chosenFiles(KEY).length, 1);

  hook.send(submitCall("call-2"));
  hook.processMessages([{version: "1.0", agentFunctionResponse: {functionCallId: "call-2", value: {kind: "success"}}}]);
  assert.equal(chosenFiles(KEY).length, 0);
});

test("describe writes what the server's value shape says", () => {
  const [entry] = addFiles("s/f", [pdf("x.pdf", 3)]);
  assert.deepEqual(describeFiles([entry]), [{id: entry.id, name: "x.pdf", type: "application/pdf", size: 3}]);
});
