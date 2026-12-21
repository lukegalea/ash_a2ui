/**
 * The pure half of the AshA2ui LiveView hook: the A2UI 1.0 contract between
 * the hook and `AshA2ui.LiveRenderer`, with no DOM or LiveView access. The
 * hook (`ash_a2ui_hook.js`) runs the side effects around it. Tested with
 * `node --test` (`mix js.test`).
 *
 *   - the ash_a2ui function catalog (`ASH_A2UI_CATALOG`, the document in
 *     `priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json`) and
 *     `createAshFunctionCatalog`, which binds its functions to code;
 *   - the `/ui/feedback` map: idle, pending and slow, and the quiet actions
 *     that write none;
 *   - `replaceExistingSurfaces`, which lets a re-joined LiveView bootstrap a
 *     surface the processor still holds;
 *   - `panelStateOf`, which reads the record-task panel's visibility from a
 *     message;
 *   - `liveLinkOf`, which says where a click on a live link goes.
 */

/** The protocol version on every message, in both directions. */
export const PROTOCOL_VERSION = "1.0";

/** The id of the ash_a2ui catalog (`AshA2ui.Encoder.ash_catalog_id/0`). */
export const ASH_A2UI_CATALOG_ID = "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1";

/** The data-model path of the one feedback map every surface carries. */
export const FEEDBACK_PATH = "/ui/feedback";

/**
 * The loading placeholder's markup (the boot skeleton, and a retained
 * inspector's slot header): bars whose colors, radii, spacing and shadows
 * come only from the `--a2ui-*` custom properties, so hosts theme it with
 * their surfaces; the fallbacks keep it legible before any theme loads.
 */
export const SLOT_SKELETON_MARKUP = `
<style>
  .ash-a2ui-slot-skeleton {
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
  .ash-a2ui-slot-skeleton__bar {
    height: 0.875rem;
    border-radius: var(--a2ui-border-radius, 0.5rem);
    background-color: var(--a2ui-color-secondary, rgba(148, 163, 184, 0.25));
    background-image: linear-gradient(90deg, transparent 0%, color-mix(in srgb, var(--a2ui-color-surface, #ffffff) 65%, transparent) 50%, transparent 100%);
    background-size: 200% 100%;
    animation: ash-a2ui-slot-skeleton 1.4s ease infinite;
  }
  .ash-a2ui-slot-skeleton__bar + .ash-a2ui-slot-skeleton__bar {
    width: 62%;
  }
  @keyframes ash-a2ui-slot-skeleton {
    0% { background-position: 200% 0; }
    100% { background-position: -200% 0; }
  }
</style>
<div class="ash-a2ui-slot-skeleton" role="status" aria-live="polite">
  <div class="ash-a2ui-slot-skeleton__bar"></div>
  <div class="ash-a2ui-slot-skeleton__bar"></div>
  <div class="ash-a2ui-slot-skeleton__bar"></div>
</div>
`;

/** What a call of this scope is waiting for, and what it came to: client-only
 * paths the hook writes (catalog 3.86). The server learns nothing of them. */
export const PENDING_ROOT = "/ui/pending";
export const OUTCOME_ROOT = "/ui/outcomes";

export function pendingPath(scope) {
  return `${PENDING_ROOT}/${encodeURIComponent(scope)}`;
}

export function outcomePath(scope) {
  return `${OUTCOME_ROOT}/${encodeURIComponent(scope)}`;
}

/**
 * The batch, with what the calls that are out hold put into any write of the
 * whole model (`/`): a refresh that rewrites it (a PubSub push, a change of
 * the address) is not an answer and must not end them. Their pending entries
 * and the errors they settled with live only on the client, so the server
 * cannot send them. `dataModelOf(surfaceId)` is the surface's data model, or
 * nothing.
 */
