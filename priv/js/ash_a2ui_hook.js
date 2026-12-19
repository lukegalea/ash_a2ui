/**
 * AshA2ui LiveView JS hook.
 *
 * Hosts an `<a2ui-surface>` element (from `@a2ui/lit`) inside the LiveView
 * container and runs an A2UI 1.0 `MessageProcessor` (from `@a2ui/web_core`)
 * for it:
 *
 *   - the agent-to-renderer messages `AshA2ui.LiveRenderer` pushes as the
 *     "a2ui:messages" event go to `processor.processMessagesWithErrors`;
 *   - every renderer-to-agent message goes back, verbatim, as the single
 *     LiveView event "a2ui:message": a `callAgentFunction` (an
 *     `ashAction` call), a
 *     `rendererFunctionResponse` (the answer to a `callRendererFunction`)
 *     or an `error` (each message the processor could not apply).
 *
 * ## Action feedback: `ashAction`
 *
 * Every server-handled interaction is a function-call action against the
 * ash_a2ui catalog (`{"functionCall": {"@call": "ashAction", "catalogId":
 * ..., "args": {name, sourceComponentId, context}}}`). The hook registers
 * that catalog beside the host's catalogs, and its `ashAction`:
 *
 *   1. writes `{kind: "pending", message, functionCallId}` to the surface's
 *      `/ui/feedback` at once, so bound status components show feedback at
 *      0 RTT. The message is the surface's `/ui/feedback_text/pending` (in
 *      its own language), else `pendingMessage`. A quiet action
 *      (`QUIET_ACTIONS`: reads, searches, picker and panel steps) writes
 *      nothing here or in step 3, so a page turn or a search keystroke
 *      leaves the last outcome on screen;
 *   2. sends the call as `callAgentFunction` with that `functionCallId`;
 *   3. waits for the agent's `agentFunctionResponse`, which arrives last in
 *      the agent's batch, after the data-model writes (the settled
 *      `/ui/feedback` among them). If none arrives within `actionTimeoutMs`
 *      and `/ui/feedback` still belongs to this call, it writes the slow
 *      notice there: still `kind: "pending"`, `code: "TIMEOUT"`, the
 *      surface's `/ui/feedback_text/slow`. The agent may still be running
 *      the action, so busy controls stay busy until its outcome lands;
 *   4. dispatches the bubbling `"ash-a2ui:action-response"` CustomEvent on
 *      the container, `detail = {functionCallId, surfaceId, response}`,
 *      where `response` is `{value}` or `{error: {code, message}}`.
 *
 * ## Settled marker: `data-a2ui-pending`
 *
 * While any `ashAction` call of this hook is unanswered (a quiet one
 * included), the hook's container carries `data-a2ui-pending="true"`. It is
 * removed when the last call settles: answered, failed, timed out or
 * cancelled. A test or a screenshot waits for
 * `:not([data-a2ui-pending])` instead of reading the surface's data model.
 * A surface whose first render is still on its way carries the skeleton,
 * not this marker.
 *
 * A `query` or `report` call also sets the surface's reserved `/ui/loading`
 * flag (and `/ui/loading_visible`, see `AshA2ui.Loading`) while any such
 * call is unanswered, so an empty table or report reads as "rows on the
 * way" rather than "no rows".
 *
 * ## Prompt pre-fill: what the person typed stays
 *
 * A `prompt` call (a row action's dialog opening) asks the agent to
 * pre-fill `/prompt/values/<action>`, and the dialog is open, its fields
 * editable, while the reply is on its way. The hook keeps the values the
 * dialog showed when the call went out. When the reply arrives, a field
 * whose value has changed since then was edited by the person: the
 * pre-fill keeps the person's value (and that field's
 * `/prompt/select/<action>` state) and fills only the untouched fields
 * (`keepPromptEdits` in `ash_a2ui_protocol.js`). Confirm then sends what
 * the dialog shows. A write of the whole data model while the call is
 * pending (a refresh) resets what the hook compares against.
 *
 * ## A refresh beside a person at work
 *
 * A refresh nobody asked for (`AshA2ui.Refresh`) does not write what a
 * person holds: the form, an open dialog, filters, files. So there is
 * nothing to keep for those. The hook does what only the renderer can:
 *
 *   - when the record of an open edit form changed, the refresh writes what
 *     is new beside the form (`/ui/panel/latest`). The fields that the
 *     person has not touched take it. One that they changed or cleared keeps
 *     their value, and the save meets the server's own check. The field that
 *     has the focus takes it when the focus leaves, if it is still untouched;
 *   - text typed into `editable` cells of a list is in `/records`, which a
 *     refresh does write: it is put into the new rows, by record id;
 *   - a list draws its rows by place. When a refresh moves the record whose
 *     control has the focus, the focus and the caret go with it, so that no
 *     key is sent to the record that came into its place.
 *
 * ## Renderer functions
 *
 * A `callRendererFunction` runs a catalog function the agent may call
 * (`allowedCallers` `agentOnly` or `rendererOrAgent`), and the processor
 * sends its `rendererFunctionResponse`. The ash_a2ui catalog's
 * `downloadFile` is one: the agent sends it after an export. A host that
 * needs more renderer functions declares them in a catalog of its own.
 *
 * ## Reference links: `openSurface`
 *
 * Activating a reference link (admin catalog DataGrid link cells and
 * FieldDisplay links, or the admin catalog's `openSurface` function) raises
 * the bubbling, composed `"ash-a2ui:open-surface"` DOM event with
 * `detail = {surface, recordId?, query?, href?, surfaceId}`. The hook
 * catches it for its own surface and pushes the `"a2ui:open_surface"`
 * LiveView event with `{surface, recordId, query}`; `AshA2ui.LiveRenderer`
 * navigates to the configured `open_surface_url` by default. Hosts that
 * want to handle it client-side pass
 * `configureAshA2ui({openSurface: (args, {surfaceId, href}) => ...})`.
 *
 * ## Live links
 *
 * A link the surface declared live (admin catalog 3.7: a breadcrumb step's
 * `live`) is drawn as a normal link carrying `data-a2ui-live` (its value
 * `navigate` or `patch`). The hook listens for clicks on its container and,
 * for a plain primary click on such a link to an address on this origin,
 * navigates inside the LiveView with `this.js().navigate(href)` or
 * `this.js().patch(href)` instead of letting the page load (`liveLinkOf` in
 * `ash_a2ui_protocol.js`). It finds the link through the click's
 * `composedPath()`, so a link inside a shadow root works; LiveView's own
 * `data-phx-link` handler reads the click's target, which a shadow root
 * retargets to its host, and so never sees one there. A modified or middle
 * click, another origin, and a LiveView without `js()` keep the browser's
 * own behaviour. A host element drawing such a link itself (a catalog swap)
 * puts the attribute on the element whose `href` holds the address.
 *
 * ## Contract with the host bundle
 *
 * This file ships without dependencies: importing `@a2ui/lit` /
 * `@a2ui/web_core` is left to the host app bundle, which must:
 *
 *   1. Import `@a2ui/lit`, which registers the `<a2ui-surface>` element.
 *   2. Hand the renderer classes to this hook before `LiveSocket` mounts it:
 *
 *          import "@a2ui/lit";
 *          import {Catalog, MessageProcessor} from "@a2ui/web_core";
 *          import {basicCatalog} from "@a2ui/web_core/catalogs/basic/v1";
 *          import {AshA2ui, configureAshA2ui} from "ash_a2ui/priv/js/ash_a2ui_hook.js";
 *
 *          configureAshA2ui({MessageProcessor, Catalog, catalogs: [basicCatalog]});
 *          const liveSocket = new LiveSocket("/live", Socket, {hooks: {AshA2ui}});
 *
 * Optional extras shipped alongside this hook (see the Theming topic):
 *
 *   - `ash_a2ui_theme.css`: a neutral `--a2ui-*` CSS-variable theme for
 *     the basic catalog; import it into your app CSS and override tokens.
 *   - `ash_a2ui_catalog.js`: `createAshA2uiCatalog(deps)` builds the basic
 *     catalog with AshA2ui's element overrides (see its docs).
 *   - `ash_admin_catalog.js`: `createAshAdminCatalog(deps)` builds the admin
 *     catalog.
 *   - `configureAshA2ui({..., markdown})`: wires a markdown renderer so
 *     Text headings render as headings instead of literal `##` markdown
 *     (see the configureAshA2ui docs below).
 *
 * Written against the runtime API of `@a2ui/lit` / `@a2ui/web_core` 0.15.0
 * (the version `mix js.test` pins): message ingest is
 * `new MessageProcessor(catalogs, actionHandler, {outboundListener})` plus
 * `processor.processMessagesWithErrors(messages)`; the `<a2ui-surface>`
 * element takes a `SurfaceModel` through its `surface` property, delivered
 * by `processor.onSurfaceCreated(cb)`; `processor.callAgentFunction(surfaceId,
 * call, {functionCallId, timeoutMs})` sends `callAgentFunction` through the
 * `outboundListener` and settles on the matching `agentFunctionResponse`.
 * 0.15.0 predates the spec's `@`-prefixed component envelope keys
 * (`@checks`, `@accessibility`, `@catalogId`): it refuses a surface whose
 * components carry them, which AshA2ui emits for form checks, accessible
 * labels and mixed catalogs. Rendering every AshA2ui surface needs the
 * first `@a2ui/web_core` release after 0.15.0.
 *
 * ## Zero jank: bootstrap skeleton and panel reveal
 *
 * Between the LiveView mount and the first component tree there is nothing
 * to show, so `mounted()` immediately renders a lightweight skeleton
 * (heading bar + row bars) inside the hook container, styled only with the
 * `--a2ui-*` custom properties (hosts theme it with everything else). The
 * skeleton is removed the moment the first surface render lands; the
 * removal waits for the surface element's first update (Lit
 * `updateComplete`) so there is no blank frame between the two. On a
 * LiveView reconnect the hook remounts and the skeleton reappears until the
 * fresh bootstrap hydrates: a torn-down surface never shows stale content
 * dressed up as live data.
 *
 * When a record-task panel opens (`start_create` / `view_record` /
 * `start_edit` flip `/ui/panel/visible`), the hook scrolls the panel into
 * view and focuses its first field, client-side, with no roundtrip. The
 * admin catalog's `recordPanel` manages its own focus; the reveal stays out
 * of the way when focus has already moved inside the panel.
 *
 * ## Back returns to where the person was
 *
 * LiveView keeps each history entry's scroll position in
 * `history.state.scroll` and puts it back when the person returns to the
 * entry (Back, Forward, a reload), right after the page is swapped in. An
 * A2UI surface draws its rows later, when its first messages land, so the
 * page is still short at that moment and the browser clamps the position to
 * the top. The hook that renders the page's main surface (an unscoped
 * container, or one marked `data-a2ui-primary`) puts the position back once
 * its first render is on screen, trying for up to three seconds while the
 * page grows, and stops as soon as the person scrolls, clicks or types.
 * Following a link to a new page restores nothing: its entry has no position
 * yet (`scrollToRestore`).
 *
 * ## More than one surface on a page
 *
 * LiveView delivers every `push_event` to every hook on the page (nested
 * LiveViews included), so each hook decides which `"a2ui:messages"` it
 * takes (`acceptsMessage` below):
 *
 *   - a container with `data-a2ui-surface="<id>"` is scoped: it takes only
 *     messages addressed to that surface id (`createSurface`,
 *     `updateComponents`, `updateDataModel`, `deleteSurface`, and a
 *     `callRendererFunction` that names a `surfaceId`) and renders only
 *     that surface;
 *   - an unscoped container (no `data-a2ui-surface`) takes every addressed
 *     message except those for a surface a scoped hook on the page claims;
 *   - an `agentFunctionResponse` goes to the hook that sent the
 *     `callAgentFunction` with its `functionCallId`;
 *   - messages naming no surface (a `callRendererFunction` without a
 *     `surfaceId`, and an `agentFunctionResponse` no hook sent) go to the
 *     primary hook: the ones marked `data-a2ui-primary`, else the unscoped
 *     ones, else the first mounted.
 *
 * With no `data-a2ui-surface` and no `data-a2ui-primary` anywhere on the
 * page every hook takes every message, as before. An unscoped hook still
 * binds the last surface its processor creates to its `<a2ui-surface>`.
 *
 * ## File uploads (admin catalog 3.41)
 *
 * A form's upload fields hold their files in the upload store
 * (`ash_a2ui_uploads.js`) until the form is submitted. When a
 * `submit_form` call goes out, the hook hands each field's files to the
 * LiveView's hidden upload input of the same name (`this.upload(field,
 * files)`, LiveView's own upload channel) and sends the call with
 * `_uploads: {<field>: <count>}`, a transport key the LiveView reads to
 * hold the submit until the files have arrived (see `AshA2ui.LiveRenderer`,
 * "File uploads"). When that call's answer is a success, the hook forgets
 * the surface's files before the answer's data-model writes land; any
 * other answer keeps them, so the next submit sends them again.
 *
 * The pure half of this work lives in `ash_a2ui_protocol.js` (tested with
 * `node --test`, `mix js.test`); this file runs the side effects around it.
 */

