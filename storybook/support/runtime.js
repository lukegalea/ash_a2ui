// The renderer a host runs, built once for every story: the stock basic catalog, the merged catalog over it
// (createAshA2uiCatalog) and the admin catalog over that (createAshAdminCatalog), each given the same Lit. A story
// therefore draws what a host draws. The LiveView hook is left out: there is no server here.

import "@a2ui/lit";
import {A2uiController, A2uiLitElement} from "@a2ui/lit";
import {renderMarkdown} from "@a2ui/markdown-it";
import {Catalog, MessageProcessor} from "@a2ui/web_core";
import {basicCatalog, ChoicePickerApi, ColumnApi, Context} from "@a2ui/web_core/catalogs/basic/v1";
import {ContextProvider} from "@lit/context";
import {css, html, nothing} from "lit";

import {createAshA2uiCatalog} from "../../priv/js/ash_a2ui_catalog.js";
import {createAshFunctionCatalog} from "../../priv/js/ash_a2ui_protocol.js";
import {createAshAdminCatalog} from "../../priv/js/ash_admin_catalog.js";

const deps = {ChoicePickerApi, ColumnApi, A2uiLitElement, A2uiController, lit: {html, css, nothing}};

export const ashCatalog = createAshA2uiCatalog({...deps, basicCatalog});

// The engines load on first use, as in a host. Vite splits each into its own chunk.
export const adminCatalog = createAshAdminCatalog({
  ...deps,
  basicCatalog: ashCatalog,
  loadChart: () => import("../../priv/js/ash_a2ui_chart.js").then(() => globalThis.AshA2uiChart),
  loadMermaid: () => import("../../priv/js/ash_a2ui_mermaid.js").then((module) => module.default),
  loadPdf: async () => {
    const engine = await import("../../priv/js/ash_a2ui_pdf.js");
    const worker = await import("pdfjs-dist/build/pdf.worker.mjs?url");
    engine.useWorker(worker.default);
    return engine;
  },
});

/**
 * Mounts a surface in `host` and feeds it `messages` (agent-to-renderer, A2UI 1.0). `onAction` receives every
 * `ashAction` call the surface sends: its name and its context.
 *
 * @returns {{surface: () => object, feed: (messages: object[]) => void}}
 */
export function mountSurface(host, messages, {onAction = () => {}, catalogs = [ashCatalog, adminCatalog]} = {}) {
  const element = document.createElement("a2ui-surface");
  // Without a markdown renderer the basic catalog's Text prints headings as literal markdown.
  new ContextProvider(host, {context: Context.markdown, initialValue: renderMarkdown});
  host.replaceChildren(element);

  let surface = null;
  const functions = createAshFunctionCatalog(Catalog, {
    ashAction: (args) => onAction({name: args.name, context: args.context}),
    downloadFile: () => undefined,
  });
  const processor = new MessageProcessor([...catalogs, functions]);
  processor.onSurfaceCreated((created) => {
    surface = created;
    element.surface = created;
  });
  processor.processMessages(messages);
  return {surface: () => surface, feed: (more) => processor.processMessages(more)};
}