export function keepCallState(batch, dataModelOf) {
  const present = (entries) => entries && typeof entries === "object" && Object.keys(entries).length > 0;
  return batch.map((message) => {
    const update = message && message.updateDataModel;
    const whole = update && (update.path === "/" || update.path === "" || update.path === undefined);
    if (!whole || !update.value || typeof update.value !== "object") return message;
    const dataModel = dataModelOf(update.surfaceId);
    if (!dataModel) return message;
    const pending = dataModel.get(PENDING_ROOT);
    const outcomes = dataModel.get(OUTCOME_ROOT);
    if (!present(pending) && !present(outcomes)) return message;
    const ui = {...(update.value.ui || {})};
    if (present(pending)) ui.pending = {...structuredClone(pending), ...(ui.pending || {})};
    if (present(outcomes)) ui.outcomes = {...structuredClone(outcomes), ...(ui.outcomes || {})};
    return {...message, updateDataModel: {...update, value: {...update.value, ui}}};
  });
}

/**
 * The path segment that identifies a call's target: the action's name, what
 * it acts on, and the record it names. Two calls of the same action on the
 * same record share a scope — the latest wins — and a call on another record
 * has its own.
 */
export function actionScope(name, context = {}) {
  const target =
    name === "invoke" || name === "submit_form"
      ? (context && context.action) ?? ""
      : name === "context_select" || name === "context_clear"
        ? (context && context.context) ?? ""
        : "";
  const record = (context && (context.recordId ?? context.value)) ?? "";
  return [name, target, record].join("|");
}

/** What the hook remembers under a call's pending path while it waits. */
export function pendingEntry(call, args, context = {}) {
  return {
    call,
    action: args && args.name,
    recordId: (context && (context.recordId ?? context.value)) ?? null,
    startedAt: Date.now(),
  };
}

/**
 * The error a settled call wrote, from the batch that answers it: the last
 * `/ui/feedback` write of `callId`, and only when it says `error`. One push
 * carries exactly one call's follow-ups, ending in its
 * `agentFunctionResponse` — so a batch cannot mix two calls' feedback.
 * `recordId` comes from the caller's record of the call.
 */
export function settledOutcome(batch, callId, recordId = null) {
  let feedback = null;
  for (const message of batch || []) {
    const update = message && message.updateDataModel;
    if (
      update &&
      update.path === FEEDBACK_PATH &&
      update.value &&
      update.value.functionCallId === callId
    ) {
      feedback = update.value;
    }
  }
  if (!feedback || feedback.kind !== "error") return null;
  return {
    kind: "error",
    code: feedback.code,
    message: feedback.message,
    recordId: feedback.recordId ?? recordId,
  };
}

/**
 * Where a surface keeps the words the renderer writes into the feedback map
 * itself, in the surface's language: `pending` and `slow`
 * (`AshA2ui.Experience.initial_ui_state/1`).
 */
export const FEEDBACK_TEXT_PATH = "/ui/feedback_text";

/**
 * The ash_a2ui actions that report no outcome of their own: reads,
 * searches, picker and panel steps (`AshA2ui.ActionHandler.quiet_actions/0`,
 * kept equal by the Elixir tests). An `ashAction` call to one writes no
 * pending feedback, and the agent leaves `/ui/feedback` alone unless the
 * action fails, so a page turn or a search keystroke never replaces the
 * last outcome.
 */
export const QUIET_ACTIONS = Object.freeze([
  "query",
  "option_search",
  "context_search",
  "option_select",
  "nested_add",
  "nested_remove",
  "bulk_select",
  "prompt",
  "wizard_next",
  "wizard_back",
  "open_surface",
  "document_pane",
  "document_region",
  "preview_changes",
  "document_check",
  "tape",
  "world",
  "act_effects",
]);

/** Whether `ashAction` args name a quiet action (see `QUIET_ACTIONS`). */
export function quietAction(args) {
  return Boolean(args) && QUIET_ACTIONS.includes(args.name);
}

/** The searches whose answers can arrive out of order. */
export const SEARCH_ACTIONS = ["query", "option_search", "context_search"];

/**
 * What identifies a search, so two searches of one picker can be told
 * apart: the action, what it searches, and the words typed so far.
 */
