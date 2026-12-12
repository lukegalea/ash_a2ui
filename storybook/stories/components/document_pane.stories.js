import {expect, waitFor} from "storybook/test";

import {at, basic, componentMeta, deepElements, drawn, find, textOf} from "../../support/surface.js";

// The pages load pdf.js and the file first, which takes longer than `find` waits.
async function page(surface, selector) {
  let match;
  await waitFor(
    () => {
      match = deepElements(surface).find((element) => element.matches(selector));
      expect(match, `no ${selector}`).toBeTruthy();
    },
    {timeout: 15000},
  );
  return match;
}

// A two-page sample letter, small enough to sit in the story as a data: URI.
const PDF =
  "data:application/pdf;base64," +
  "JVBERi0xLjcKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgL01hcmtJbmZvIDw8IC9NYXJrZWQgdHJ1ZSA+" +
  "PiAvU3RydWN0VHJlZVJvb3QgOCAwIFIgL0xhbmcgKGVuLVVTKSA+PgplbmRvYmoKMiAwIG9iago8PCAvVHlwZSAvUGFnZXMgL0tp" +
  "ZHMgWzMgMCBSIDQgMCBSXSAvQ291bnQgMiA+PgplbmRvYmoKMyAwIG9iago8PCAvVHlwZSAvUGFnZSAvUGFyZW50IDIgMCBSIC9N" +
  "ZWRpYUJveCBbMCAwIDYxMiA3OTJdIC9Db250ZW50cyA1IDAgUiAvU3RydWN0UGFyZW50cyAwIC9SZXNvdXJjZXMgPDwgL0ZvbnQg" +
  "PDwgL0YxIDcgMCBSID4+ID4+ID4+CmVuZG9iago0IDAgb2JqCjw8IC9UeXBlIC9QYWdlIC9QYXJlbnQgMiAwIFIgL01lZGlhQm94" +
  "IFswIDAgNjEyIDc5Ml0gL0NvbnRlbnRzIDYgMCBSIC9TdHJ1Y3RQYXJlbnRzIDEgL1Jlc291cmNlcyA8PCAvRm9udCA8PCAvRjEg" +
  "NyAwIFIgPj4gPj4gPj4KZW5kb2JqCjUgMCBvYmoKPDwgL0xlbmd0aCAxODkgPj4Kc3RyZWFtCi9IMSA8PC9NQ0lEIDA+PiBCREMg" +
  "QlQgL0YxIDE0IFRmIDYxLjIgNjE3IFRkIChSZWZlcnJhbCBmb3IgQ2hlY2t1cCkgVGogRVQgRU1DCi9QIDw8L01DSUQgMT4+IEJE" +
  "QyBCVCAvRjEgMTIgVGYgNjEuMiA1NzIgVGQgKFJlYXNvbiBmb3IgdmlzaXQ6IGFubnVhbCBjaGVja3VwLCBubyBjb25jZXJucyBy" +
  "ZXBvcnRlZC4pIFRqIEVUIEVNQwplbmRzdHJlYW0KZW5kb2JqCjYgMCBvYmoKPDwgL0xlbmd0aCAyNDkgPj4Kc3RyZWFtCi9QIDw8" +
  "L01DSUQgMD4+IEJEQyBCVCAvRjEgMTIgVGYgMzA2LjAgNDYzIFRkIChTdGF0dXM6IHNjaGVkdWxlZCkgVGogRVQgRU1DCi9QIDw8" +
  "L01DSUQgMT4+IEJEQyBCVCAvRjEgMTIgVGYgNjEuMiAzOTIgVGQgKFRoZSBjbGluaWMgY29uZmlybXMgdGhlIHZpc2l0IG9uIHRo" +
  "ZSBzdGFtcCBiZWxvdy4pIFRqIEVUIEVNQwovUCA8PC9NQ0lEIDI+PiBCREMgQlQgL0YxIDEyIFRmIDQyOC40IDkyIFRkIChDbGlu" +
  "aWMgc3RhbXApIFRqIEVUIEVNQwplbmRzdHJlYW0KZW5kb2JqCjcgMCBvYmoKPDwgL1R5cGUgL0ZvbnQgL1N1YnR5cGUgL1R5cGUx" +
  "IC9CYXNlRm9udCAvSGVsdmV0aWNhIC9FbmNvZGluZyAvV2luQW5zaUVuY29kaW5nID4+CmVuZG9iago4IDAgb2JqCjw8IC9UeXBl" +
  "IC9TdHJ1Y3RUcmVlUm9vdCAvSyA5IDAgUiAvUGFyZW50VHJlZSAxMCAwIFIgL1BhcmVudFRyZWVOZXh0S2V5IDIgPj4KZW5kb2Jq" +
  "CjkgMCBvYmoKPDwgL1R5cGUgL1N0cnVjdEVsZW0gL1MgL0RvY3VtZW50IC9QIDggMCBSIC9LIFsxMSAwIFIgMTIgMCBSIDEzIDAg" +
  "UiAxNCAwIFIgMTUgMCBSXSA+PgplbmRvYmoKMTAgMCBvYmoKPDwgL051bXMgWzAgWzExIDAgUiAxMiAwIFJdIDEgWzEzIDAgUiAx" +
  "NCAwIFIgMTUgMCBSXV0gPj4KZW5kb2JqCjExIDAgb2JqCjw8IC9UeXBlIC9TdHJ1Y3RFbGVtIC9TIC9IMSAvUCA5IDAgUiAvUGcg" +
  "MyAwIFIgL0sgMCA+PgplbmRvYmoKMTIgMCBvYmoKPDwgL1R5cGUgL1N0cnVjdEVsZW0gL1MgL1AgL1AgOSAwIFIgL1BnIDMgMCBS" +
  "IC9LIDEgPj4KZW5kb2JqCjEzIDAgb2JqCjw8IC9UeXBlIC9TdHJ1Y3RFbGVtIC9TIC9QIC9QIDkgMCBSIC9QZyA0IDAgUiAvSyAw" +
  "ID4+CmVuZG9iagoxNCAwIG9iago8PCAvVHlwZSAvU3RydWN0RWxlbSAvUyAvUCAvUCA5IDAgUiAvUGcgNCAwIFIgL0sgMSA+Pgpl" +
  "bmRvYmoKMTUgMCBvYmoKPDwgL1R5cGUgL1N0cnVjdEVsZW0gL1MgL1AgL1AgOSAwIFIgL1BnIDQgMCBSIC9LIDIgPj4KZW5kb2Jq" +
  "CnhyZWYKMCAxNgowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMDkgMDAwMDAgbiAKMDAwMDAwMDEyMyAwMDAwMCBuIAowMDAw" +
  "MDAwMTg2IDAwMDAwIG4gCjAwMDAwMDAzMjkgMDAwMDAgbiAKMDAwMDAwMDQ3MiAwMDAwMCBuIAowMDAwMDAwNzEyIDAwMDAwIG4g" +
  "CjAwMDAwMDEwMTIgMDAwMDAgbiAKMDAwMDAwMTEwOSAwMDAwMCBuIAowMDAwMDAxMjAxIDAwMDAwIG4gCjAwMDAwMDEzMDIgMDAw" +
  "MDAgbiAKMDAwMDAwMTM3NSAwMDAwMCBuIAowMDAwMDAxNDQ2IDAwMDAwIG4gCjAwMDAwMDE1MTYgMDAwMDAgbiAKMDAwMDAwMTU4" +
  "NiAwMDAwMCBuIAowMDAwMDAxNjU2IDAwMDAwIG4gCnRyYWlsZXIKPDwgL1NpemUgMTYgL1Jvb3QgMSAwIFIgPj4Kc3RhcnR4cmVm" +
  "CjE3MjYKJSVFT0YK";