import {
  DOCUMENT_DRAFTS_PATH,
  EDITS_PATH,
  LATEST_PATH,
  PREVIEW_PATH,
  FEEDBACK_PATH,
  actionScope,
  keepCallState,
  outcomePath,
  pendingEntry,
  pendingPath,
  SEARCH_ACTIONS,
  searchKey,
  settledOutcome,
  staleSearchCalls,
  withoutStaleWrites,
  FEEDBACK_TEXT_PATH,
  PROTOCOL_VERSION,
  ashActionCall,
  createAshFunctionCatalog,
  editedPromptFields,
  fieldsToTake,
  keepCellEdits,
  keepDocumentDrafts,
  keepPromptEdits,
  keepUnsavedEdits,
  liveLinkOf,
  panelStateOf,
  pendingFeedback,
  quietAction,
  recordLists,
  replaceExistingSurfaces,
  rpcError,
  slowFeedback,
} from "./ash_a2ui_protocol.js";
import {forgetFiles, surfaceFiles} from "./ash_a2ui_uploads.js";

// The calls that send the surface's files with them: a form's submit, and
// (3.43) an editable document's, which a carried document's page sends
// with the files of its upload fields.
const FILE_CALLS = new Set(["submit_form", "document_submit"]);

// A detached copy of a data-model value (path writes change the model in
// place, so a kept value must not alias it).
function copyJson(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

// The ash_a2ui actions that fetch the data a surface shows: the hook marks
// the surface loading (AshA2ui.Loading) from the call until the agent
// answers it.
const FETCH_ACTIONS = new Set(["query", "report"]);

let hookDeps = null;

/**
 * Registers the renderer classes the hook needs. Call once from the host
 * bundle before the LiveSocket mounts any AshA2ui hook.
 *
 * `markdown` is optional but strongly recommended: without a markdown
 * renderer the basic catalog's Text component prints headings as literal
 * markdown (`## Title`). Pass the three pieces and the hook wires them up
 * with a Lit context provider on the hook element:
 *
 *     import {ContextProvider} from "@lit/context";
 *     import {Context} from "@a2ui/web_core/catalogs/basic/v1";
 *     import {renderMarkdown} from "@a2ui/markdown-it";
 *
 *     configureAshA2ui({
 *       MessageProcessor,
 *       Catalog,
 *       catalogs: [catalog],
 *       markdown: {ContextProvider, context: Context.markdown, render: renderMarkdown},
 *     });
 *
 * (`ContextProvider` attaches its `context-request` listeners directly to
 * the host element, so a plain hook container works as the provider host.)
 *
 * @param {{
 *   MessageProcessor: Function,
 *   Catalog: Function,
 *   catalogs: Array<object>,
 *   markdown?: {ContextProvider: Function, context: object, render: Function},
 *   openSurface?: Function,
 *   pendingMessage?: string,
 *   slowMessage?: string,
 *   actionTimeoutMs?: number,
 * }} deps
 *   `Catalog`: the `@a2ui/web_core` class the hook builds the ash_a2ui
 *   function catalog with. `pendingMessage` and `slowMessage`: the
 *   optimistic `/ui/feedback` messages for a surface whose data model has no
 *   `/ui/feedback_text` (an AshA2ui surface carries them in its own
 *   language): shown while an `ashAction` call is in flight, and once it
 *   has gone unanswered past `actionTimeoutMs`. `actionTimeoutMs`: how long
 *   an `ashAction` call waits for its `agentFunctionResponse` before the
 *   slow notice shows (default 10000; 0 waits without one).
 *   `openSurface`: `(args, {surfaceId, href}) => void`, to handle
 *   reference-link navigation client-side instead of pushing the
 *   `"a2ui:open_surface"` LiveView event.
 */
export function configureAshA2ui(deps) {
  hookDeps = deps;
}

/**
 * The deps the hook runs with: `deps`, or what `configureAshA2ui` (or the
 * `globalThis.__ASH_A2UI_DEPS__` fallback) registered, with defaults filled
 * in.
 */
export function resolveDeps(deps = hookDeps || globalThis.__ASH_A2UI_DEPS__) {
  if (!deps || typeof deps.MessageProcessor !== "function" || typeof deps.Catalog !== "function") {
    throw new Error(
      "AshA2ui hook: missing @a2ui renderer classes. Call " +
        "configureAshA2ui({MessageProcessor, Catalog, catalogs}) from your app bundle " +
        "(or set globalThis.__ASH_A2UI_DEPS__) before mounting the LiveSocket.",
    );
  }

  return {
    MessageProcessor: deps.MessageProcessor,
    Catalog: deps.Catalog,
    catalogs: deps.catalogs || [],
    markdown: deps.markdown || null,
    pendingMessage: deps.pendingMessage || "Working…",
    slowMessage: deps.slowMessage || "This is taking longer than usual. Still working…",
    openSurface: typeof deps.openSurface === "function" ? deps.openSurface : null,
    actionTimeoutMs: deps.actionTimeoutMs === undefined ? 10000 : deps.actionTimeoutMs,
  };
}

const OPEN_SURFACE_EVENT = "ash-a2ui:open-surface";
const ACTION_RESPONSE_EVENT = "ash-a2ui:action-response";

function randomCallId() {
  if (globalThis.crypto && typeof globalThis.crypto.randomUUID === "function") {
    return globalThis.crypto.randomUUID();
  }
  return `a2ui-${Date.now()}-${Math.random().toString(36).slice(2)}`;
}

// The ash_a2ui catalog's downloadFile (agent only): `dataUrl` (a data: URL,
// how AshA2ui delivers CSV exports) or `url` (a signed download URL, for
// hosts that upload instead of inlining), downloaded under `filename` via a
// transient anchor click. See AshA2ui.Export.
function downloadFile(args) {
  const href = args && (typeof args.dataUrl === "string" ? args.dataUrl : args.url);
  if (typeof href !== "string" || typeof document === "undefined") return undefined;
  const anchor = document.createElement("a");
  anchor.href = href;
  anchor.download = (args && args.filename) || "download";
  anchor.rel = "noopener";
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  return undefined;
}

// --- zero-jank: bootstrap skeleton -------------------------------------------

// Rendered inside the hook container the moment the hook attaches (the gap
// between LiveView mount and the first component tree otherwise shows a
// blank rectangle). Colors, radii, spacing, and shadows come only from the
// `--a2ui-*` custom properties, so hosts theme the skeleton along with the
// surfaces; the fallbacks keep it legible before any theme loads.
const SKELETON_MARKUP = `
<style>
  .ash-a2ui-skeleton {
    box-sizing: border-box;
    max-width: 42rem;
    padding: var(--a2ui-card-padding, 1rem);
    background: var(--a2ui-color-surface, transparent);
    border: 1px solid var(--a2ui-color-border, transparent);
    border-radius: var(--a2ui-card-border-radius, 0.75rem);
    box-shadow: var(--a2ui-card-box-shadow, none);
    display: flex;
    flex-direction: column;
    gap: var(--a2ui-list-gap, 0.75rem);
  }
  .ash-a2ui-skeleton__bar {
    height: 0.875rem;
    border-radius: var(--a2ui-border-radius, 0.5rem);
    background-color: var(--a2ui-color-secondary, rgba(148, 163, 184, 0.25));
    background-image: linear-gradient(
      90deg,
      transparent 0%,
      color-mix(in srgb, var(--a2ui-color-surface, #ffffff) 65%, transparent) 50%,
      transparent 100%
    );
    background-size: 200% 100%;
    background-repeat: no-repeat;
    animation: ash-a2ui-skeleton-shimmer 1.4s ease-in-out infinite;
  }
  .ash-a2ui-skeleton__bar--heading {
    height: 1.375rem;
    width: 38%;
    background-color: var(--a2ui-color-secondary, rgba(148, 163, 184, 0.4));
  }
  .ash-a2ui-skeleton__bar--short {
    width: 62%;
  }
  @keyframes ash-a2ui-skeleton-shimmer {
    from { background-position: 200% 0; }
    to { background-position: -200% 0; }
  }
  @media (prefers-reduced-motion: reduce) {
    .ash-a2ui-skeleton__bar { animation: none; }
  }
</style>
<div class="ash-a2ui-skeleton" role="status" aria-busy="true" aria-label="Loading surface">
  <div class="ash-a2ui-skeleton__bar ash-a2ui-skeleton__bar--heading"></div>
  <div class="ash-a2ui-skeleton__bar"></div>
  <div class="ash-a2ui-skeleton__bar ash-a2ui-skeleton__bar--short"></div>
  <div class="ash-a2ui-skeleton__bar"></div>
  <div class="ash-a2ui-skeleton__bar ash-a2ui-skeleton__bar--short"></div>
</div>
`;

// --- zero-jank: shadow-piercing DOM helpers ----------------------------------

// querySelector stops at shadow boundaries; the surface tree is a stack of
// them, so the panel reveal walks every shadowRoot recursively.
function queryDeep(root, selector) {
  const search = (node) => {
    if (!node || typeof node.querySelector !== "function") return null;
    try {
      const direct = node.querySelector(selector);
      if (direct) return direct;
    } catch {
      return null;
    }
    const scopes = [...(node.children || [])];
    if (node.shadowRoot) scopes.push(node.shadowRoot);
    for (const scope of scopes) {
      const hit = search(scope);
      if (hit) return hit;
    }
    return null;
  };
  return search(root);
}

function laidOut(element) {
  try {
    return element.getBoundingClientRect().height > 0;
  } catch {
    return false;
  }
}

function firstFieldDeep(root) {
  const field =
    queryDeep(
      root,
      "input:not([type=hidden]):not([disabled]), select:not([disabled]), textarea:not([disabled])",
    ) ||
    queryDeep(root, "button:not([disabled]), a[href], [tabindex]:not([tabindex='-1'])");
  return field;
}

// Whether the composed active element (through nested shadow roots) is
// already inside `panel` — the signal that another component (the admin
// recordPanel) owns focus for this reveal.
function activeInside(panel) {
  let active = document.activeElement;
  while (active) {
    if (containsAcrossRoots(panel, active)) return true;
    const next = active.shadowRoot && active.shadowRoot.activeElement;
    if (!next || next === active) return false;
    active = next;
  }
  return false;
}

function containsAcrossRoots(ancestor, node) {
  let current = node;
  while (current) {
    if (current === ancestor) return true;
    if (current.host) {
      current = current.host;
      continue;
    }
    current = current.parentNode;
  }
  return false;
}

// --- a refresh beside a person at work ---------------------------------------

// The place of a row in a list of records, and what is under it.
const ROW_PATH = /^(\/records(?:\/[^/]+)?)\/(\d+)(\/.*)?$/;
const RECORDS_ROW = /^\/records(\/[^/]+)?\/\d+$/;

const wholeModel = ({path}) => path === "/" || path === "" || path === undefined;

// The element that has the focus, through the shadow roots, and all that it is
// in, innermost first. Only the document's body when nothing has it.
function activePath() {
  if (typeof document === "undefined") return [];
  let active = document.activeElement;
  while (active && active.shadowRoot && active.shadowRoot.activeElement) active = active.shadowRoot.activeElement;
  const path = [];
  for (let node = active; node && node !== document; node = node.parentNode || node.host) path.push(node);
  return active === document.body ? [active] : path;
}

// The field of a form that the person is in, with its surface, or null: the
// innermost component around the focus that binds one, a list in one, or the
// search for its choice.
function fieldInFocus() {
  for (const {context} of activePath()) {
    const model = context && context.componentModel;
    const bound = model && /"@?path":"\/(?:form|select)\/([^"/]+)/.exec(JSON.stringify(model.properties || {}));
    if (bound) return {surfaceId: context.dataContext.surface.id, field: bound[1]};
  }
  return null;
}