export function searchKey(args) {
  const context = (args && args.context) || {};
  return [args && args.name, context.component ?? context.field ?? context.context ?? "", context.prompt ?? ""].join("|");
}

/**
 * The call ids in `batch` whose search a newer call of the same key has
 * superseded: their writes would put stale rows back. `callById` is the
 * caller's record of the calls it sent (call id → `{args}`); `latestByKey`
 * maps each search key to the newest call's id. One push carries exactly
 * one call's follow-ups, ending in its `agentFunctionResponse` — so every
 * `updateDataModel` here belongs to the call it answers, and dropping a
 * call's writes cannot drop another call's.
 */
export function staleSearchCalls(batch, latestByKey, callById) {
  const stale = new Set();
  for (const message of batch || []) {
    const response = message && message.agentFunctionResponse;
    const callId = response && response.functionCallId;
    if (callId === undefined) continue;
    const record = callById && callById.get(callId);
    if (!record || !record.args) continue;
    const latest = latestByKey.get(searchKey(record.args));
    if (latest !== undefined && latest !== callId) stale.add(callId);
  }
  return stale;
}

/**
 * `batch` without the stale calls' `updateDataModel` writes. Their
 * `agentFunctionResponse` stays, so every call still settles.
 */
export function withoutStaleWrites(batch, staleCallIds) {
  if (!staleCallIds || staleCallIds.size === 0) return batch;
  // One push carries one call's follow-ups: the batch's response names the
  // call whose writes these are. A stale batch keeps its response, so the
  // call still settles, and drops its data-model writes.
  let stale = false;
  for (const message of batch) {
    const response = message && message.agentFunctionResponse;
    if (response && staleCallIds.has(response.functionCallId)) stale = true;
  }
  if (!stale) return batch;
  return batch.filter((message) => !(message && message.updateDataModel));
}

/**
 * The ash_a2ui catalog document, kept equal to
 * `priv/a2ui/v1_0/catalogs/ash_a2ui/catalog.json` by the node tests. It
 * declares `ashAction` (renderer to agent: every server-handled
 * interaction) and `downloadFile` (agent to renderer: an export).
 */
export const ASH_A2UI_CATALOG = {
  $schema: "https://json-schema.org/draft/2020-12/schema",
  $id: "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1",
  protocolVersion: "1.0",
  title: "AshA2ui Function Catalog",
  description: "The functions an AshA2ui agent and renderer share beside the basic catalog: ashAction, which a renderer calls on the agent for every server-handled interaction, and downloadFile, which the agent calls on the renderer to deliver an export. It declares no components. The shipped LiveView hook (priv/js/ash_a2ui_hook.js) registers the implementations.",
  catalogId: "https://github.com/lukegalea/ash_a2ui/catalogs/ash_a2ui/v1",
  components: {},
  functions: {
    ashAction: {
      type: "object",
      description: "Runs a named ash_a2ui action on the agent. The renderer sends it as callAgentFunction; the agent answers with agentFunctionResponse after its data-model updates.",
      returnType: "object",
      requiresUserActivation: true,
      properties: {
        "@call": {
          const: "ashAction"
        },
        args: {
          type: "object",
          properties: {
            name: {
              type: "string",
              description: "The action's name (submit_form, query, invoke, ...)."
            },
            sourceComponentId: {
              type: "string",
              description: "The id of the component the interaction came from."
            },
            context: {
              type: "object",
              description: "The action's inputs. Bindings resolve against the data model before the call is sent.",
              additionalProperties: {
                $ref: "common_types.json#/$defs/DynamicValue"
              }
            }
          },
          required: [
            "name"
          ],
          unevaluatedProperties: false
        }
      },
      required: [
        "@call",
        "args"
      ]
    },
    downloadFile: {
      type: "object",
      description: "Downloads a file the agent generated: exactly one of dataUrl (an inline data: URL, how AshA2ui delivers CSV exports) or url (a signed download URL, for hosts that upload instead of inlining), saved under filename. The agent sends it as callRendererFunction after an export. This function has no return value.",
      returnType: "void",
      allowedCallers: "agentOnly",
      properties: {
        "@call": {
          const: "downloadFile"
        },
        args: {
          type: "object",
          properties: {
            filename: {
              type: "string",
              description: "The name the downloaded file is saved under."
            },
            mimeType: {
              type: "string",
              description: "The file's MIME type (informational; the URL's own type wins where applicable)."
            },
            dataUrl: {
              type: "string",
              pattern: "^data:",
              description: "The file content as a data: URL."
            },
            url: {
              type: "string",
              format: "uri",
              description: "A (signed) URL the file is downloaded from."
            }
          },
          required: [
            "filename"
          ],
          oneOf: [
            {
              required: [
                "dataUrl"
              ]
            },
            {
              required: [
                "url"
              ]
            }
          ],
          unevaluatedProperties: false
        }
      },
      required: [
        "@call",
        "args"
      ]
    }
  },
  $defs: {
    anyComponent: {
      not: {}
    },
    anyFunction: {
      oneOf: [
        {
          $ref: "#/functions/ashAction"
        },
        {
          $ref: "#/functions/downloadFile"
        }
      ]
    }
  }
};