export default {title: "Catalog/documentPane", ...componentMeta("documentPane", {parameters: {wrap: "page"}})};

const STRINGS = {
  empty: "Not found in the document",
  failed: "This document can't be shown here.",
  loading: "Opening the document",
  nextPage: "Next page",
  pageLabel: "Page %{page} of %{count}",
  pageOf: "%{page} of %{count}",
  pending: "Not reviewed",
  previousPage: "Previous page",
  reviewed: "Reviewed",
  zoomIn: "Zoom in",
  zoomOut: "Zoom out",
};

const REGIONS = [
  {id: "title", label: "Title", page: 1, x: 0.1, y: 0.2, width: 0.3, height: 0.03, state: "pending"},
  {id: "reason", label: "Reason", page: 1, x: 0.1, y: 0.265, width: 0.6, height: 0.03, state: "reviewed"},
  {id: "status", label: "Status", page: 2, x: 0.5, y: 0.4, width: 0.25, height: 0.03, state: "pending"},
  {id: "stamp", page: 2, x: 0.7, y: 0.87, width: 0.2, height: 0.04, state: "empty"},
];

const review = (id, page, state, stateLabel) => ({
  href: `#document=${id}`,
  page,
  pageLabel: `p. ${page}`,
  state,
  stateLabel,
  boxes: [REGIONS.find((region) => region.id === id)].map(({x, y, width, height}) => ({page, x, y, width, height})),
});

const record = (extra = {}, document = {fileName: "referral.pdf", src: PDF, regions: REGIONS}) => ({
  detail: {
    appointment: {
      id: "appointment-17",
      title: "Annual checkup",
      status: "scheduled",
      reason: "Annual checkup, no concerns reported",
      _review_title: review("title", 1, "pending", "Not reviewed"),
      _review_reason: review("reason", 1, "reviewed", "Reviewed"),
      _review_status: review("status", 2, "pending", "Not reviewed"),
      _document_referral: document,
      ...extra,
    },
  },
});

