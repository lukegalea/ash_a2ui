import {expect, waitFor} from "storybook/test";

import {
  at,
  basic,
  componentMessages,
  componentMeta,
  deepElements,
  drawn,
  renderMessages,
  textOf,
} from "../../support/surface.js";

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

// A viewer only sits in a document pane, which draws it beside the sections. The stories hand the viewer's props to a
// pane that is already shown, with one small section beside it.
const PANE = {
  pane: "referral",
  label: "Show referral",
  document: at("/detail/appointment/_document_referral"),
  shown: at("/ui/documents/referral/shown"),
  selected: at("/ui/documents/referral/selected"),
  regionHref: "#document=",
  toggleAction: {name: "document_pane", context: {pane: "referral"}},
  viewer: "viewer",
  children: ["sections"],
};

const defined = (props) => Object.fromEntries(Object.entries(props).filter(([, value]) => value !== undefined));

export default {
  title: "Catalog/documentViewer",
  ...componentMeta("documentViewer"),
  render: ({onAction, ...props}, {parameters}) =>
    renderMessages(
      componentMessages("documentPane", PANE, {
        wrap: "page",
        data: parameters.data,
        children: [
          basic("sections", "Column", {children: ["reason"]}),
          {id: "reason", component: "fieldDisplay", label: "Reason for visit", value: at("/detail/appointment/reason")},
          {id: "viewer", component: "documentViewer", ...defined(props)},
        ],
      }),
      {onAction, width: parameters.width},
    ),
};

// The pages load pdf.js and the file first, which takes longer than `find` waits.
async function inViewer(surface, selector) {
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
  {id: "stamp", label: "Stamp", page: 2, x: 0.7, y: 0.87, width: 0.2, height: 0.04, state: "empty"},
];

const model = (selected = null, regions = REGIONS, document = {}) => ({
  detail: {
    appointment: {
      id: "appointment-17",
      reason: "Annual checkup, no concerns reported",
      _document_referral: {fileName: "referral.pdf", src: PDF, regions, ...document},
    },
  },
  ui: {documents: {referral: {shown: true, selected}}},
});

const VIEWER = {
  src: at("/detail/appointment/_document_referral/src"),
  fileName: at("/detail/appointment/_document_referral/fileName"),
  regions: at("/detail/appointment/_document_referral/regions"),
  selected: at("/ui/documents/referral/selected"),
  regionAction: {name: "document_region", context: {pane: "referral"}},
  strings: STRINGS,
};

/** Two pages, each region outlined in the state the server sent. */
export const Pages = {
  args: VIEWER,
  parameters: {data: model()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await inViewer(surface, "[data-status='ready']");
    await expect(await inViewer(surface, "[data-region='title']")).toHaveAttribute("data-state", "pending");
    await expect(await inViewer(surface, "[data-region='reason']")).toHaveAttribute("data-state", "reviewed");
    await expect(await inViewer(surface, "[data-region='stamp']")).toHaveAttribute("data-state", "empty");
  },
};

/** The selected region is drawn selected, or reviewed-selected once it is reviewed. */
export const SelectedRegion = {
  args: VIEWER,
  parameters: {data: model("reason", REGIONS.map((region) => (region.id === "title" ? {...region, state: "linked"} : region)))},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await expect(await inViewer(surface, "[data-region='reason']")).toHaveAttribute("data-state", "reviewed-selected");
    await expect(await inViewer(surface, "[data-region='title']")).toHaveAttribute("data-state", "linked");
  },
};

/**
 * 3.93: a value the application wrote into the document is placed: outlined in a neutral border, with no fill, and
 * named as placed. Selected it keeps that look with the focus border.
 */
export const PlacedRegion = {
  args: {...VIEWER, strings: {...STRINGS, placed: "Placed in the document"}},
  parameters: {
    data: model(
      "status",
      REGIONS.map((region) => (region.id === "title" || region.id === "status" ? {...region, state: "placed"} : region)),
    ),
  },
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await inViewer(surface, "[data-status='ready']");
    const title = await inViewer(surface, "[data-region='title']");
    await expect(title).toHaveAttribute("data-state", "placed");
    await expect(title).toHaveAttribute("aria-label", "Title, Placed in the document");
    await expect(getComputedStyle(title).backgroundColor).toBe("rgba(0, 0, 0, 0)");
    await expect(await inViewer(surface, "[data-region='status']")).toHaveAttribute("data-state", "placed-selected");
  },
};

/** Activating a region selects it and sends the region action with its id. */
export const ActivateRegion = {
  args: VIEWER,
  parameters: {data: model()},
  play: async ({canvasElement, args}) => {
    const surface = await drawn(canvasElement);
    (await inViewer(surface, "[data-region='title']")).click();
    await waitFor(() =>
      expect(args.onAction).toHaveBeenCalledWith({name: "document_region", context: {pane: "referral", regionId: "title"}}),
    );
    await expect(await inViewer(surface, "[data-region='title']")).toHaveAttribute("data-state", "selected");
  },
};

/** Page and zoom controls. */
export const Controls = {
  args: VIEWER,
  parameters: {data: model()},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await inViewer(surface, "[data-status='ready']");
    const button = (label) => deepElements(surface).find((element) => element.matches("[data-am-button]") && textOf(element).includes(label));
    const info = await inViewer(surface, "[data-role='page-info']");
    await expect(textOf(info)).toBe("1 of 2");
    await waitFor(() => expect(button("Next page")).toBeTruthy());
    button("Next page").click();
    await waitFor(() => expect(textOf(info)).toBe("2 of 2"));
    const zoom = await inViewer(surface, "[data-role='zoom']");
    const before = textOf(zoom);
    button("Zoom in").click();
    await waitFor(() => expect(textOf(zoom)).not.toBe(before));
  },
};

/** A document with no regions: the pages alone. */
export const NoRegions = {
  args: VIEWER,
  parameters: {data: model(null, [])},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await inViewer(surface, "[data-status='ready']");
    await expect(deepElements(surface).filter((element) => element.matches("[data-region]"))).toHaveLength(0);
  },
};

/** The file cannot be opened, so the viewer says so in its place. */
export const Failed = {
  args: VIEWER,
  parameters: {data: model(null, REGIONS, {src: "data:application/pdf;base64,bm90IGEgZG9jdW1lbnQ="})},
  play: async ({canvasElement}) => {
    const surface = await drawn(canvasElement);
    await inViewer(surface, "[data-status='failed']");
    await expect(textOf(surface)).toContain("This document can't be shown here.");
  },
};

export const LongText = {
  args: VIEWER,
  parameters: {
    data: model(
      "reason",
      REGIONS.map((region) => ({
        ...region,
        label:
          region.id === "reason"
            ? "Reason for the visit as the referring clinic wrote it, referencereferencereferencereference-0000000000000001042"
            : `${region.label} as the receiving clinic read it on the second round of review`,
      })),
      {fileName: "referral-letter-signed-second-round-clinic-reply-averyveryveryverylongunbrokenfilename-0000000042.pdf"},
    ),
  },
};

export const Narrow = {args: VIEWER, parameters: {data: model("status"), width: 360}};