/**
 * Builds the ash_a2ui catalog with executable functions: the schemas come
 * from `ASH_A2UI_CATALOG` through `Catalog.fromJson`, the code from
 * `implementations` (`{ashAction, downloadFile}`, each
 * `(args, dataContext) => value`). `Catalog` is the `@a2ui/web_core` class.
 */
export function createAshFunctionCatalog(Catalog, implementations) {
  const schemas = Catalog.fromJson(ASH_A2UI_CATALOG);

  const functions = [...schemas.functions.values()].map((api) => {
    const execute = implementations[api.name];
    if (typeof execute !== "function") {
      throw new Error(`createAshFunctionCatalog: no implementation for ${api.name}`);
    }

    return {
      name: api.name,
      returnType: api.returnType,
      schema: api.schema,
      allowedCallers: api.allowedCallers,
      requiresUserActivation: api.requiresUserActivation,
      description: api.description,
      execute,
    };
  });

  return schemas.withEntries([], functions);
}

/**
 * The full `/ui/feedback` map. The server writes the whole map on every
 * settled action, so a stale pending entry can never survive a write.
 * `kind` is `""` (idle), `"pending"`, `"success"`, `"warning"` or
 * `"error"`; `extra` may set `code`, `functionCallId`, `result` and
 * `resultText`.
 */
export function feedback(kind = "", message = "", extra = {}) {
  return {kind, message, code: "", functionCallId: "", result: {}, resultText: "", ...extra};
}

/** The feedback written the moment an `ashAction` call goes out. */
export function pendingFeedback(message, functionCallId) {
  return feedback("pending", message, {functionCallId});
}

/**
 * The feedback written when an `ashAction` call has gone unanswered past the
 * watchdog. The agent may still be running the action, so the call stays
 * pending (`kind: "pending"`, `code: "TIMEOUT"`): busy controls stay busy
 * and nothing invites a second submit. The agent's late outcome replaces it.
 */
export function slowFeedback(message, functionCallId) {
  return feedback("pending", message, {code: "TIMEOUT", functionCallId});
}

/** The `ashAction` FunctionCall for the given args. */
export function ashActionCall(args) {
  return {"@call": "ashAction", catalogId: ASH_A2UI_CATALOG_ID, args};
}

/**
 * The `{code, message}` of a rejected agent function call. web_core rejects
 * with an `A2uiRpcError` whose `details` hold the agent's own error object;
 * its `message` carries a `[CODE]` prefix, so the details win.
 */
export function rpcError(error) {
  const details = error && error.details;
  if (details && typeof details === "object" && typeof details.code === "string") {
    return {code: details.code, message: String(details.message ?? "")};
  }

  return {
    code: (error && typeof error.code === "string" && error.code) || "UNKNOWN_ERROR",
    message: String((error && error.message) || error || ""),
  };
}