function elementsDeep(root) {
  const found = [];
  const visit = (node) => {
    for (const child of node.children || []) {
      found.push(child);
      visit(child);
    }
    if (node.shadowRoot) visit(node.shadowRoot);
  };
  visit(root);
  return found;
}

// Where the caret is in a text input. An input of another type has none, and some throw.
function caretOf(input) {
  try {
    const {selectionStart, selectionEnd, selectionDirection} = input;
    return typeof selectionStart === "number" ? [selectionStart, selectionEnd, selectionDirection || "none"] : null;
  } catch {
    return null;
  }
}

// --- zero-jank: record-task panel state --------------------------------------

const PANEL_IDS = ["record_panel", "form_slot", "form"];

// --- Back returns to where the person was -----------------------------------

// The address LiveView last arrived at by Back or Forward (its `phx:navigate`
// with `pop: true`), until a hook mounted there has read it.
let traversedTo = null;
// Whether a hook has mounted since the document loaded: the first one is on the
// page the browser loaded, whose navigation type says how the person got there.
let documentMounted = false;

if (typeof window !== "undefined" && typeof window.addEventListener === "function") {
  window.addEventListener("phx:navigate", (event) => {
    const detail = (event && event.detail) || {};
    traversedTo = detail.pop ? detail.href : null;
  });
}

