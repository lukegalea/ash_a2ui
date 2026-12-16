// Builds the two shipped catalogs against the pinned @a2ui runtime, in
// happy-dom: the merged basic catalog (createAshA2uiCatalog) and the admin
// catalog over it (createAshAdminCatalog), as a host bundle would.

import {register} from "node:module";
import "./dom.mjs";

register("./resolve_hooks.mjs", import.meta.url);

const lit = await import("lit");
const litRepeat = await import("lit/directives/repeat.js");
const {A2uiLitElement, A2uiController} = await import("@a2ui/lit");
const basic = await import("@a2ui/web_core/catalogs/basic/v1");
export const webCore = await import("@a2ui/web_core");

export const ashCatalog = await import("../../priv/js/ash_a2ui_catalog.js");
export const adminCatalog = await import("../../priv/js/ash_admin_catalog.js");

const deps = {
  basicCatalog: basic.basicCatalog,
  ChoicePickerApi: basic.ChoicePickerApi,
  ColumnApi: basic.ColumnApi,
  A2uiLitElement,
  A2uiController,
  lit: {html: lit.html, css: lit.css, nothing: lit.nothing, repeat: litRepeat.repeat},
};

export const basicCatalog = basic.basicCatalog;
export const mergedCatalog = ashCatalog.createAshA2uiCatalog(deps);
// pdf.js stands in as the engine a test puts on `globalThis.__testPdfEngine`
// (the document viewer loads it only when a viewer opens a document).
export const pdfLoads = {count: 0};
const loadPdf = async () => {
  pdfLoads.count += 1;
  return globalThis.__testPdfEngine;
};
export const admin = adminCatalog.createAshAdminCatalog({
  ...deps,
  basicCatalog: mergedCatalog,
  loadPdf,
  // ash_a2ui_graph.js, as a test puts it there.
  loadGraph: async () => globalThis.__testGraphEngine,
  // A host's own buttons, as a test puts them there; without, the stock ones.
  renderActionButton: (opts) => globalThis.__testRenderActionButton?.(opts),
});