/**
 * Makes a message batch safe to feed a processor that already holds some
 * surfaces. A page that re-joins its LiveView (a dropped socket, a crashed
 * process) keeps this hook instance, and the server then bootstraps the
 * surface again: a `createSurface` for an id the processor still holds
 * would be rejected. Each such message is preceded by a `deleteSurface` for
 * the same id, so the old surface is disposed (its subscriptions released)
 * and the new one replaces it.
 *
 * `exists(surfaceId)` says whether the processor holds the surface now.
 * Ids created earlier in the same batch count as existing, and a
 * `deleteSurface` in the batch clears the id. Returns a new array; the
 * messages themselves are not modified.
 */
export function replaceExistingSurfaces(messages, exists) {
  const live = new Map();
  const isLive = (id) => (live.has(id) ? live.get(id) : Boolean(exists(id)));
  const out = [];

  for (const message of messages) {
    const created = message && message.createSurface;
    const deleted = message && message.deleteSurface;

    if (created && created.surfaceId !== undefined) {
      if (isLive(created.surfaceId)) {
        out.push({version: PROTOCOL_VERSION, deleteSurface: {surfaceId: created.surfaceId}});
      }
      live.set(created.surfaceId, true);
    } else if (deleted && deleted.surfaceId !== undefined) {
      live.set(deleted.surfaceId, false);
    }

    out.push(message);
  }

  return out;
}

// The panel visibility sentinel is a zero-or-one list (`[]` hidden,
// `[...]` visible; AshA2ui.Experience.sentinel/1).
function panelVisibleSentinel(value) {
  return Array.isArray(value) && value.length > 0;
}

function panelOfModel(model) {
  const panel = model && model.ui && model.ui.panel;
  return panel ? panelVisibleSentinel(panel.visible) : null;
}

/**
 * The record-task panel state a message carries, if any: the data model a
 * `createSurface` bootstraps, a `/ui/panel` write from the action handler,
 * or a write of the whole data model (an omitted path or `/`). Returns
 * true | false | null (the message carries no panel state).
 */
export function panelStateOf(message) {
  if (!message) return null;

  if (message.createSurface) return panelOfModel(message.createSurface.dataModel);

  if (!message.updateDataModel) return null;
  const {path, value} = message.updateDataModel;

  if (path === "/ui/panel") return panelVisibleSentinel(value && value.visible);
  if (path === undefined || path === "/" || path === "") return panelOfModel(value);

  return null;
}

// --- Prompt pre-fill --------------------------------------------------------
//
// A row action with `prompt_fields` opens its dialog at once and asks the
// agent for the pre-fill (`prompt`), which writes the whole
// /prompt/values/<action> map (and /prompt/select/<action>, the label state
// of its searchable and scoped selects) when it lands. A person can type
// into the dialog before then. The pre-fill must not replace what they
// typed: Confirm sends /prompt/values/<action>, so an overwritten field
// would send a value the person never entered (often a blank).
//
// The hook keeps the values the dialog showed when the `prompt` call went
// out. A field whose value differs from that when the pre-fill arrives was
// edited by the person: the pre-fill write keeps the person's value, and
// that field's select state, and fills only the fields left untouched.

/** Whether two data-model values (JSON shapes) are equal. */
function sameValue(a, b) {
  if (a === b) return true;
  if (typeof a !== "object" || typeof b !== "object" || a === null || b === null) return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const keys = Object.keys(a);
  if (keys.length !== Object.keys(b).length) return false;
  return keys.every((key) => Object.prototype.hasOwnProperty.call(b, key) && sameValue(a[key], b[key]));
}

function plainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * The fields of a prompt's values map the person changed: those whose
 * value in `current` differs from `before` (the map when the `prompt` call
 * went out). Returns the list of field names.
 */
export function editedPromptFields(before, current) {
  const was = plainObject(before) ? before : {};
  const now = plainObject(current) ? current : {};
  const fields = new Set([...Object.keys(was), ...Object.keys(now)]);
  return [...fields].filter((field) => !sameValue(was[field], now[field]));
}