const model = (shown, selected = null, extra, document) => ({
  ...record(extra, document),
  ui: {documents: {referral: {shown, selected}}},
});

const field = (id, label, name) =>
  ({id, component: "fieldDisplay", label, value: at(`/detail/appointment/${name}`), review: at(`/detail/appointment/_review_${name}`)});

const viewer = (extra = {}) => ({
  id: "viewer",
  component: "documentViewer",
  src: at("/detail/appointment/_document_referral/src"),
  fileName: at("/detail/appointment/_document_referral/fileName"),
  regions: at("/detail/appointment/_document_referral/regions"),
  selected: at("/ui/documents/referral/selected"),
  regionAction: {name: "document_region", context: {pane: "referral"}},
  strings: STRINGS,
  ...extra,
});

const sections = (fields = [field("f_title", "Title", "title"), field("f_reason", "Reason for visit", "reason"), field("f_status", "Status", "status")]) => [
  basic("sections", "Column", {children: fields.map((item) => item.id)}),
  ...fields,
  viewer(),
];

const PANE = {
  pane: "referral",
  label: "Show referral",
  description: "Read-only, for checking values",
  document: at("/detail/appointment/_document_referral"),
  shown: at("/ui/documents/referral/shown"),
  selected: at("/ui/documents/referral/selected"),
  regionHref: "#document=",
  toggleAction: {name: "document_pane", context: {pane: "referral"}},
  viewer: "viewer",
  children: ["sections"],
};

/** Hidden: the sections alone, and the switch that brings the document beside them. */
export const Hidden = {
  args: PANE,
  parameters: {data: model(false), children: sections()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(await find(surface, "input[role='switch']")).not.toBeChecked();
    await expect(textOf(surface)).not.toContain("referral.pdf");
  },
};

/** Shown: the sections beside the pages, each region outlined in its state. */
export const Shown = {
  args: PANE,
  parameters: {data: model(true), children: sections(), width: 1100},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await page(surface, "[data-status='ready']");
    await expect(await page(surface, "[data-region='title']")).toHaveAttribute("data-state", "pending");
    await expect(await page(surface, "[data-region='reason']")).toHaveAttribute("data-state", "reviewed");
  },
};

/** A person went to a value's region, so the viewer draws it selected. */
export const RegionSelected = {
  args: PANE,
  parameters: {data: model(true, "status"), children: sections(), width: 1100},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(await page(surface, "[data-region='status']")).toHaveAttribute("data-state", "selected");
  },
};

/** The record has no document: no switch, and the sections as they are. */
export const NoDocument = {
  args: PANE,
  parameters: {
    data: {...record({}, null), ui: {documents: {referral: {shown: false, selected: null}}}},
    children: sections(),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(surface.querySelector("input[role='switch']")).toBeNull();
    await expect(textOf(surface)).toContain("Reason for visit");
  },
};

/** The switch writes shown at once and sends the toggle action with it. */
export const Toggle = {
  args: PANE,
  parameters: {data: model(false), children: sections()},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    (await find(surface, "input[role='switch']")).click();
    await find(surface, "[data-role='document']");
    await waitFor(() =>
      expect(args.onAction).toHaveBeenCalledWith({name: "document_pane", context: {pane: "referral", shown: true}}),
    );
  },
};

/** A page tag on a value opens the hidden pane at its region. */
export const OpensAtRegion = {
  args: PANE,
  parameters: {data: model(false), children: sections()},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    (await find(surface, "a.field-review-page")).click();
    await find(surface, "[data-role='document']");
    await waitFor(() =>
      expect(args.onAction).toHaveBeenCalledWith({name: "document_region", context: {pane: "referral", regionId: "title"}}),
    );
    await expect(await page(surface, "[data-region='title']")).toHaveAttribute("data-state", "selected");
  },
};

export const LongText = {
  args: {
    ...PANE,
    label: "Show the signed referral letter that the receiving clinic sent back after the first review",
    description:
      "Read-only. The letter is the version the clinic sent on the second round, and it replaces every earlier copy " +
      "of the same referral in this record.",
  },
  parameters: {
    data: model(true, null, {
      reason:
        "Follow-up for a long running condition that was first noted at the previous visit and has been reviewed " +
        "since by two different specialists, referencereferencereferencereferencereference-0000000000000001042",
    }, {
      fileName: "referral-letter-signed-second-round-clinic-reply-averyveryveryverylongunbrokenfilename-0000000042.pdf",
      src: PDF,
      regions: REGIONS,
    }),
    children: sections(),
    width: 1100,
  },
};

export const Narrow = {
  args: {...PANE, label: "Show the signed referral letter from the receiving clinic"},
  parameters: {data: model(true), children: sections(), width: 360},
};