// What stops a restore: the person has moved the page themselves.
const SCROLL_TAKEN_BY = ["wheel", "touchstart", "keydown", "pointerdown"];
const SCROLL_RESTORE_MS = 3000;

/**
 * The scroll position to put back on a page, or `null`. `state` is the
 * history entry's state (LiveView keeps `scroll` there), `href` the page's
 * address. The person returned to the entry when LiveView arrived at `href`
 * by Back or Forward (`traversedTo`), or, for the page the browser itself
 * loaded, when its `navigationType` is `back_forward` or `reload`. A position
 * of 0, or none, needs nothing.
 */
export function scrollToRestore({state, href, traversedTo, navigationType}) {
  const scroll = state && state.scroll;
  if (typeof scroll !== "number" || !(scroll > 0)) return null;

  const returned =
    (traversedTo != null && traversedTo === href) ||
    navigationType === "back_forward" ||
    navigationType === "reload";

  return returned ? scroll : null;
}

// How the browser loaded this document, for the first hook mounted on it.
function documentNavigationType() {
  if (documentMounted) return null;
  documentMounted = true;
  const entries =
    typeof performance !== "undefined" && typeof performance.getEntriesByType === "function"
      ? performance.getEntriesByType("navigation")
      : [];
  return (entries[0] && entries[0].type) || null;
}

// --- more than one surface: message routing ----------------------------------

// Every mounted AshA2ui hook on the page. LiveView sends a push_event to all
// of them, so each one checks its peers before taking a message.
const mountedHooks = new Set();

// Each push's messages -> the hooks that take each message, routed once per
// push (see receiveMessages).
const pushRoutes = new WeakMap();

const ADDRESSED_KINDS = [
  "createSurface",
  "updateComponents",
  "updateDataModel",
  "deleteSurface",
  "callRendererFunction",
];

/**
 * The surface id an agent-to-renderer message is addressed to
 * (`message.<kind>.surfaceId`), or `undefined` for one that names no
 * surface: an `agentFunctionResponse`, or a `callRendererFunction` without
 * a `surfaceId`.
 */
export function addressedSurfaceId(message) {
  if (!message) return undefined;
  for (const kind of ADDRESSED_KINDS) {
    const payload = message[kind];
    if (payload && payload.surfaceId !== undefined) return payload.surfaceId;
  }
  return undefined;
}

// The surface id a batch names, from its first message that carries one.
function surfaceIdOfBatch(batch) {
  for (const message of batch || []) {
    const id =
      message?.createSurface?.surfaceId ??
      message?.updateDataModel?.surfaceId ??
      message?.agentFunctionResponse?.surfaceId;
    if (id !== undefined) return id;
  }
  return null;
}

function respondedCallId(message) {
  const response = message && message.agentFunctionResponse;
  return response && response.functionCallId !== undefined ? response.functionCallId : undefined;
}

function isPrimary(hook, hooks) {
  if (hooks.some((peer) => peer.primary)) return Boolean(hook.primary);
  if (hooks.some((peer) => !peer.scopedSurface)) return !hook.scopedSurface;
  return hooks[0] === hook;
}

/**
 * Whether `hook` takes `message`, given every hook mounted on the page
 * (`hooks`, `hook` among them, in mount order). Reads only each hook's
 * `scopedSurface` (its `data-a2ui-surface`, or null), `primary` (its
 * `data-a2ui-primary`) and `pendingCalls` (the `functionCallId`s of the
 * `callAgentFunction`s it sent and has not had answered).
 *
 *   - Addressed to a surface: a scoped hook takes it when the id is its own;
 *     an unscoped hook takes it unless a scoped hook claims that id.
 *   - `agentFunctionResponse`: the hook that sent its `functionCallId` takes
 *     it; when none did, it is unaddressed.
 *   - Unaddressed: the primary hook takes it — those marked primary, else
 *     the unscoped ones, else the first mounted.
 *
 * With no scoped and no primary hook on the page, every hook takes every
 * message (the single-surface behaviour).
 */
export function acceptsMessage(message, hook, hooks) {
  if (!hooks.some((peer) => peer.scopedSurface || peer.primary)) return true;

  const surfaceId = addressedSurfaceId(message);

  if (surfaceId !== undefined) {
    if (hook.scopedSurface) return surfaceId === hook.scopedSurface;
    return !hooks.some((peer) => peer.scopedSurface === surfaceId);
  }

  const callId = respondedCallId(message);
  if (callId !== undefined) {
    const holder = hooks.find((peer) => peer.pendingCalls && peer.pendingCalls.has(callId));
    if (holder) return holder === hook;
  }

  return isPrimary(hook, hooks);
}