function overlay(value, kept) {
  const out = plainObject(value) ? {...value} : {};
  for (const [field, keptValue] of Object.entries(kept)) {
    if (keptValue === undefined) delete out[field];
    else out[field] = keptValue;
  }
  return out;
}

/**
 * Admin catalog 3.11: where a surface holds a person's unsaved changes to its
 * editable cards (`{<card>: {recordId, values: {<field>: value}}}`), until a
 * save bar saves or discards them.
 */
export const EDITS_PATH = "/ui/edits";

/**
 * Admin catalog 3.15: where a surface holds the values the server worked out
 * again with the unsaved changes (`{<context>: {<field>: {value, steps?}}}`).
 */
export const PREVIEW_PATH = "/ui/preview";

/**
 * Rewrites the writes in `messages` that would replace a surface's unsaved
 * changes so they keep them: a write of the whole data model (`/`), of
 * `/ui`, or a surface created again over one the processor holds. Only the
 * server's own write of `/ui/edits` (a save, which clears them) replaces
 * them. `editsOf(surfaceId)` returns the surface's current changes, or
 * null/undefined/{} when it has none. With the changes it keeps the values
 * worked out from them (3.15, `/ui/preview`), which `previewOf(surfaceId)`
 * returns the same way. Returns a new array; the messages themselves are
 * not modified.
 */
export function keepUnsavedEdits(messages, editsOf, previewOf = () => null) {
  const nonEmpty = (value) => (value && typeof value === "object" && Object.keys(value).length > 0 ? value : null);
  const kept = new Map();
  const keptFor = (surfaceId) => {
    if (!kept.has(surfaceId)) {
      const edits = nonEmpty(editsOf(surfaceId));
      const preview = edits ? nonEmpty(previewOf(surfaceId)) : null;
      kept.set(surfaceId, edits ? (preview ? {edits, preview} : {edits}) : null);
    }
    return kept.get(surfaceId);
  };
  const withUi = (ui, keep) => ({...(ui && typeof ui === "object" ? ui : {}), ...keep});
  const withEdits = (model, keep) => {
    const base = model && typeof model === "object" ? model : {};
    return {...base, ui: withUi(base.ui, keep)};
  };

  return messages.map((message) => {
    const update = message && message.updateDataModel;
    if (update && (update.path === "/" || update.path === "" || update.path === undefined)) {
      const keep = keptFor(update.surfaceId);
      return keep ? {...message, updateDataModel: {...update, value: withEdits(update.value, keep)}} : message;
    }
    if (update && update.path === "/ui") {
      const keep = keptFor(update.surfaceId);
      return keep ? {...message, updateDataModel: {...update, value: withUi(update.value, keep)}} : message;
    }
    const create = message && message.createSurface;
    if (create && create.dataModel) {
      const keep = keptFor(create.surfaceId);
      return keep ? {...message, createSurface: {...create, dataModel: withEdits(create.dataModel, keep)}} : message;
    }
    return message;
  });
}

/**
 * Admin catalog 3.22: where a surface holds the drafts of its editable
 * documents (`{<document>: {values, rows}}`), until a submit.
 */
export const DOCUMENT_DRAFTS_PATH = "/ui/document";

/**
 * Rewrites the writes in `messages` that would replace a surface's
 * editable-document drafts so they keep them: a write of the whole data
 * model (`/`) or of `/ui` (a refresh). A surface created again starts from
 * the server's drafts (its document may be another one), and so does the
 * server's own write of a `/ui/document/<name>`. `draftsOf(surfaceId)`
 * returns the surface's current drafts, or null/undefined/{} when it has
 * none. Returns a new array; the messages themselves are not modified.
 */
export function keepDocumentDrafts(messages, draftsOf) {
  const kept = new Map();
  const keptFor = (surfaceId) => {
    if (!kept.has(surfaceId)) {
      const drafts = draftsOf(surfaceId);
      kept.set(surfaceId, drafts && typeof drafts === "object" && Object.keys(drafts).length > 0 ? drafts : null);
    }
    return kept.get(surfaceId);
  };
  const withDrafts = (ui, drafts) => ({...(ui && typeof ui === "object" ? ui : {}), document: drafts});

  return messages.map((message) => {
    const update = message && message.updateDataModel;
    if (!update) return message;
    const whole = update.path === "/" || update.path === "" || update.path === undefined;
    if (!whole && update.path !== "/ui") return message;
    const drafts = keptFor(update.surfaceId);
    if (!drafts) return message;
    if (update.path === "/ui") return {...message, updateDataModel: {...update, value: withDrafts(update.value, drafts)}};
    const base = update.value && typeof update.value === "object" ? update.value : {};
    return {...message, updateDataModel: {...update, value: {...base, ui: withDrafts(base.ui, drafts)}}};
  });
}

/**
 * Rewrites the pre-fill writes in `messages` so they keep what the person
 * typed. `prompts` lists the open prompts awaiting their pre-fill, each
 * `{surfaceId, action, values, selects}`: `values` maps each edited field
 * to its current value, `selects` maps each edited field to its current
 * /prompt/select state (absent when it has none). Only a write of the
 * whole `/prompt/values/<action>` or `/prompt/select/<action>` map is
 * rewritten; every other message is passed through. Returns a new array;
 * the messages themselves are not modified.
 */
export function keepPromptEdits(messages, prompts) {
  const edited = prompts.filter((prompt) => Object.keys(prompt.values).length > 0);
  if (edited.length === 0) return messages;

  return messages.map((message) => {
    const update = message && message.updateDataModel;
    if (!update) return message;

    for (const prompt of edited) {
      if (update.surfaceId !== prompt.surfaceId) continue;
      const kept =
        update.path === `/prompt/values/${prompt.action}`
          ? prompt.values
          : update.path === `/prompt/select/${prompt.action}`
            ? prompt.selects
            : null;
      if (kept) return {...message, updateDataModel: {...update, value: overlay(update.value, kept)}};
    }

    return message;
  });
}

// --- A refresh beside a person at work ----------------------------------------
//
// A refresh nobody asked for (`AshA2ui.Refresh`) leaves out what a person
// holds, so most of keeping it is done by the server. Two things are left to
// the renderer, which alone knows what the person touched: the values that an
// open form takes of its record when that changed, and the text typed into
// cells of a list, which is in the records themselves.

/**
 * Where a refresh puts what is new in the record of the open edit form:
 * `{"form": {<field>: value}, "select": {<field>: state}}`, the fields that
 * are not what the form was opened with. A write of `/ui/panel` (the panel
 * opens on another record, or closes) removes it.
 */
export const LATEST_PATH = "/ui/panel/latest";

// An input that was never filled holds nothing, whichever way that is said.
const blank = (value) => value === undefined || value === null || value === "";

/**
 * The fields of an open form that take their new value: those in `latest`
 * whose value in `form` is still the one the form was `opened` with. A field
 * the person changed or cleared keeps what they made of it, and so does one
 * that `held(field)` says they are in.
 */
export function fieldsToTake(opened, form, latest, held = () => false) {
  const same = (a, b) => (blank(a) && blank(b)) || sameValue(a, b);
  return Object.keys(latest || {}).filter(
    (field) =>
      same(form?.[field], opened?.[field]) && !same(form?.[field], latest[field]) && !held(field),
  );
}

const RECORDS = /^\/records(\/[^/]+)?$/;
const RECORDS_ROW = /^\/records(\/[^/]+)?\/\d+$/;

/** The lists of rows in what is at `path`, `/records` or `/records/<table>`: `[[path, rows], ...]`. A per-row write (`/records/3`, `/records/<table>/3`) is one row. */
export function recordLists(path, value) {
  if (RECORDS_ROW.test(path)) return [[path, value]];
  if (!RECORDS.test(path)) return [];
  if (Array.isArray(value)) return [[path, value]];
  if (path !== "/records" || !plainObject(value)) return [];
  return Object.entries(value).flatMap(([table, rows]) =>
    Array.isArray(rows) ? [[`/records/${table}`, rows]] : [],
  );
}