export const AshA2ui = {
  mounted() {
    const deps = resolveDeps();

    // More than one surface on a page: which surface this container renders
    // (null renders whatever its processor creates) and whether it takes
    // the messages that name no surface. See acceptsMessage.
    this.scopedSurface = this.el.dataset.a2uiSurface || null;
    this.primary = this.el.dataset.a2uiPrimary !== undefined;

    // Back, Forward or a reload: the position to put back once the first
    // render is on screen ("Back returns to where the person was").
    if (!this.scopedSurface || this.primary) {
      const href = window.location.href;
      const navigationType = documentNavigationType();
      this.scrollTarget = scrollToRestore({state: history.state, href, traversedTo, navigationType});
      if (traversedTo === href) traversedTo = null;
    }

    // Zero-jank state: the bootstrap skeleton, and whether the record-task
    // panel is currently open (reveal fires on the hidden -> visible flip
    // only; background refreshes must not yank scroll/focus).
    this.skeletonEl = null;
    this.renderSkeleton();

    // Provide the markdown renderer to Text components (which consume the
    // `Context.markdown` Lit context) from the hook container, an ancestor
    // of every rendered component. The renderer contract is
    // `(value, options) => Promise<string>`; wrap sync renderers so both
    // shapes work.
    const {markdown} = deps;
    if (markdown && markdown.ContextProvider && markdown.context && markdown.render) {
      this.markdownProvider = new markdown.ContextProvider(this.el, {
        context: markdown.context,
        initialValue: (value, options) => Promise.resolve(markdown.render(value, options)),
      });
    }

    this.surfaceEl = document.createElement("a2ui-surface");
    this.el.appendChild(this.surfaceEl);

    // Reference links: element-raised requests bubble (composed) through
    // this container; catalog-function requests are raised on window with
    // the surface id, and are accepted only for surfaces this hook renders.
    this.onOpenSurface = (event) => {
      const detail = event.detail || {};
      const ours = event.composedPath().includes(this.el) || this.surfaceIds.has(detail.surfaceId);
      if (!ours || event.__ashA2uiHandled) return;
      event.__ashA2uiHandled = true;
      this.openSurface(detail);
    };
    window.addEventListener(OPEN_SURFACE_EVENT, this.onOpenSurface);

    // Live links: a click anywhere in the surface, shadow roots included.
    this.onLiveLinkClick = (event) => this.followLiveLink(event);
    this.el.addEventListener("click", this.onLiveLinkClick);

    // A field that a refresh left alone because the person was in it. What
    // leaving it writes comes first.
    this.onFieldLeft = () => {
      if (this.openForms && this.openForms.size > 0) setTimeout(() => this.takeLatest());
    };
    this.el.addEventListener("focusout", this.onFieldLeft);

    this.start(deps);

    mountedHooks.add(this);
    this.handleEvent("a2ui:messages", ({messages}) => {
      this.receiveMessages(messages || []);
    });
  },

  destroyed() {
    mountedHooks.delete(this);
    if (this.stopScrollRestore) this.stopScrollRestore();
    if (this.onOpenSurface) window.removeEventListener(OPEN_SURFACE_EVENT, this.onOpenSurface);
    if (this.onLiveLinkClick) this.el.removeEventListener("click", this.onLiveLinkClick);
    if (this.onFieldLeft) this.el.removeEventListener("focusout", this.onFieldLeft);

    if (this.surfaceSubscription && typeof this.surfaceSubscription.unsubscribe === "function") {
      this.surfaceSubscription.unsubscribe();
    }
    if (this.errorSubscription && typeof this.errorSubscription.unsubscribe === "function") {
      this.errorSubscription.unsubscribe();
    }

    // Rejects the in-flight ashAction calls (CANCELLED) and disposes the
    // surfaces.
    if (this.processor && typeof this.processor.dispose === "function") this.processor.dispose();

    if (this.skeletonEl && this.skeletonEl.parentNode) {
      this.skeletonEl.parentNode.removeChild(this.skeletonEl);
    }
    this.skeletonEl = null;

    if (this.surfaceEl && this.surfaceEl.parentNode) {
      this.surfaceEl.parentNode.removeChild(this.surfaceEl);
    }

    this.processor = null;
    this.surfaceEl = null;
    // The ContextProvider's listeners are attached to this.el, which the
    // LiveView is discarding; dropping the reference is enough.
    this.markdownProvider = null;
  },

  /**
   * Creates the processor: the host's catalogs plus the ash_a2ui function
   * catalog bound to this hook. Needs no DOM beyond `this.el` (an
   * EventTarget) and `this.pushEvent`.
   */
  start(deps) {
    this.deps = deps;
    this.surfaceIds = new Set();
    this.panelVisible = false;
    // The functionCallIds of the ashAction calls this hook sent and has not
    // had answered: their agentFunctionResponse is routed here.
    this.pendingCalls = new Set();
    // The calls behind `data-a2ui-pending`: sent and not yet settled, whether
    // answered or failed (pendingCalls keeps a timed-out call for routing).
    this.inFlight = new Set();
    // Every ashAction call in flight, by functionCallId:
    // {scope, args, surfaceId, quiet}. The scope's pending entry and outcome
    // are client-only paths the hook writes (catalog 3.86).
    this.calls = new Map();
    // The searches whose answers can arrive out of order: each key's newest
    // call, so a late answer to an older one can have its writes dropped
    // (catalog 3.86).
    this.searchSeq = new Map();
    // The `prompt` calls not yet answered, by functionCallId: the values
    // their dialog showed when each went out (see "Prompt pre-fill").
    this.pendingPrompts = new Map();
    // By surface: the form's values as the server last wrote all of them, and
    // the rows as they were sent, where a cell of them can be typed into.
    this.openForms = new Map();
    this.sentRows = new Map();

    const ashCatalog = createAshFunctionCatalog(deps.Catalog, {
      ashAction: (args, context) => this.runAshAction(args, context),
      downloadFile,
    });

    // Every server-handled control is an ashAction call. An event action
    // (none of the encoder's surfaces has one) is not sent: the agent
    // refuses them.
    this.processor = new deps.MessageProcessor(
      [...deps.catalogs, ashCatalog],
      (action) =>
        console.warn("AshA2ui hook: event actions are not sent; use ashAction", action && action.name),
      {outboundListener: (message) => this.send(message)},
    );

    // The surface element renders a SurfaceModel; hand it the model as soon
    // as the processor creates it.
    this.surfaceSubscription = this.processor.onSurfaceCreated((surface) => this.adoptSurface(surface));

    // Errors raised while a surface runs (a binding that fails, a function
    // a surface cannot resolve) go to the console. The errors of messages
    // the processor could not apply are sent to the agent instead.
    this.applying = false;
    if (this.processor.model && this.processor.model.onError) {
      this.errorSubscription = this.processor.model.onError.subscribe((error) => {
        if (!this.applying) console.warn("AshA2ui hook: renderer error", error);
      });
    }
  },

  /**
   * Binds a surface the processor created to this container's
   * `<a2ui-surface>` element. A scoped container binds only its own
   * surface; an unscoped one binds the last created.
   */
  adoptSurface(surface) {
    if (this.scopedSurface && !(surface && surface.id === this.scopedSurface)) return;
    if (surface && surface.id) this.surfaceIds.add(surface.id);
    if (this.surfaceEl) this.surfaceEl.surface = surface;
    this.dismissSkeleton();
  },

  /**
   * Takes the messages of one `"a2ui:messages"` push that are this hook's
   * (see acceptsMessage) and processes them. `hooks` defaults to every
   * AshA2ui hook mounted on the page.
   *
   * Every hook receives the same push object in turn, and processing it
   * changes the state routing reads (an answered call leaves
   * `pendingCalls`). So the first hook to see a push routes all of it, and
   * the others read that route.
   */
  receiveMessages(messages, hooks = [...mountedHooks]) {
    let route = pushRoutes.get(messages);
    if (!route) {
      const peers = hooks.includes(this) ? hooks : [...hooks, this];
      route = messages.map((message) => peers.filter((hook) => acceptsMessage(message, hook, peers)));
      pushRoutes.set(messages, route);
    }
    this.processMessages(messages.filter((_message, index) => route[index].includes(this)));
  },

  /**
   * Pushes one renderer-to-agent message to the LiveView. A form's submit
   * goes after its files (see "File uploads").
   */
  send(message) {
    this.pushEvent("a2ui:message", this.withUploads(message));
  },

  /**
   * Hands a `submit_form` call's files (or, admin catalog 3.43, a carried
   * document's `document_submit`'s) to the LiveView's upload inputs and
   * returns the call with `_uploads` (how many files each field sends).
   * Any other message, or a submit with no files, is returned as it is.
   */
  withUploads(message) {
    const call = message && message.callAgentFunction;
    const args = call && call.callFunction && call.callFunction.args;
    if (!args || !FILE_CALLS.has(args.name) || typeof this.upload !== "function") return message;

    const fields = surfaceFiles(call.surfaceId);
    if (fields.length === 0) return message;

    const counts = {};
    for (const [field, entries] of fields) {
      this.upload(field, entries.map((entry) => entry.file));
      counts[field] = entries.length;
    }
    if (!this.uploadCalls) this.uploadCalls = new Map();
    this.uploadCalls.set(call.functionCallId, call.surfaceId);
    return {...message, _uploads: counts};
  },

  /**
   * Forgets the files of the submits a batch answers with a success, before
   * the batch is applied (its `/form` reset then finds no files to keep).
   */
  settleUploads(messages) {
    if (!this.uploadCalls || this.uploadCalls.size === 0) return;
    for (const message of messages) {
      const response = message && message.agentFunctionResponse;
      const surfaceId = response && this.uploadCalls.get(response.functionCallId);
      if (surfaceId === undefined) continue;
      this.uploadCalls.delete(response.functionCallId);
      if (!response.error) forgetFiles((key) => key.startsWith(`${surfaceId}/`));
    }
  },

  /**
   * Feeds pushed agent-to-renderer messages into the processor and sends
   * the agent an `error` message for each message it could not apply.
   */
  processMessages(messages) {
    if (!this.processor) return;
    this.settleUploads(messages);

    // A refresh of the whole data model keeps a person's unsaved changes to
    // editable cards (admin catalog 3.11), and the values worked out from
    // them (3.15), and their editable documents' drafts (3.22), as it keeps
    // their prompt edits.
    const kept = (path) => (id) => {
      const dataModel = this.surfaceDataModel(id);
      return dataModel ? copyJson(dataModel.get(path)) : null;
    };
    // A search the person has superseded never writes its rows back: its
    // answer keeps its response (the call settles) and drops its writes.
    const stale = staleSearchCalls(messages, this.searchSeq, this.calls);
    const batch = this.keepCells(
      withoutStaleWrites(
        keepPromptEdits(
          keepDocumentDrafts(
            keepUnsavedEdits(
              replaceExistingSurfaces(messages, (id) => this.surfaceExists(id)),
              kept(EDITS_PATH),
              kept(PREVIEW_PATH),
            ),
            kept(DOCUMENT_DRAFTS_PATH),
          ),
          this.promptEdits(),
        ),
        stale,
      ),
    );
    // Catalog 3.86: a createSurface for a surface the processor already
    // held is the only remount there is — replaceExistingSurfaces marked it
    // by dropping a deleteSurface in front.
    const hadDelete = batch.some((message) => message && message.deleteSurface);
    this.recordMetrics("push", {
      surfaceId: surfaceIdOfBatch(batch),
      bytes: JSON.stringify(batch).length,
    });

    if (hadDelete) {
      for (const message of batch) {
        if (message && message.createSurface) {
          this.recordMetrics("remount", {surfaceId: message.createSurface.surfaceId});
          break;
        }
      }
    }

    const focused = this.focusedRow();
    const errors = this.apply(batch);
    this.settleScopedCalls(batch);
    this.followForms(batch);
    if (focused) this.followRow(focused);
    this.showErrors(batch, errors);
    for (const error of errors) this.send(error);

    // An answered call no longer routes its (late or repeated) responses here.
    for (const message of batch) {
      const callId = respondedCallId(message);
      if (callId !== undefined && this.pendingCalls) this.pendingCalls.delete(callId);
      if (callId !== undefined && this.pendingPrompts) this.pendingPrompts.delete(callId);
    }
    this.rebasePrompts();

    // Belt and braces for the skeleton: onSurfaceCreated dismisses it.
    if (this.skeletonEl && batch.some((message) => message && message.createSurface)) {
      this.dismissSkeleton();
    }

    // Zero-jank panel reveal: only on the hidden -> visible flip, so
    // background data refreshes never yank scroll or focus.
    for (const message of batch) {
      const visible = panelStateOf(message);
      if (visible === null) continue;
      const wasVisible = this.panelVisible;
      this.panelVisible = visible;
      if (visible && !wasVisible) this.schedulePanelReveal();
    }
  },

  /**
   * Shows the messages the processor could not apply as a `role="alert"`
   * element with `data-a2ui-error` in the container, so a malformed message
   * reads as a failure and never as a blank surface. A batch that creates a
   * surface cleanly removes it.
   */
  showErrors(batch, errors) {
    if (!this.el || typeof this.el.querySelector !== "function") return;
    const shown = this.el.querySelector("[data-a2ui-error]");
    if (errors.length === 0) {
      if (shown && batch.some((message) => message && message.createSurface)) shown.remove();
      return;
    }
    const alert = shown || document.createElement("div");
    alert.setAttribute("role", "alert");
    alert.setAttribute("data-a2ui-error", "");
    alert.style.cssText = "padding:1rem;border:1px solid currentColor;white-space:pre-wrap";
    alert.textContent = errors
      .map(({error}) => (error && [error.code, error.message].filter(Boolean).join(": ")) || "error")
      .join("\n");
    if (!shown) this.el.appendChild(alert);
  },

  /** Marks the container while an `ashAction` call is unanswered. */
  markPending(functionCallId, pending) {
    if (pending) this.inFlight.add(functionCallId);
    else this.inFlight.delete(functionCallId);
    if (!this.el || typeof this.el.setAttribute !== "function") return;
    if (this.inFlight.size > 0) this.el.setAttribute("data-a2ui-pending", "true");
    else this.el.removeAttribute("data-a2ui-pending");
  },

  /** Applies messages, returning the `error` message of each it could not. */
  apply(messages) {
    this.applying = true;
    try {
      return this.processor.processMessagesWithErrors(messages);
    } finally {
      this.applying = false;
    }
  },

  /**
   * The ash_a2ui catalog's `ashAction`: see "Action feedback" above.
   * Resolves to the agent's value, or to undefined when the call failed.
   */
  async runAshAction(args, context) {
    const surfaceId = context && context.surface && context.surface.id;
    const functionCallId = randomCallId();
    const quiet = quietAction(args);
    const fetches = Boolean(args) && FETCH_ACTIONS.has(args.name);

    if (fetches) this.trackFetch(surfaceId, functionCallId, true);
    if (!quiet) {
      this.writeFeedback(
        surfaceId,
        pendingFeedback(this.feedbackText(surfaceId, "pending"), functionCallId),
      );
    }

    const startedAt = Date.now();
    this.pendingCalls.add(functionCallId);
    this.markPending(functionCallId, true);
    const scope = actionScope(args && args.name, (args && args.context) || {});
    this.calls.set(functionCallId, {scope, args, surfaceId, quiet});
    if (args && SEARCH_ACTIONS.includes(args.name)) {
      this.searchSeq.set(searchKey(args), functionCallId);
    }
    if (!quiet && this.processor && this.surfaceExists(surfaceId)) {
      const surface = this.processor.getSurface(surfaceId);
      const existing = surface.dataModel.get(pendingPath(scope));
      // A new call of the scope is a new attempt: what the last one ended with is no longer said.
      const stale = surface.dataModel.get(outcomePath(scope));
      this.apply([
        ...(stale === undefined || stale === null
          ? []
          : [{version: PROTOCOL_VERSION, updateDataModel: {surfaceId, path: outcomePath(scope), value: null}}]),
        {
          version: PROTOCOL_VERSION,
          updateDataModel: {
            surfaceId,
            path: pendingPath(scope),
            // A merge: an overlay the catalog wrote before dispatching
            // (an optimistic row move, catalog 3.86) survives.
            value: {...(existing || {}), ...pendingEntry(functionCallId, args, args && args.context)},
          },
        },
      ]);
    }
    if (args && args.name === "prompt") this.watchPrompt(surfaceId, args.context, functionCallId);

    let response;
    try {
      const value = await this.processor.callAgentFunction(surfaceId, ashActionCall(args), {
        functionCallId,
        timeoutMs: this.deps.actionTimeoutMs,
      });
      response = {value};
    } catch (error) {
      response = {error: rpcError(error)};
      // Any other failure was answered by the agent, whose batch already
      // wrote /ui/feedback. A later action owning the feedback keeps it,
      // and a quiet call never owns it.
      if (response.error.code === "TIMEOUT" && this.feedbackCallId(surfaceId) === functionCallId) {
        this.writeFeedback(
          surfaceId,
          slowFeedback(this.feedbackText(surfaceId, "slow"), functionCallId),
        );
      }
    }

    // A row that opens its own page (catalog 3.89): the dispatch was the
    // server's validation of the link; on acceptance the transport
    // navigates, as it would for the linked cell's anchor (ADR 0059).
    if (!response.error && args && args.name === "open_surface" && args.context) {
      this.openSurface({
        surface: args.context.surface,
        recordId: args.context.recordId,
        query: args.context.query,
      });
    }

    if (fetches) this.trackFetch(surfaceId, functionCallId, false);
    this.markPending(functionCallId, false);
    this.recordMetrics("action", {
      surfaceId,
      name: args && args.name,
      durationMs: Date.now() - startedAt,
      outcome: response.error ? "error" : "ok",
    });

    // A call that ends without a response (TIMEOUT with no answer,
    // CANCELLED, a transport failure) has no batch to clear its pending
    // entry: clear it here. A call the agent answered stays, until its
    // batch's agentFunctionResponse settles it in processMessages.
    if (response.error) this.closeScopedCall(functionCallId, surfaceId);

    if (this.el && typeof this.el.dispatchEvent === "function") {
      this.el.dispatchEvent(
        new CustomEvent(ACTION_RESPONSE_EVENT, {
          bubbles: true,
          detail: {functionCallId, surfaceId, response},
        }),
      );
    }

    return response.value;
  },

  /**
   * Settles every call whose `agentFunctionResponse` is in `batch`: drops
   * its pending entry and, when the batch's feedback says the call failed,
   * writes the error under the call's outcome path (catalog 3.86).
   */
  settleScopedCalls(batch) {
    if (!this.processor) return;
    for (const message of batch || []) {
      const callId = respondedCallId(message);
      if (callId === undefined) continue;
      const record = this.calls.get(callId);
      if (!record) continue;
      this.calls.delete(callId);
      if (record.quiet) continue;

      const outcome = settledOutcome(
        batch,
        callId,
        record.args && record.args.context && record.args.context.recordId,
      );
      const writes = [
        {
          version: PROTOCOL_VERSION,
          updateDataModel: {
            surfaceId: record.surfaceId,
            path: pendingPath(record.scope),
            value: null,
          },
        },
      ];
      if (outcome && this.surfaceExists(record.surfaceId)) {
        writes.push({
          version: PROTOCOL_VERSION,
          updateDataModel: {
            surfaceId: record.surfaceId,
            path: outcomePath(record.scope),
            value: outcome,
          },
        });
      }
      this.apply(writes);
    }
  },

  /**
   * Instrumentation (catalog 3.86): a ring of the last 200 records and a
   * bubbling `ash-a2ui:metrics` event per record, exposed as
   * `el._ashA2uiMetrics` — `push` bytes per applied batch, `action`
   * duration and outcome per settled call, and `remount` whenever a
   * createSurface is applied for a surface the processor already held.
   */
  recordMetrics(kind, fields) {
    if (!this.metrics) this.metrics = [];
    if (kind === "push") this._lastPush = fields.surfaceId;
    if (kind === "remount") this._lastRemount = fields.surfaceId;
    const record = {kind, at: Date.now(), ...fields};
    this.metrics.push(record);
    if (this.metrics.length > 200) this.metrics.shift();

    if (this.el) {
      if (typeof this.el.dispatchEvent === "function") {
        this.el.dispatchEvent(new CustomEvent("ash-a2ui:metrics", {bubbles: true, detail: record}));
      }

      try {
        this.el._ashA2uiMetrics = this.metrics;
      } catch {
        // A container that accepts no expando carries the ring anyway.
      }
    }
  },

  /** Clears one call's pending entry when it ends without a response. */
  closeScopedCall(functionCallId, surfaceId) {
    const record = this.calls.get(functionCallId);
    if (!record || record.quiet) {
      this.calls.delete(functionCallId);
      return;
    }
    this.calls.delete(functionCallId);
    if (!this.processor || !this.surfaceExists(surfaceId)) return;
    this.apply([
      {
        version: PROTOCOL_VERSION,
        updateDataModel: {surfaceId, path: pendingPath(record.scope), value: null},
      },
    ]);
  },

  /**
   * Counts the surface's data fetches in flight and writes the reserved
   * `/ui/loading` flag (and its `/ui/loading_visible` zero-or-one list, see
   * `AshA2ui.Loading`) when the first starts and the last is answered or
   * times out, so an earlier answer never hides a later fetch's loading row.
   */
  trackFetch(surfaceId, functionCallId, started) {
    if (!this.fetching) this.fetching = new Map();
    const calls = this.fetching.get(surfaceId) || new Set();
    const before = calls.size;
    if (started) calls.add(functionCallId);
    else calls.delete(functionCallId);
    this.fetching.set(surfaceId, calls);
    if ((before === 0) !== (calls.size === 0)) this.writeLoading(surfaceId, calls.size > 0);
  },

  /** Writes the reserved `/ui/loading` flag and `/ui/loading_visible` list. */
  writeLoading(surfaceId, loading) {
    if (!this.processor || !this.surfaceExists(surfaceId)) return;
    this.apply([
      {version: PROTOCOL_VERSION, updateDataModel: {surfaceId, path: "/ui/loading", value: loading}},
      {
        version: PROTOCOL_VERSION,
        updateDataModel: {surfaceId, path: "/ui/loading_visible", value: loading ? [{id: "on"}] : []},
      },
    ]);
  },

  /**
   * Writes the surface's `/ui/feedback` map locally, through the
   * renderer's own data model: the 0-RTT pending and timeout states.
   */
  writeFeedback(surfaceId, value) {
    if (!this.processor || !this.surfaceExists(surfaceId)) return;
    this.apply([{version: PROTOCOL_VERSION, updateDataModel: {surfaceId, path: FEEDBACK_PATH, value}}]);
  },

  /**
   * The surface's own words for a feedback state the hook writes (`pending`
   * or `slow`, under `/ui/feedback_text`), else the configured default.
   */
  feedbackText(surfaceId, key) {
    const surface = this.processor && this.processor.getSurface(surfaceId);
    const text = surface ? surface.dataModel.get(`${FEEDBACK_TEXT_PATH}/${key}`) : undefined;
    if (typeof text === "string" && text !== "") return text;
    return key === "slow" ? this.deps.slowMessage : this.deps.pendingMessage;
  },

  /** The `functionCallId` the surface's `/ui/feedback` belongs to. */
  feedbackCallId(surfaceId) {
    const surface = this.processor && this.processor.getSurface(surfaceId);
    return surface ? surface.dataModel.get(`${FEEDBACK_PATH}/functionCallId`) : undefined;
  },

  /**
   * Removes the bootstrap skeleton once the first component tree is on
   * screen: wait for the surface element's first update (Lit
   * `updateComplete`) so no blank frame appears between skeleton and tree,
   * falling back to the next frame for renderers without that API.
   */
  dismissSkeleton() {
    const skeleton = this.skeletonEl;
    if (!skeleton) return;
    this.skeletonEl = null;

    const remove = () => {
      if (skeleton.parentNode) skeleton.parentNode.removeChild(skeleton);
      this.restoreScroll();
    };

    const host = this.surfaceEl;
    if (host && host.updateComplete && typeof host.updateComplete.then === "function") {
      host.updateComplete.then(remove, remove);
    } else {
      requestAnimationFrame(remove);
    }
  },

  /**
   * Puts the page back at `scrollTarget` once (see "Back returns to where the
   * person was" in the header): again on each frame while the page is still
   * too short to reach it, for up to `SCROLL_RESTORE_MS`, and never after the
   * person has moved the page themselves.
   */
  restoreScroll() {
    const target = this.scrollTarget;
    this.scrollTarget = null;
    if (typeof target !== "number") return;

    const deadline = Date.now() + SCROLL_RESTORE_MS;
    let taken = false;
    const take = () => {
      taken = true;
    };
    const stop = () => {
      for (const kind of SCROLL_TAKEN_BY) window.removeEventListener(kind, take, true);
      this.stopScrollRestore = null;
    };
    for (const kind of SCROLL_TAKEN_BY) window.addEventListener(kind, take, {capture: true, passive: true});
    this.stopScrollRestore = stop;

    const attempt = () => {
      if (taken || !this.stopScrollRestore) return stop();
      window.scrollTo(0, target);
      if (Math.abs(window.scrollY - target) <= 1 || Date.now() > deadline) return stop();
      requestAnimationFrame(attempt);
    };
    requestAnimationFrame(attempt);
  },

  /** Renders the bootstrap skeleton (see "Zero jank" in the header). */
  renderSkeleton() {
    if (this.skeletonEl) return;
    const skeleton = document.createElement("div");
    skeleton.setAttribute("data-ash-a2ui-skeleton", "");
    skeleton.innerHTML = SKELETON_MARKUP;
    this.el.appendChild(skeleton);
    this.skeletonEl = skeleton;
  },

  /**
   * Scrolls the freshly opened record-task panel into view and focuses its
   * first field, client-side. Waits for the surface's pending render plus a
   * frame so the panel's DOM exists and has layout.
   */
  schedulePanelReveal() {
    if (typeof requestAnimationFrame !== "function") return;
    const run = () => this.revealPanel();
    const host = this.surfaceEl;
    if (host && host.updateComplete && typeof host.updateComplete.then === "function") {
      host.updateComplete.then(() => requestAnimationFrame(run), run);
    } else {
      requestAnimationFrame(() => requestAnimationFrame(run));
    }
  },

  revealPanel() {
    const host = this.surfaceEl;
    if (!host) return;

    const panel = PANEL_IDS.map((id) => queryDeep(host, `#${id}`)).find(
      (element) => element && laidOut(element),
    );
    if (!panel) return;

    try {
      panel.scrollIntoView({block: "start", behavior: "instant"});
    } catch {
      panel.scrollIntoView();
    }

    // The admin recordPanel moves focus itself (heading on open, restore on
    // close); stay out of the way when focus already lives in the panel.
    if (activeInside(panel)) return;

    const field = firstFieldDeep(panel);
    if (field) {
      try {
        field.focus({preventScroll: false});
      } catch {
        field.focus();
      }
    }
  },

  /**
   * Records the values a prompt dialog shows as its `prompt` call goes out
   * (see "Prompt pre-fill"). The entry lives until the agent answers the
   * call, also after a timeout: a late pre-fill still keeps the edits. An
   * act's call (3.91) names its button in `action` and the action whose
   * values it fills in `prompt`.
   */
  watchPrompt(surfaceId, context, functionCallId) {
    const action = context && (typeof context.prompt === "string" ? context.prompt : context.action);
    const dataModel = this.surfaceDataModel(surfaceId);
    if (typeof action !== "string" || !dataModel) return;
    this.pendingPrompts.set(functionCallId, {
      surfaceId,
      action,
      root: dataModel.get("/"),
      values: copyJson(dataModel.get(`/prompt/values/${action}`)),
    });
  },

  /**
   * The person's edits to each pending prompt, for `keepPromptEdits`: the
   * current value and select state of every field changed since its call
   * went out.
   */
  promptEdits() {
    const prompts = [];
    if (!this.pendingPrompts) return prompts;
    for (const {surfaceId, action, values: before} of this.pendingPrompts.values()) {
      const dataModel = this.surfaceDataModel(surfaceId);
      if (!dataModel) continue;
      const current = dataModel.get(`/prompt/values/${action}`);
      const values = {};
      const selects = {};
      for (const field of editedPromptFields(before, current)) {
        values[field] = copyJson(current && current[field]);
        const state = dataModel.get(`/prompt/select/${action}/${field}`);
        if (state !== undefined) selects[field] = copyJson(state);
      }
      prompts.push({surfaceId, action, values, selects});
    }
    return prompts;
  },

  /**
   * A write of the whole data model (a refresh, a re-bootstrap) replaced
   * what the dialog showed: the comparison starts over from it.
   */
  rebasePrompts() {
    if (!this.pendingPrompts) return;
    for (const prompt of this.pendingPrompts.values()) {
      const dataModel = this.surfaceDataModel(prompt.surfaceId);
      if (!dataModel || dataModel.get("/") === prompt.root) continue;
      prompt.root = dataModel.get("/");
      prompt.values = copyJson(dataModel.get(`/prompt/values/${prompt.action}`));
    }
  },

  /** Remembers the values each form was opened with, and takes what is new in its record. */
  followForms(batch) {
    for (const message of batch) {
      const created = message && message.createSurface;
      if (created) this.openForms.set(created.surfaceId, copyJson(created.dataModel?.form) || {});
      const update = message && message.updateDataModel;
      if (!update) continue;
      if (wholeModel(update)) this.openForms.set(update.surfaceId, copyJson(update.value?.form) || {});
      if (update.path === "/form") this.openForms.set(update.surfaceId, copyJson(update.value) || {});
    }
    if (batch.some((message) => message?.updateDataModel?.path === LATEST_PATH)) this.takeLatest();
  },

  /** Writes what is new in the record of each open form into the fields that the person has not touched. */
  takeLatest() {
    if (!this.processor) return;
    const held = fieldInFocus();
    for (const [surfaceId, opened] of this.openForms) {
      const dataModel = this.surfaceDataModel(surfaceId);
      const latest = dataModel && dataModel.get(LATEST_PATH);
      if (!latest || typeof latest !== "object") continue;
      const here = held && held.surfaceId === surfaceId ? held.field : null;
      const take = fieldsToTake(opened, dataModel.get("/form"), latest.form, (field) => field === here);
      const writes = take.flatMap((field) => {
        opened[field] = copyJson(latest.form[field]);
        const select = latest.select && latest.select[field];
        // The name of what is chosen, and not the words that the person may be typing to choose another.
        const label = select && typeof select === "object" ? select.label : undefined;
        return [
          [`/form/${field}`, latest.form[field]],
          ...(label === undefined ? [] : [[`/select/${field}/label`, label]]),
        ];
      });
      if (writes.length === 0) continue;
      this.apply(
        writes.map(([path, value]) => ({
          version: PROTOCOL_VERSION,
          updateDataModel: {surfaceId, path, value: copyJson(value)},
        })),
      );
    }
  },

  /**
   * The rows of a refresh, with what the person typed into their cells. An
   * answer to the person's own action writes its rows as they are.
   */
  keepCells(batch) {
    const answer = batch.some((message) => respondedCallId(message) !== undefined);
    return this.keepCallState(this.rowsAsLists(batch)).map((message) => {
      const created = message && message.createSurface;
      if (created) {
        // Only a list with cells to type into has anything to keep.
        if (JSON.stringify(created.components || []).includes('"edit_cell"')) {
          this.sentRows.set(created.surfaceId, new Map(copyJson(recordLists("/records", created.dataModel?.records))));
        } else {
          this.sentRows.delete(created.surfaceId);
        }
        return message;
      }
      const update = message && message.updateDataModel;
      const sent = update && this.sentRows.get(update.surfaceId);
      if (!sent) return message;
      const whole = wholeModel(update);
      const lists = whole ? recordLists("/records", update.value?.records) : recordLists(update.path, update.value);
      if (lists.length === 0) return message;

      const dataModel = this.surfaceDataModel(update.surfaceId);

      const rows = lists.map(([path, value]) => {
        const kept = answer || whole || !dataModel ? value : keepCellEdits(value, sent.get(path), dataModel.get(path));
        sent.set(path, copyJson(value));
        return [path, kept];
      });
      if (whole) return message;
      const value = Array.isArray(update.value)
        ? rows[0][1]
        : {...update.value, ...Object.fromEntries(rows.map(([path, each]) => [path.split("/")[2], each]))};
      return {...message, updateDataModel: {...update, value}};
    });
  },

  /**
   * A refresh's per-row write (`/records/<i>`) as the write the catalogs read:
   * the catalogs bind a list as a whole (`/records`), and a write to one of
   * its rows does not reach that binding. The server keeps its payload small;
   * here the row is put into the list that is there, and the whole list is
   * written, in the order the batch gives them. Where there is no surface yet
   * to take the row, it stays as it is.
   */
  rowsAsLists(batch) {
    const lists = new Map();
    return batch.map((message) => {
      const update = message && message.updateDataModel;
      if (!update || wholeModel(update) || !RECORDS_ROW.test(update.path)) return message;
      const base = update.path.replace(/\/\d+$/, "");
      const key = `${update.surfaceId}${base}`;
      if (!lists.has(key)) {
        const dataModel = this.surfaceDataModel(update.surfaceId);
        const current = dataModel ? dataModel.get(base) : undefined;
        if (!Array.isArray(current)) return message;
        lists.set(key, current.slice());
      }
      const list = lists.get(key);
      list[Math.min(Number(update.path.match(/(\d+)$/)[1]), list.length)] = copyJson(update.value);
      return {...message, updateDataModel: {...update, path: base, value: list.slice()}};
    });
  },

  /**
   * A write of the whole model (a refresh that rewrites `/`: a PubSub push, a
   * change of the address) is not an answer, and must not end the calls that
   * are out. Their pending entries and the errors they settled with live only
   * here (catalog 3.86): the server cannot send them, so the write carries
   * what is there.
   */
  keepCallState(batch) {
    return keepCallState(batch, (surfaceId) => this.surfaceDataModel(surfaceId));
  },

  /** The control of a list's row that has the focus, and the record it is on, or null. */
  focusedRow() {
    if (!this.surfaceEl || !this.surfaceEl.isConnected) return null;
    const path = activePath();
    if (!path.includes(this.surfaceEl)) return null;
    // A dialog is of its record, and stays where it is.
    if (path.some((node) => node.matches && node.matches("dialog, [role=dialog]"))) return null;
    const component = path.find((node) => node.context && node.context.dataContext);
    const place = component && ROW_PATH.exec(component.context.dataContext.path || "");
    if (!place) return null;
    const {surface} = component.context.dataContext;
    const [, list, index, rest = ""] = place;
    const id = surface.dataModel.get(`${list}/${index}/id`);
    if (id === undefined || id === null) return null;
    return {active: path[0], component, surface, list, index: Number(index), rest, id};
  },

  /** Moves the focus, and the caret, to where the record of `focused` is now. */
  followRow({active, component, surface, list, index, rest, id}) {
    const rows = surface.dataModel.get(list);
    const at = Array.isArray(rows) ? rows.findIndex((row) => row && row.id === id) : -1;
    if (at === index) return;
    const caret = caretOf(active);
    // Until its record's own control is there, a key must not reach another's.
    active.blur();
    if (at === -1) return;
    const modelId = component.context.componentModel.id;
    const path = `${list}/${at}${rest}`;
    const find = (tries) => {
      const there = elementsDeep(this.surfaceEl).find(
        ({context}) =>
          context && context.componentModel && context.componentModel.id === modelId && context.dataContext.path === path,
      );
      const control = there && queryDeep(there, active.localName);
      if (!control) {
        if (tries > 0) requestAnimationFrame(() => find(tries - 1));
        return;
      }
      if (activePath().length > 1) return;
      control.focus({preventScroll: true});
      if (caret) control.setSelectionRange(...caret);
    };
    Promise.resolve(this.surfaceEl.updateComplete).then(() => find(10));
  },

  /** The data model of a surface the processor holds, else null. */
  surfaceDataModel(surfaceId) {
    const surface = this.processor && this.processor.getSurface(surfaceId);
    return surface ? surface.dataModel : null;
  },

  /**
   * Whether the processor still holds a surface. After a LiveView re-join
   * the server bootstraps the surface again on this same hook instance; the
   * old surface must then be replaced, not created twice.
   */
  surfaceExists(surfaceId) {
    return Boolean(this.processor && this.processor.getSurface(surfaceId));
  },

  /**
   * Opens another surface on a record (reference links): the host's
   * `openSurface` callback when configured, else the `"a2ui:open_surface"`
   * LiveView event with `{surface, recordId, query}` (the server builds the
   * navigation target itself; a client-supplied href is never trusted).
   */
  openSurface(detail) {
    const surface = detail && detail.surface;
    if (typeof surface !== "string" || surface === "") return;
    const args = {surface};
    if (detail.recordId !== undefined && detail.recordId !== null && detail.recordId !== "") {
      args.recordId = String(detail.recordId);
    }
    if (detail.query && typeof detail.query === "object") args.query = detail.query;

    if (this.deps.openSurface) {
      this.deps.openSurface(args, {surfaceId: detail.surfaceId, href: detail.href});
      return;
    }
    this.pushEvent("a2ui:open_surface", args);
  },

  /**
   * Follows a live link inside the LiveView (see "Live links"): when the
   * click is a plain one on a `data-a2ui-live` link in this surface to an
   * address on this origin, stops the browser's navigation and runs the
   * LiveView's `navigate` or `patch` JS command. Otherwise does nothing, and
   * the browser follows the link.
   */
  followLiveLink(event) {
    const path = typeof event.composedPath === "function" ? event.composedPath() : [];
    const link = liveLinkOf(event, path, {container: this.el, location: globalThis.location});
    if (!link) return;
    const js = typeof this.js === "function" ? this.js() : null;
    if (!js || typeof js[link.kind] !== "function") return;
    event.preventDefault();
    js[link.kind](link.href);
  },
};

export default AshA2ui;