const byId = (rows) =>
  new Map((Array.isArray(rows) ? rows : []).filter((row) => row && !blank(row.id)).map((row) => [row.id, row]));

/**
 * `rows` with what a person typed into their cells and has not saved. The
 * inputs of `editable` cells are bound to the records themselves, so what was
 * typed is what differs between the rows as they were `sent` and as they are
 * now (`current`), by the record's id. A value that the new row masks is
 * never put back.
 */
export function keepCellEdits(rows, sent, current) {
  const was = byId(sent);
  const now = byId(current);
  return rows.map((row) => {
    const before = was.get(row?.id);
    const typed = now.get(row?.id);
    if (!before || !typed) return row;
    const edits = Object.keys(typed).filter(
      (field) =>
        field in row &&
        row._masked?.[field] === undefined &&
        !sameValue(typed[field], before[field]) &&
        !(blank(typed[field]) && blank(before[field])),
    );
    if (edits.length === 0) return row;
    // With what the server said of it when it refused to save it.
    const said = edits.map((field) => `_error_${field}`).filter((key) => !blank(typed[key]));
    return {...row, ...Object.fromEntries([...edits, ...said].map((field) => [field, typed[field]]))};
  });
}

/**
 * The attribute a renderer puts on a link the surface declared live (admin
 * catalog 3.7: a breadcrumb step's `live`). Its value is the kind:
 * `"navigate"` (`push_navigate`, another LiveView) or `"patch"`
 * (`push_patch`, this LiveView's own address). The AshA2ui hook follows a
 * plain click on it inside the LiveView, from inside any shadow root of its
 * surface; LiveView's own `data-phx-link` handler cannot see that far, as it
 * reads the click's target, which a shadow root retargets to its host.
 * Without the hook the link is a normal link.
 */
export const LIVE_LINK_ATTRIBUTE = "data-a2ui-live";

/** The kinds a live link may name (`LIVE_LINK_ATTRIBUTE`'s values). */
export const LIVE_LINK_KINDS = Object.freeze(["navigate", "patch"]);

/**
 * Where a click on a live link goes inside the LiveView: `{kind, href}`
 * (`href` absolute), or null when the browser should follow the link
 * itself.
 *
 * `click` is the click event (or its `button`, modifier keys and
 * `defaultPrevented`), `path` its `composedPath()`, innermost first, and
 * `container` the hook's element: the search for the nearest element
 * carrying `LIVE_LINK_ATTRIBUTE` stops there. `location` is the page's
 * (`origin` and `href`). The link's address is its `href` property when it
 * has a string one (an anchor's, or a custom element's that resolves it),
 * else its `href` attribute.
 *
 * Null for a modified, middle or already handled click; for a link with a
 * `target` other than `_self` or a `download`; for an unknown kind, no
 * address, or an address on another origin.
 */
export function liveLinkOf(click, path, {container, location} = {}) {
  if (!click || click.defaultPrevented) return null;
  if (click.button > 0 || click.metaKey || click.ctrlKey || click.shiftKey || click.altKey) {
    return null;
  }
  if (!location || typeof location.origin !== "string") return null;

  for (const node of path || []) {
    if (node === container) return null;
    if (!node || typeof node.getAttribute !== "function") continue;
    const kind = node.getAttribute(LIVE_LINK_ATTRIBUTE);
    if (kind === null || kind === undefined) continue;
    if (!LIVE_LINK_KINDS.includes(kind)) return null;

    const target = node.getAttribute("target");
    if ((target && target !== "_self") || node.getAttribute("download") !== null) return null;

    const href = typeof node.href === "string" && node.href !== "" ? node.href : node.getAttribute("href");
    if (!href) return null;
    let url;
    try {
      url = new URL(href, location.href || location.origin);
    } catch {
      return null;
    }
    return url.origin === location.origin ? {kind, href: url.href} : null;
  }
  return null;
}
