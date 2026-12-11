/**
 * Admin catalog 3.22: the editable document (`editableDocument`).
 *
 * A template's text, sent by the server as blocks of runs, with each value
 * an action input edited where it sits. The element draws; the server
 * decides. Every word is the server's (labels, the pending tag, the
 * buttons' names), every value's state starts from the server's drafts,
 * and every value is parsed on the server: the element never works a
 * value out.
 *
 * The drafts live in the surface's data model at the `draft` binding
 * (`/ui/document/<name>`), written whole, never a path inside it:
 *
 *     {values: {<field>: {text, state}},
 *      rows: {<rows>: [{key, cells: {<column>: {text, state}}}]}}
 *
 * A value's state is `filled` (the system filled it in: waiting for a
 * review), `missing` (the system could not find it: waiting too, drawn as
 * its label), `reviewed`, `typed` or `empty`. Confirming a waiting value
 * reviews it (a missing one stays blank) and moves focus to the next one; keeping a changed text
 * makes it typed (or empty) and sends the `checkAction` envelope
 * (document_check, quiet), for the server to write each value's message
 * and the rows' totals to the `check` binding. `submitAction`
 * (document_submit) sends the drafts; the server parses them again and runs
 * the action. 3.25: with `submitWhilePending: false` the submit is disabled
 * while any value waits; the server hands the action the values still
 * waiting, from the same drafts, and the action is the rule. 3.30: with
 * `confirmPending`, a submit while any value waits opens the catalog's
 * confirm dialog (`confirmDialogTag`) first: cancel sends nothing, confirm
 * sends the submit with `confirmed: true` added to its context. 3.30:
 * `submitWorking` holds a blocking dialog over the document while the
 * submit runs, and `submitFailed` opens a dialog (retry, back) when its
 * outcome is an error that is not the values' own. 3.31: with `leaveGuard`,
 * once the drafts differ from those the source loaded
 * (`/document/<name>/loaded`), a click on a link out of the page opens the
 * confirm dialog (keep editing, or discard and follow the link), LiveView's
 * `phx:before-navigate` (back and forward) asks the same, and
 * `beforeunload` asks with the browser's own prompt. 3.31 also:
 * `secondaryAction`, a link before the submit; `firstPendingLabel`, a
 * control beside the pending tag that scrolls to the first value waiting
 * and focuses it; and `stateHelp`, a waiting value's help by its state.
 * 3.36: the secondary action's words can follow a host page value
 * (`labelPagePath`, picking one of `labels`).
 * 3.38: the document as a step of a flow. With `nextStep`, the bar's
 * primary button goes to the next page instead of submitting: it keeps the
 * document, the drafts and the check in the tab's session storage under
 * `carryKey` (`carriedStore`), and the element restores the drafts from
 * there when it is drawn again over the same loaded drafts. With
 * `carried: true` (a later page's `carried_document`), the element draws
 * only the bar, fills the document, drafts and check from that storage,
 * and its submit runs the action with them; nothing carried, the submit
 * is disabled. Neither the next step nor a carried page's secondary action
 * is leaving: the leave guard does not ask, and the carried drafts stay
 * unsaved until a successful submit (which clears them) or a discard.
 *
 * A value of kind `record` (3.24) is a choice of records: editing it opens a
 * search over its options (`/document/<name>/choices/<key>`, read by the
 * server as the actor), searched on the server through `searchAction`
 * (option_search) when the value is `searchable`, else narrowed by label
 * among the options sent. Picking one drafts `{text: label, value, state:
 * "typed"}`; the server reads the chosen value again on every check and on
 * the submit.
 *
 * The pure helpers below are the whole of that state, shared by the stock
 * element and a host's swap (ADR 0001, section 6): a swap subclasses the
 * stock element, draws from `documentView(props, editing)` (the element's
 * `view()`) and calls the element's `startEdit`, `keepEdit`, `cancelEdit`,
 * `confirm`, `removeRow`, `addRow`, `submit`, `goToFirstPending` (3.31),
 * and for a record choice `search` and `pick`. A drawn value carries `data-a2ui-hole` (its
 * address key) so focus can move to it; its value control carries
 * `data-a2ui-hole-value`.
 */

/** The states a value can be in. */
export const HOLE_STATES = Object.freeze(["filled", "missing", "reviewed", "typed", "empty"]);

/** The states waiting for a person: filled in, or not found, by the system. */
export const PENDING_STATES = Object.freeze(["filled", "missing"]);

/** Whether a value waits for a person to review it. */
export function pendingHole(hole) {
  return PENDING_STATES.includes(hole?.state);
}

/** The attribute a drawn value carries: its address key (`holeKey`). */
export const HOLE_ATTRIBUTE = "data-a2ui-hole";

/** The attribute the focusable control of a drawn value carries. */
export const HOLE_VALUE_ATTRIBUTE = "data-a2ui-hole-value";

const obj = (value) => (value && typeof value === "object" && !Array.isArray(value) ? value : {});
const list = (value) => (Array.isArray(value) ? value : []);
const str = (value) => (value === null || value === undefined ? "" : String(value));

/** A plain JSON copy of a draft map; an empty draft for anything else. */
export function copyDraft(draft) {
  const copy = obj(draft) === draft ? JSON.parse(JSON.stringify(draft)) : {};
  return {values: obj(copy.values), rows: obj(copy.rows)};
}

/**
 * A value's address: `{field}` for a value in the text, `{rows, key,
 * column}` for a cell of a rows table (the row by its draft key).
 */
export function holeKey(address) {
  if (!address) return "";
  return address.rows !== undefined
    ? `rows:${address.rows}:${address.key}:${address.column}`
    : `field:${address.field}`;
}

/** The address a `holeKey` names, or null. */
export function holeAddress(key) {
  const parts = str(key).split(":");
  if (parts[0] === "field" && parts.length === 2) return {field: parts[1]};
  if (parts[0] === "rows" && parts.length === 4) return {rows: parts[1], key: parts[2], column: parts[3]};
  return null;
}

/**
 * A value's `{text, state}` in `draft`, with `value` when it is a chosen
 * record (3.24); empty when it holds none.
 */
export function holeOf(draft, address) {
  const cell = address?.rows !== undefined
    ? obj(obj(list(obj(obj(draft).rows)[address.rows]).find((row) => row?.key === address.key)).cells)[address.column]
    : obj(obj(draft).values)[address?.field];
  const text = str(obj(cell).text);
  const state = HOLE_STATES.includes(obj(cell).state) ? obj(cell).state : text === "" ? "empty" : "typed";
  const value = str(obj(cell).value);
  return value === "" ? {text, state} : {text, state, value};
}

function withHole(draft, address, hole) {
  const next = copyDraft(draft);
  if (address.rows !== undefined) {
    const rows = list(next.rows[address.rows]);
    const row = rows.find((candidate) => candidate?.key === address.key);
    if (!row) return next;
    row.cells = {...obj(row.cells), [address.column]: hole};
  } else {
    next.values[address.field] = hole;
  }
  return next;
}

/** The rows of a rows field in `draft`, each `{key, cells}`. */
export function draftRows(draft, rows) {
  return list(obj(obj(draft).rows)[rows]).filter((row) => row && typeof row.key === "string");
}

/**
 * Every value's address in document order: the text's values as their
 * runs place them, each rows table's cells row by row. A field placed
 * twice is listed once, where it first appears.
 */
export function holeOrder(document, draft) {
  const seen = new Set();
  const out = [];
  const push = (address) => {
    const key = holeKey(address);
    if (seen.has(key)) return;
    seen.add(key);
    out.push(address);
  };
  for (const block of list(obj(document).blocks)) {
    if (block?.kind === "rows") {
      const columns = list(obj(obj(obj(document).rows)[block.field]).columns);
      for (const row of draftRows(draft, block.field)) {
        for (const column of columns) push({rows: block.field, key: row.key, column: column.field});
      }
    } else {
      for (const run of list(block?.runs)) if (typeof run?.field === "string") push({field: run.field});
    }
  }
  return out;
}

/** 3.31: the first value waiting in document order, or null when none does. */
export function firstPending(document, draft) {
  return holeOrder(document, draft).find((address) => pendingHole(holeOf(draft, address))) ?? null;
}

/**
 * 3.31: the bar's second action (`secondaryAction`) as drawn: `{label,
 * href, live}`, its href the host page's value at its `pagePath` when
 * `read(path)` has one; null when none is declared or it has no address.
 * 3.36: its label the entry of `labels` the host page's value at
 * `labelPagePath` picks, else `label`.
 */
export function secondaryAction(props, read = () => null) {
  const action = props?.secondaryAction;
  if (!action || typeof action !== "object") return null;
  const href = (action.pagePath && str(read(action.pagePath))) || str(action.href);
  if (href === "") return null;
  const picked = action.labelPagePath ? str(read(action.labelPagePath)) : "";
  const labels = obj(action.labels);
  return {
    label: (picked !== "" && Object.hasOwn(labels, picked) && str(labels[picked])) || str(action.label),
    href,
    live: action.live === "navigate" || action.live === "patch" ? action.live : null,
  };
}

/** How many values still wait for a person (filled or missing). */
export function pendingCount(document, draft) {
  return holeOrder(document, draft).filter((address) => pendingHole(holeOf(draft, address))).length;
}

/**
 * 3.25: whether the submit is disabled: the document says it waits
 * (`submitWhilePending: false`) and some value still waits. The server's
 * action refuses too; this only keeps the button from being pressed.
 */
export function submitBlocked(props, pending) {
  if (props?.carried === true && !carriedLoaded(props)) return true;
  return props?.submitWhilePending === false && pending > 0;
}

/** 3.38: whether a carried document holds what a step carried (its drafts as loaded). */
function carriedLoaded(props) {
  return Boolean(obj(props?.document).loaded);
}

/** 3.38: where a step's drafts are kept: the tab's session storage, else this page's memory. */
const CARRY_PREFIX = "ash_a2ui:carried:";
const carriedMemory = new Map();

function sessionStore() {
  try {
    const storage = globalThis.sessionStorage;
    if (!storage) return null;
    const probe = `${CARRY_PREFIX}probe`;
    storage.setItem(probe, "1");
    storage.removeItem(probe);
    return storage;
  } catch {
    return null;
  }
}

/**
 * 3.38: the store a step keeps its carried drafts in, for the tab: `read`,
 * `write` and `clear` by carry key, each value `{document, draft, check}`.
 * Session storage when the browser lets the page use it, else a map that
 * lives as long as the page (enough across LiveView navigation).
 */
export const carriedStore = {
  read(key, storage = sessionStore()) {
    if (!key) return null;
    try {
      const text = storage ? storage.getItem(CARRY_PREFIX + key) : carriedMemory.get(key);
      const value = text ? JSON.parse(text) : null;
      return value && typeof value === "object" ? value : null;
    } catch {
      return null;
    }
  },
  write(key, value, storage = sessionStore()) {
    if (!key) return false;
    const text = JSON.stringify(value);
    try {
      if (storage) storage.setItem(CARRY_PREFIX + key, text);
      else carriedMemory.set(key, text);
      return true;
    } catch {
      carriedMemory.set(key, text);
      return true;
    }
  },
  clear(key, storage = sessionStore()) {
    if (!key) return;
    carriedMemory.delete(key);
    try {
      storage?.removeItem(CARRY_PREFIX + key);
    } catch {
      // Nothing to clear where the page may not write.
    }
  },
};

/**
 * 3.38: the drafts (and check) to restore on a step drawn again: the
 * carried ones when they were carried over the same loaded drafts (the
 * same document, as the source loads it now), else null.
 */
export function restoredCarry(props, carried) {
  const loaded = obj(props?.document).loaded;
  const carriedDocument = obj(carried?.document);
  if (!loaded || !carriedDocument.loaded || !carried?.draft) return null;
  if (JSON.stringify(carriedDocument.loaded) !== JSON.stringify(loaded)) return null;
  return {draft: carried.draft, check: carried.check ?? null};
}

/**
 * 3.38: the step's next page (`nextStep`) as drawn: `{label, href, live}`,
 * addressed as `secondaryAction` is; null when none is declared or it has
 * no address.
 */
export function nextStep(props, read = () => null) {
  const step = props?.nextStep;
  if (!step || typeof step !== "object") return null;
  const href = (step.pagePath && str(read(step.pagePath))) || str(step.href);
  if (href === "") return null;
  return {
    label: str(step.label),
    href,
    live: step.live === "navigate" || step.live === "patch" ? step.live : null,
  };
}

/**
 * 3.30: the confirmation's words when a submit with `pending` values
 * waiting asks first (`confirmPending`), `%{count}` replaced: `{title,
 * body, confirmLabel, cancelLabel}`, or null when none is asked (none
 * declared, or nothing waits).
 */
export function pendingConfirm(props, pending) {
  const confirm = props?.confirmPending;
  if (!confirm || typeof confirm !== "object" || !(pending > 0)) return null;
  const one = pending === 1;
  const fill = (text) => str(text).replaceAll("%{count}", String(pending));
  return {
    title: fill(one && confirm.titleOne ? confirm.titleOne : confirm.title),
    body: fill(one && confirm.bodyOne ? confirm.bodyOne : confirm.body),
    confirmLabel: str(confirm.confirmLabel),
    cancelLabel: str(confirm.cancelLabel),
  };
}

/**
 * The submit envelope (`submitAction`), or null; with `confirmed` (3.30,
 * the submit sent from the confirmation) its context also carries
 * `confirmed: true`.
 */
export function submitSpec(props, {confirmed = false} = {}, catalogId) {
  const spec = documentSpec(props, "submitAction", catalogId);
  if (!spec || !confirmed) return spec;
  return {...spec, context: {...spec.context, confirmed: true}};
}

/**
 * 3.30: the document's title as the person sees it: its first title
 * block's text, each value as its text (or its label in brackets); the
 * document's label (see documentLabel) when it has no title block.
 */
export function documentTitle(props) {
  const title = titleBlockText(props);
  return title === null ? documentLabel(props) : title;
}

/**
 * 3.33: the document's label as drawn: `%{title}` in it is the document's
 * title block as it stands (as documentTitle reads it), or nothing while
 * the document has no title block.
 */
export function documentLabel(props) {
  const label = str(props?.label);
  if (!label.includes("%{title}")) return label;
  return label.replaceAll("%{title}", titleBlockText(props) ?? "").trim();
}

// The first title block's text, or null when the document has none.
function titleBlockText(props) {
  const document = obj(props?.document);
  const draft = obj(props?.draft);
  const fields = obj(document.fields);
  const block = list(document.blocks).find((candidate) => candidate?.kind === "title");
  if (!block) return null;
  return list(block.runs)
    .map((run) => {
      if (typeof run?.field !== "string") return str(run?.text);
      return holeOf(draft, {field: run.field}).text || `[${str(obj(fields[run.field]).label)}]`;
    })
    .join("")
    .trim();
}

/**
 * 3.30: what a submit's outcome (the `/ui/feedback` value) means for the
 * document: "done" (a success), "values" (refused at the values: code
 * VALIDATION_FAILED, the messages sit on them), or "failed" (any other
 * error).
 */
export function submitOutcome(feedback) {
  const kind = str(obj(feedback).kind);
  if (kind === "success") return "done";
  if (str(obj(feedback).code) === "VALIDATION_FAILED") return "values";
  return kind === "" ? "done" : "failed";
}

/**
 * 3.31: whether `draft` differs from `loaded` (the drafts as the source
 * loaded them, `/document/<name>/loaded`): a value's text, state or chosen
 * value, or a rows table's rows (one added, removed or moved). False with
 * no `loaded`.
 */
export function draftChanged(loaded, draft) {
  if (!loaded || typeof loaded !== "object") return false;
  const before = obj(loaded);
  const after = obj(draft);
  const same = (a, b) => a.text === b.text && a.state === b.state && a.value === b.value;
  const keys = (map) => new Set([...Object.keys(obj(before[map])), ...Object.keys(obj(after[map]))]);

  for (const field of keys("values")) {
    if (!same(holeOf(before, {field}), holeOf(after, {field}))) return true;
  }
  for (const rows of keys("rows")) {
    const was = draftRows(before, rows);
    const now = draftRows(after, rows);
    if (was.length !== now.length) return true;
    for (let index = 0; index < was.length; index++) {
      const key = was[index].key;
      if (now[index].key !== key) return true;
      const columns = new Set([...Object.keys(obj(was[index].cells)), ...Object.keys(obj(now[index].cells))]);
      for (const column of columns) {
        if (!same(holeOf(before, {rows, key, column}), holeOf(after, {rows, key, column}))) return true;
      }
    }
  }
  return false;
}

/**
 * 3.31: the leave guard's words for the confirm dialog: `{title, body,
 * confirmLabel, cancelLabel, destructive}` (confirm discards and leaves,
 * cancel keeps editing), or null when the document declares none.
 */
export function leaveConfirm(props) {
  const guard = props?.leaveGuard;
  if (!guard || typeof guard !== "object") return null;
  return {
    title: str(guard.title),
    body: str(guard.body),
    confirmLabel: str(guard.discardLabel),
    cancelLabel: str(guard.keepLabel),
    destructive: true,
  };
}

/**
 * 3.31: the link a click would follow off the page, or null: the first
 * `<a href>` in the click's composed path (so a link inside a shadow root
 * counts), for a plain primary click that the browser or LiveView would
 * follow in this tab. Not a modified or middle click, a `target` other
 * than `_self`, a `download`, an address that is not http(s), or a
 * fragment of the page at `location`.
 */
export function leavingLink(click, location) {
  if (!click || click.defaultPrevented) return null;
  if (click.button > 0 || click.metaKey || click.ctrlKey || click.shiftKey || click.altKey) return null;
  const path = typeof click.composedPath === "function" ? click.composedPath() : [];
  const link = path.find(
    (node) => node && typeof node.getAttribute === "function" && node.localName === "a" && node.hasAttribute("href"),
  );
  if (!link) return null;
  const target = link.getAttribute("target");
  if ((target && target !== "_self") || link.hasAttribute("download")) return null;

  let url;
  try {
    url = new URL(link.getAttribute("href"), location?.href);
  } catch {
    return null;
  }
  if (url.protocol !== "http:" && url.protocol !== "https:") return null;
  const here = location?.href ? new URL(location.href) : null;
  const samePage =
    here && url.origin === here.origin && url.pathname === here.pathname && url.search === here.search;
  if (samePage && url.hash !== "") return null;
  return link;
}

/**
 * The draft with `text` kept at `address`: unchanged (the same object) when
 * the text is the one it holds; otherwise the value is typed, or empty for
 * a blank text. Typing a value reviews it.
 */
export function keepText(draft, address, text) {
  const current = holeOf(draft, address);
  const kept = str(text).trim();
  if (kept === current.text.trim()) return draft;
  return withHole(draft, address, {text: kept, state: kept === "" ? "empty" : "typed"});
}

/**
 * The draft with a waiting value at `address` reviewed (the same object
 * otherwise): a filled one keeps its text, a missing one stays blank.
 */
export function reviewHole(draft, address) {
  const current = holeOf(draft, address);
  if (!pendingHole(current)) return draft;
  return withHole(draft, address, {...current, state: "reviewed"});
}

/**
 * The draft with the record `option` (`{label, value}`) chosen at
 * `address`: typed, its text the option's label and its value the
 * option's value; `null` clears the value (empty). Unchanged (the same
 * object) when the option is the one it holds.
 */
export function keepChoice(draft, address, option) {
  const current = holeOf(draft, address);
  const value = str(option?.value);
  if (value === "") {
    return current.text === "" && current.value === undefined
      ? draft
      : withHole(draft, address, {text: "", state: "empty"});
  }
  if (current.value === value && current.state !== "missing") return draft;
  return withHole(draft, address, {text: str(option.label) || value, state: "typed", value});
}

/**
 * The options a record choice offers for the text `query`: the server's
 * list as it stands when the choice is searched on the server, else the
 * options whose label holds the text (case-insensitively).
 */
export function choiceOptions(hole, query = "") {
  const options = list(hole?.options);
  const wanted = str(query).trim().toLowerCase();
  if (hole?.searchable || wanted === "") return options;
  return options.filter((option) => option.label.toLowerCase().includes(wanted));
}

/**
 * The search envelope for a record choice's key and text, from the
 * `searchAction` prop (option_search), or null.
 */
export function searchSpec(props, key, text, catalogId) {
  const action = props?.searchAction;
  if (!action || typeof action.action !== "string" || !key) return null;
  return {name: action.action, context: {...(action.context || {}), field: key, search: str(text)}, catalogId};
}

/**
 * The next waiting value after `address` in document order, wrapping round
 * to the first; null when none waits.
 */
export function nextPending(document, draft, address) {
  const order = holeOrder(document, draft);
  const from = order.findIndex((candidate) => holeKey(candidate) === holeKey(address));
  for (let step = 1; step <= order.length; step++) {
    const candidate = order[(from + step) % order.length];
    if (pendingHole(holeOf(draft, candidate))) return candidate;
  }
  return null;
}

/** The draft without the row `key` of the rows field `rows`. */
export function removeRow(draft, rows, key) {
  const next = copyDraft(draft);
  next.rows[rows] = draftRows(next, rows).filter((row) => row.key !== key);
  return next;
}

let rowCounter = 0;

/** The draft with an empty row added at the end of the rows field `rows`. */
export function addRow(document, draft, rows) {
  const next = copyDraft(draft);
  const columns = list(obj(obj(obj(document).rows)[rows]).columns);
  const keys = new Set(draftRows(next, rows).map((row) => row.key));
  let key;
  do key = `n${++rowCounter}`;
  while (keys.has(key));
  const cells = Object.fromEntries(columns.map((column) => [column.field, {text: "", state: "empty"}]));
  next.rows[rows] = [...draftRows(next, rows), {key, cells}];
  return next;
}

/** A value's message from the server's check, "" for none. */
export function holeError(check, draft, address) {
  if (address.rows === undefined) return str(obj(obj(check).errors)[address.field]);
  const index = draftRows(draft, address.rows).findIndex((row) => row.key === address.key);
  const messages = list(obj(obj(check).rowErrors)[address.rows])[index];
  return str(obj(messages)[address.column]);
}

/**
 * Everything a document draws, from its props and the value being edited
 * (an address key, or null): `label`, `hint`, `error` (the unavailable
 * message), `pages` (a list of pages, each a list of blocks: `{kind,
 * runs}` with each run `{text}` or `{hole}`, or `{kind: "rows", rows}`),
 * `pending`, `pendingText`, `submitLabel`, `submitDisabled` (3.25: the
 * submit waits until no value does), `pendingConfirm` (3.30: the
 * confirmation a submit asks for now, or null), `noOptionsLabel`,
 * `secondaryAction` (3.31: `{label, href, live}` or null),
 * `firstPendingLabel` (3.31: "" for no jump, and while nothing waits),
 * `nextStep` (3.38: `{label, href, live}` or null) and `carried` (3.38:
 * the bar of a later page only). A
 * hole is `{address, key, label, kind, text, state, source, help, error,
 * editing, placeholder}`, and a record choice's also `{value, choice,
 * searchable, options}` (each option `{label, value}`); a rows view is
 * `{field, label, columns, rows: [{key, cells: [hole]}], total, totalLabel,
 * totalNote, addable, addLabel}`, each column `{field, label, kind, help}`.
 * A hole's `help` is the host's words for a waiting value's state (3.31,
 * `stateHelp`) while it waits and has them, else its field's or column's
 * declared `help` (3.28), or "". 3.28: a declared `placeholder` replaces the
 * label in brackets; the value's tooltip is its source, then its help.
 * `read(path)` reads the surface's data model, for the secondary action's
 * page value.
 */
export function documentView(props, editing = null, {read} = {}) {
  const document = obj(props?.document);
  const draft = obj(props?.draft);
  const check = obj(props?.check);
  const fields = obj(document.fields);
  const stateHelp = obj(props?.stateHelp);

  const hole = (address, meta, source) => {
    const {text, state, value} = holeOf(draft, address);
    const label = str(meta.label);
    const view = {
      address,
      key: holeKey(address),
      label,
      kind: str(meta.kind) || "text",
      text,
      state,
      source: PENDING_STATES.includes(state) ? str(source) : "",
      help: (PENDING_STATES.includes(state) && str(stateHelp[state])) || str(meta.help),
      error: holeError(check, draft, address),
      editing: editing === holeKey(address),
      placeholder: str(meta.placeholder) || `[${label}]`,
    };
    if (view.kind !== "record") return view;
    return {
      ...view,
      value: str(value),
      choice: str(meta.choice),
      searchable: meta.searchable === true,
      options: list(obj(document.choices)[meta.choice])
        .filter((option) => option && option.value !== undefined && option.value !== null)
        .map((option) => ({label: str(option.label) || str(option.value), value: str(option.value)})),
    };
  };

  const rowsView = (field) => {
    const meta = obj(obj(document.rows)[field]);
    const columns = list(meta.columns);
    return {
      field,
      label: str(meta.label),
      columns: columns.map((column) => ({
        field: str(column.field),
        label: str(column.label),
        kind: str(column.kind),
        help: str(column.help),
      })),
      rows: draftRows(draft, field).map((row) => ({
        key: row.key,
        cells: columns.map((column) => hole({rows: field, key: row.key, column: column.field}, column, meta.source)),
      })),
      total: meta.total ? str(obj(check.totals)[field]) : null,
      totalLabel: str(meta.totalLabel),
      totalNote: str(meta.totalNote),
      addable: meta.addable === true,
      addLabel: str(meta.addLabel),
    };
  };

  const pages = [[]];
  for (const block of list(document.blocks)) {
    if (block?.kind === "page_break") {
      pages.push([]);
    } else if (block?.kind === "rows") {
      pages[pages.length - 1].push({kind: "rows", rows: rowsView(block.field)});
    } else {
      const runs = list(block?.runs).map((run) =>
        typeof run?.field === "string"
          ? {hole: hole({field: run.field}, obj(fields[run.field]), obj(fields[run.field]).source)}
          : {text: str(run?.text)},
      );
      pages[pages.length - 1].push({kind: str(block?.kind) || "paragraph", runs});
    }
  }

  const pending = pendingCount(document, draft);
  const one = props?.pendingStatusOne;
  const pendingText =
    pending === 0 ? "" : str(pending === 1 && one ? one : props?.pendingStatus).replaceAll("%{count}", String(pending));

  return {
    label: documentLabel(props),
    hint: str(props?.hint),
    error: str(document.error),
    pages: pages.filter((page, index) => page.length > 0 || index === 0),
    pending,
    pendingText,
    submitLabel: str(props?.submitLabel),
    submitDisabled: submitBlocked(props, pending),
    pendingConfirm: pendingConfirm(props, pending),
    confirmLabel: str(props?.confirmLabel),
    removeRowLabel: str(props?.removeRowLabel),
    noOptionsLabel: str(props?.noOptionsLabel),
    secondaryAction: secondaryAction(props, read),
    firstPendingLabel: pending > 0 ? str(props?.firstPendingLabel) : "",
    nextStep: nextStep(props, read),
    carried: props?.carried === true,
  };
}

/** The envelope the element sends for `kind` ("checkAction" or "submitAction"), or null. */
export function documentSpec(props, kind, catalogId) {
  const action = props?.[kind];
  if (!action || typeof action.action !== "string") return null;
  return {name: action.action, context: {...(action.context || {})}, catalogId};
}

/**
 * Defines `ash-admin-editable-document`. Takes the admin catalog's shared
 * pieces (see `defineAdminElements` in ash_admin_catalog.js).
 */
export function defineEditableDocumentElement({
  A2uiLitElement,
  A2uiController,
  lit,
  api,
  tag,
  confirmDialogTag,
  styles,
  renderActionButton,
  dispatchActionSpec,
  markActionBusy,
  applyWeight,
  bindingPath,
  catalogId,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminEditableDocument extends A2uiLitElement {
    static styles = [
      ...styles,
      css`
        :host {
          display: block;
        }
        .doc-bar {
          margin: 0;
          padding: var(--am-space-s) var(--am-space-m);
          font-weight: var(--am-font-weight-semibold);
        }
        .pages {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-l);
          padding: var(--am-space-l);
          background: var(--am-surface-muted, #e5e7eb);
        }
        .page {
          max-width: 55rem;
          width: 100%;
          margin: 0 auto;
          padding: var(--am-space-xl, 3rem);
          background: var(--am-surface, #fff);
          box-sizing: border-box;
          line-height: 1.8;
        }
        .page h2 {
          text-align: center;
          font-size: var(--am-font-size-m, 1rem);
        }
        .page h3 {
          font-size: var(--am-font-size-m, 1rem);
        }
        .hole {
          display: inline;
          white-space: normal;
        }
        .hole-value {
          font: inherit;
          color: inherit;
          border: none;
          padding: 0 0.125rem;
          background: transparent;
          text-decoration: underline;
          cursor: text;
        }
        .hole[data-state="filled"] .hole-value,
        .hole[data-state="missing"] .hole-value {
          background: var(--am-warning-surface, #fef3c7);
        }
        .hole[data-state="missing"] .hole-value {
          color: var(--am-text-muted, #6b7280);
        }
        .hole[data-state="reviewed"] .hole-value {
          background: var(--am-success-surface, #dcfce7);
        }
        .hole[data-state="empty"] .hole-value {
          color: var(--am-text-muted, #6b7280);
        }
        .hole-confirm {
          font: inherit;
          border: none;
          background: transparent;
          cursor: pointer;
        }
        .hole-input {
          font: inherit;
          min-width: 6ch;
        }
        .hole-choice {
          position: relative;
          display: inline-block;
        }
        .hole-options {
          position: absolute;
          z-index: 1;
          inset-inline-start: 0;
          min-width: 100%;
          max-height: 15rem;
          overflow-y: auto;
          margin: 0;
          padding: 0.25rem 0;
          list-style: none;
          background: var(--am-surface, #fff);
          border: 1px solid var(--am-border, #d1d5db);
          line-height: 1.5;
        }
        .hole-options li {
          padding: 0.25rem 0.5rem;
          white-space: nowrap;
          cursor: pointer;
        }
        .hole-options li[aria-selected="true"] {
          background: var(--am-surface-muted, #e5e7eb);
        }
        .hole-options li[data-empty] {
          color: var(--am-text-muted, #6b7280);
          cursor: default;
        }
        .hole-error {
          color: var(--am-danger, #b91c1c);
          font-size: var(--am-font-size-s, 0.875rem);
          margin-inline-start: 0.25rem;
        }
        table.rows {
          width: 100%;
          border-collapse: collapse;
        }
        table.rows th,
        table.rows td {
          text-align: start;
          vertical-align: top;
          padding: 0.25rem;
        }
        .hint {
          margin: var(--am-space-s) var(--am-space-m);
          color: var(--am-text-muted, #6b7280);
        }
        .doc-secondary {
          margin-inline-end: auto;
        }
        .doc-actions {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          justify-content: flex-end;
          gap: var(--am-space-s);
          padding: var(--am-space-s) var(--am-space-m);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get surface() {
      return this.context?.dataContext?.surface;
    }

    willUpdate(changedProperties) {
      super.willUpdate(changedProperties);
      applyWeight(this, this.controller?.props);
      this.watchChoices();
      this.watchPage();
    }

    connectedCallback() {
      super.connectedCallback?.();
      this.listenForLeaving();
    }

    disconnectedCallback() {
      super.disconnectedCallback?.();
      this.unwatchChoices();
      this.unwatchPage();
      this.stopListeningForLeaving();
    }

    updated(changedProperties) {
      super.updated?.(changedProperties);
      this.restoreCarried();
      this.syncDialog();
    }

    // --- a step of a flow (3.38) -------------------------------------------------

    /** The key the step's drafts are carried under, or "". */
    carryKey() {
      return str(this.controller?.props?.carryKey);
    }

    /**
     * Once, when first drawn: a carried page fills its document, drafts and
     * check from what the step carried; a step drawn again restores the
     * drafts it carried over the same loaded ones (the document as the
     * person left it).
     */
    restoreCarried() {
      const props = this.controller?.props;
      const dataModel = this.surface?.dataModel;
      const key = this.carryKey();
      if (this._amCarryRestored || !props || !dataModel || !key) return;
      this._amCarryRestored = true;
      const carried = carriedStore.read(key);
      if (!carried) return;
      const restored = props.carried === true ? carried : restoredCarry(props, carried);
      if (!restored) return;
      const documentPath = bindingPath(this.context?.componentModel?.properties?.document);
      const checkPath = bindingPath(this.context?.componentModel?.properties?.check);
      if (props.carried === true && documentPath && carried.document) dataModel.set(documentPath, carried.document);
      if (restored.draft) this.writeDraft(restored.draft);
      if (checkPath && restored.check) dataModel.set(checkPath, restored.check);
      this.requestUpdate();
    }

    /**
     * The step's Next: keeps the document, the drafts and the check under
     * the carry key and goes to the next page (a live link when declared
     * live), without running the action. Not while the submit would be
     * disabled.
     */
    next() {
      if (this._amSubmitBusy || this._amDialog) return false;
      const props = this.controller?.props;
      const step = nextStep(props, (path) => this.surface?.dataModel?.get?.(path));
      if (!step || submitBlocked(props, pendingCount(props?.document, props?.draft))) return false;
      carriedStore.write(this.carryKey(), {document: props.document, draft: props.draft, check: props.check ?? null});
      this._amCarrying = true;
      this.follow(step);
      return true;
    }

    // Follows `{href, live}` as a click on a link of this element, so the
    // hook (live links) or the browser follow it as any link of the page.
    follow({href, live}) {
      const link = document.createElement("a");
      link.href = href;
      link.hidden = true;
      link.setAttribute("data-a2ui-carry", "");
      if (live) link.setAttribute("data-a2ui-live", live);
      this.renderRoot.appendChild(link);
      link.click();
      link.remove();
    }

    // A search writes one choice's options under the document's path, which
    // the bound document prop does not follow: the element watches
    // `<document>/choices` itself and reads it live (`viewProps`).
    choicesPath() {
      const path = bindingPath(this.context?.componentModel?.properties?.document);
      return path ? `${path}/choices` : null;
    }

    watchChoices() {
      const dataModel = this.surface?.dataModel;
      const path = this.choicesPath();
      if (!dataModel || typeof dataModel.subscribe !== "function" || !path) return;
      if (!obj(this.controller?.props?.document).choices) return;
      if (this._amChoices?.path === path && this._amChoices.dataModel === dataModel) return;
      this.unwatchChoices();
      this._amChoices = {path, dataModel, subscription: dataModel.subscribe(path, () => this.requestUpdate())};
    }

    unwatchChoices() {
      try {
        this._amChoices?.subscription?.unsubscribe();
      } catch {
        // The data model may already be gone (surface torn down).
      }
      this._amChoices = null;
    }

    // 3.36: the secondary action's address and words follow host page
    // values (`/page/<key>`) that are not props: the element watches them
    // and draws again when the host writes new ones.
    watchPage() {
      const dataModel = this.surface?.dataModel;
      const action = obj(this.controller?.props?.secondaryAction);
      const paths = [action.pagePath, action.labelPagePath].filter((path) => typeof path === "string" && path !== "");
      if (!dataModel || typeof dataModel.subscribe !== "function" || paths.length === 0) return;
      const key = paths.join(" ");
      if (this._amPage?.key === key && this._amPage.dataModel === dataModel) return;
      this.unwatchPage();
      const subscriptions = paths.map((path) => dataModel.subscribe(path, () => this.requestUpdate()));
      this._amPage = {key, dataModel, subscriptions};
    }

    unwatchPage() {
      for (const subscription of this._amPage?.subscriptions || []) {
        try {
          subscription?.unsubscribe();
        } catch {
          // The data model may already be gone (surface torn down).
        }
      }
      this._amPage = null;
    }

    /** The props to draw from: the document with its record choices' options as they stand. */
    viewProps() {
      const props = this.controller?.props;
      const path = this.choicesPath();
      const live = path && this.surface?.dataModel?.get?.(path);
      if (!props || !live || typeof live !== "object") return props;
      return {...props, document: {...obj(props.document), choices: live}};
    }

    /** What the element draws now: `documentView` of its props as they stand. */
    view() {
      return documentView(this.viewProps(), this.editing(), {read: (path) => this.surface?.dataModel?.get?.(path)});
    }

    /** The address key of the value being edited, or null. */
    editing() {
      return this._amEditing ?? null;
    }

    /** Whether a submit is on its way. */
    busy() {
      return Boolean(this._amSubmitBusy);
    }

    /** Writes the drafts whole at the `draft` binding's path. */
    writeDraft(next) {
      const dataModel = this.surface?.dataModel;
      const path = this.draftPath();
      if (!dataModel || !path || !next) return false;
      dataModel.set(path, next);
      // 3.31: an edit after a discard or a successful submit is unsaved again.
      this._amLeaveSettled = false;
      return true;
    }

    /** The data-model path of the drafts (the `draft` binding's). */
    draftPath() {
      return bindingPath(this.context?.componentModel?.properties?.draft);
    }

    draft() {
      return copyDraft(this.controller?.props?.draft);
    }

    send(kind) {
      const spec = documentSpec(this.controller?.props, kind, catalogId);
      if (!spec || !this.context?.componentModel) return null;
      return dispatchActionSpec(this.context, spec);
    }

    /** Opens the value at `address` as an input. */
    startEdit(address) {
      if (this._amSubmitBusy) return;
      this._amEditing = holeKey(address);
      this._amQuery = "";
      this._amActive = 0;
      this.resetSearch(address);
      this.requestUpdate();
      this.updateComplete.then(() => {
        const input = this.renderRoot?.querySelector?.(`[${HOLE_ATTRIBUTE}="${this._amEditing}"] input`);
        if (input) {
          input.focus();
          if (typeof input.select === "function") input.select();
        }
      });
    }

    /**
     * Keeps `text` at `address` and closes the input: a changed text is
     * typed (or empty), written to the drafts, and checked by the server.
     */
    keepEdit(address, text) {
      const key = holeKey(address);
      if (this._amEditing === key) this._amEditing = null;
      const draft = this.draft();
      const next = keepText(draft, address, text);
      if (next !== draft && this.writeDraft(next)) this.send("checkAction");
      this.requestUpdate();
      this.focusHole(key);
    }

    /** Closes the input with nothing kept. */
    cancelEdit() {
      const key = this._amEditing;
      this._amEditing = null;
      clearTimeout(this._amSearchTimer);
      this.requestUpdate();
      if (key) this.focusHole(key);
    }

    /** The record choice's view at `address` (from the current props), or null. */
    choiceHole(address) {
      const key = holeKey(address);
      for (const page of this.view().pages) {
        for (const block of page) {
          const holes = block.kind === "rows"
            ? block.rows.rows.flatMap((row) => row.cells)
            : block.runs.filter((run) => run.hole).map((run) => run.hole);
          const found = holes.find((hole) => hole.key === key);
          if (found) return found.kind === "record" ? found : null;
        }
      }
      return null;
    }

    /**
     * Searches a record choice's options on the server for `text`
     * (searchable choices only): the server writes them to the choice's
     * options. Unsearchable choices narrow by label as the person types.
     */
    search(address, text) {
      const hole = this.choiceHole(address);
      if (!hole?.searchable) return null;
      this._amSearched = {...(this._amSearched || {}), [hole.choice]: str(text)};
      const spec = searchSpec(this.controller?.props, hole.choice, text, catalogId);
      if (!spec || !this.context?.componentModel) return null;
      return dispatchActionSpec(this.context, spec);
    }

    // Opening a searched choice starts from the first page again.
    resetSearch(address) {
      const hole = this.choiceHole(address);
      if (hole?.searchable && str(obj(this._amSearched)[hole.choice]) !== "") this.search(address, "");
    }

    /**
     * Picks the record `option` (`{label, value}`, or null to clear) at
     * `address`, closes the search and has the server check it.
     */
    pick(address, option) {
      const key = holeKey(address);
      if (this._amEditing === key) this._amEditing = null;
      clearTimeout(this._amSearchTimer);
      const draft = this.draft();
      const next = keepChoice(draft, address, option);
      if (next !== draft && this.writeDraft(next)) this.send("checkAction");
      this.requestUpdate();
      this.focusHole(key);
    }

    onChoiceInput(event, hole) {
      this._amQuery = event.currentTarget.value;
      this._amActive = 0;
      if (hole.searchable) {
        clearTimeout(this._amSearchTimer);
        const text = this._amQuery;
        this._amSearchTimer = setTimeout(() => this.search(hole.address, text), 250);
      }
      this.requestUpdate();
    }

    onChoiceKey(event, hole) {
      const options = choiceOptions(hole, this._amQuery);
      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        event.preventDefault();
        if (options.length === 0) return;
        const step = event.key === "ArrowDown" ? 1 : -1;
        this._amActive = (((this._amActive ?? 0) + step) % options.length + options.length) % options.length;
        this.requestUpdate();
      } else if (event.key === "Enter") {
        event.preventDefault();
        const option = options[Math.min(this._amActive ?? 0, options.length - 1)];
        if (option) this.pick(hole.address, option);
        else if (str(this._amQuery).trim() === "") this.pick(hole.address, null);
      } else if (event.key === "Escape") {
        event.preventDefault();
        this.cancelEdit();
      }
    }

    onChoiceBlur(hole) {
      if (this._amEditing === hole.key) this.cancelEdit();
    }

    /** Reviews the filled value at `address` and moves focus to the next one waiting. */
    confirm(address) {
      const draft = this.draft();
      const next = reviewHole(draft, address);
      if (next === draft) return;
      this.writeDraft(next);
      const following = nextPending(this.controller?.props?.document, next, address);
      this.focusHole(holeKey(following || address));
    }

    /** Removes a row of a rows table. */
    removeRow(rows, key) {
      if (this.writeDraft(removeRow(this.draft(), rows, key))) this.send("checkAction");
    }

    /** Adds an empty row to a rows table and opens its first cell. */
    addRow(rows) {
      const next = addRow(this.controller?.props?.document, this.draft(), rows);
      if (!this.writeDraft(next)) return;
      const added = draftRows(next, rows).at(-1);
      const column = list(obj(obj(obj(this.controller?.props?.document).rows)[rows]).columns)[0];
      if (added && column) this.startEdit({rows, key: added.key, column: column.field});
    }

    /**
     * Sends the submit, with the drafts; nothing while it waits for reviews
     * (3.25). With values waiting and a `confirmPending` (3.30), opens the
     * confirmation instead.
     */
    submit() {
      if (this._amSubmitBusy || this._amDialog) return;
      const props = this.controller?.props;
      const pending = pendingCount(props?.document, props?.draft);
      if (submitBlocked(props, pending)) return;
      if (pendingConfirm(props, pending)) {
        this.openDialog("confirm");
        return;
      }
      this.sendSubmit(false);
    }

    /** 3.30: the confirmation's confirm: submits, saying the person confirmed. */
    confirmSubmit() {
      if (this._amDialog !== "confirm") return;
      this.closeDialog();
      this.sendSubmit(true);
    }

    /**
     * Sends the submit envelope (with `confirmed: true` from the
     * confirmation), holding the working dialog while it runs (3.30).
     */
    sendSubmit(confirmed) {
      const props = this.controller?.props;
      const spec = submitSpec(props, {confirmed}, catalogId);
      if (!spec || !this.context?.componentModel) return null;
      const sent = dispatchActionSpec(this.context, spec);
      this._amSubmitBusy = true;
      this._amLastConfirmed = confirmed;
      if (props?.submitWorking) this._amDialog = "working";
      markActionBusy(this);
      this.requestUpdate();
      return sent;
    }

    /** 3.30: the failed dialog's retry: the same submit again. */
    retrySubmit() {
      if (this._amDialog !== "failed") return;
      this._amDialog = null;
      this.sendSubmit(Boolean(this._amLastConfirmed));
    }

    onActionSettled() {
      this._amSubmitBusy = false;
      // The outcome batch lands synchronously; read it once it has.
      Promise.resolve().then(() => {
        const feedback = this.surface?.dataModel?.get?.("/ui/feedback");
        const outcome = submitOutcome(feedback);
        // 3.31: the edits are saved; leaving no longer asks. 3.38: and
        // nothing stays carried.
        if (outcome === "done") {
          this._amLeaveSettled = true;
          carriedStore.clear(this.carryKey());
        }
        // 3.38: the action's messages on the values go back with them.
        if (outcome === "values" && this.controller?.props?.carried === true) this.carryCheck();
        if (outcome === "failed" && this.controller?.props?.submitFailed) this._amDialog = "failed";
        else if (this._amDialog === "working") this._amDialog = null;
        this.requestUpdate();
      });
    }

    // 3.38: a carried page's check (the messages a refused submit left on
    // the values) goes into what is carried, for the step to show them.
    carryCheck() {
      const key = this.carryKey();
      const carried = carriedStore.read(key);
      const checkPath = bindingPath(this.context?.componentModel?.properties?.check);
      const check = checkPath && this.surface?.dataModel?.get?.(checkPath);
      if (carried && check) carriedStore.write(key, {...carried, check});
    }

    // --- leaving with unsaved edits (3.31) -------------------------------------

    /**
     * Whether leaving now would drop edits: the document has a leave guard,
     * its drafts differ from those loaded, and no discard or successful
     * submit has stood it down since the last edit.
     */
    dirty() {
      const props = this.controller?.props;
      if (!props?.leaveGuard || this._amLeaveSettled || this._amCarrying) return false;
      return draftChanged(obj(props.document).loaded, props.draft);
    }

    // On the window, in the capture phase: a link's click is stopped here,
    // before LiveView's link handler and the AshA2ui hook's live links.
    listenForLeaving() {
      if (this._amLeaveListeners || typeof globalThis.addEventListener !== "function") return;
      this._amLeaveListeners = [
        ["click", (event) => this.onLeaveClick(event), true],
        ["phx:before-navigate", (event) => this.onBeforeNavigate(event), false],
        ["beforeunload", (event) => this.onBeforeUnload(event), false],
      ];
      for (const [type, listener, capture] of this._amLeaveListeners) globalThis.addEventListener(type, listener, capture);
    }

    stopListeningForLeaving() {
      for (const [type, listener, capture] of this._amLeaveListeners || []) {
        globalThis.removeEventListener(type, listener, capture);
      }
      this._amLeaveListeners = null;
    }

    onLeaveClick(event) {
      if (this._amDialog || !this.dirty()) return;
      const link = leavingLink(event, globalThis.location);
      if (!link) return;
      // 3.38: a carried page's way back to its document keeps the carried
      // drafts: it is not leaving them.
      if (link.hasAttribute?.("data-a2ui-carry") && this.renderRoot?.contains?.(link)) {
        this._amCarrying = true;
        return;
      }
      event.preventDefault();
      event.stopImmediatePropagation();
      this._amLeaveTo = {link};
      this.openDialog("leave");
    }

    // LiveView 1.2.8 and later: back and forward (and a navigation link the
    // click listener did not see) can be cancelled here.
    onBeforeNavigate(event) {
      if (!this.dirty()) return;
      event.preventDefault();
      if (this._amDialog) return;
      const detail = obj(event.detail);
      this._amLeaveTo = {href: str(detail.href), pop: detail.pop === true, direction: str(detail.direction)};
      this.openDialog("leave");
    }

    // The browser's own prompt: no page can word it.
    onBeforeUnload(event) {
      if (!this.dirty()) return;
      event.preventDefault();
      event.returnValue = "";
    }

    /**
     * The leave dialog's discard: stands the guard down and goes where the
     * person was going (the link clicked again, back or forward again, or
     * the address).
     */
    discardAndLeave() {
      if (this._amDialog !== "leave") return;
      const to = this._amLeaveTo || {};
      this._amLeaveTo = null;
      this._amLeaveSettled = true;
      // 3.38: discarding drops what a step carried too.
      carriedStore.clear(this.carryKey());
      this.closeDialog();
      if (to.link) to.link.click();
      else if (to.pop) to.direction === "backward" ? globalThis.history?.back() : globalThis.history?.forward();
      else if (to.href) globalThis.location?.assign(to.href);
    }

    // --- dialogs (3.30) --------------------------------------------------------

    /** The dialog open over the document: "confirm", "working", "failed", "leave" (3.31), or null. */
    dialog() {
      return this._amDialog ?? null;
    }

    openDialog(kind) {
      this._amDialog = kind;
      this.requestUpdate();
    }

    /** Closes the open dialog, with nothing sent (the leave dialog: keeps editing). */
    closeDialog() {
      if (!this._amDialog) return;
      this._amDialog = null;
      this._amLeaveTo = null;
      this.requestUpdate();
    }

    /**
     * The open dialog's words for the catalog's confirm dialog: `{title,
     * body, confirmLabel, cancelLabel, blocking?, destructive?}`, or null for
     * none. A swap drawing its own dialog reads this and calls
     * `confirmSubmit`, `retrySubmit`, `discardAndLeave` or `closeDialog`;
     * the working dialog closes itself.
     */
    dialogTexts() {
      const props = this.controller?.props;
      if (this._amDialog === "leave") return leaveConfirm(props);
      if (this._amDialog === "confirm") {
        return pendingConfirm(props, pendingCount(props?.document, props?.draft));
      }
      if (this._amDialog === "working" && props?.submitWorking) {
        const working = obj(props.submitWorking);
        return {
          title: str(working.title),
          body: str(working.body).replaceAll("%{title}", documentTitle(props)),
          confirmLabel: "",
          cancelLabel: "",
          blocking: true,
        };
      }
      if (this._amDialog === "failed" && props?.submitFailed) {
        const failed = obj(props.submitFailed);
        return {
          title: str(failed.title),
          body: str(failed.body),
          confirmLabel: str(failed.retryLabel),
          cancelLabel: str(failed.backLabel),
        };
      }
      return null;
    }

    onDialogConfirm() {
      if (this._amDialog === "confirm") this.confirmSubmit();
      else if (this._amDialog === "failed") this.retrySubmit();
      else if (this._amDialog === "leave") this.discardAndLeave();
    }

    onDialogCancel() {
      if (["confirm", "failed", "leave"].includes(this._amDialog)) this.closeDialog();
    }

    /**
     * Mounts the catalog's confirm dialog while a dialog is open, and
     * removes it once none is (as the data grid does: its tag is injected,
     * so it is not in the template). Its focus trap, focus restore and
     * Escape come with it.
     */
    syncDialog() {
      const texts = this._amDialog ? this.dialogTexts() : null;
      let dialog = this._amDialogEl;

      if (!texts) {
        if (this._amDialog) this._amDialog = null;
        if (dialog) {
          dialog.open = false;
          dialog.remove();
        }
        return;
      }

      if (!confirmDialogTag || !customElements.get(confirmDialogTag)) return;
      if (!dialog) {
        dialog = document.createElement(confirmDialogTag);
        dialog.addEventListener("confirm", () => this.onDialogConfirm());
        dialog.addEventListener("cancel", () => this.onDialogCancel());
        this._amDialogEl = dialog;
      }
      dialog.dataset.dialog = this._amDialog;
      dialog.title = texts.title;
      dialog.body = texts.body;
      dialog.confirmLabel = texts.confirmLabel;
      dialog.cancelLabel = texts.cancelLabel;
      dialog.destructive = Boolean(texts.destructive);
      dialog.blocking = Boolean(texts.blocking);
      if (!dialog.parentNode) this.renderRoot.appendChild(dialog);
      // Open last: the dialog focuses its heading once mounted.
      if (!dialog.open) dialog.open = true;
    }

    focusHole(key, {scroll = false} = {}) {
      if (!key) return;
      this.updateComplete.then(() => {
        const target = this.renderRoot?.querySelector?.(`[${HOLE_ATTRIBUTE}="${key}"] [${HOLE_VALUE_ATTRIBUTE}]`);
        if (!target || typeof target.focus !== "function") return;
        if (scroll && typeof target.scrollIntoView === "function") {
          target.scrollIntoView({behavior: "auto", block: "center"});
          target.focus({preventScroll: true});
        } else {
          target.focus();
        }
      });
    }

    /** 3.31: scrolls to the first value waiting and focuses it; false when none waits. */
    goToFirstPending() {
      const props = this.controller?.props;
      const first = firstPending(props?.document, props?.draft);
      if (!first) return false;
      this.focusHole(holeKey(first), {scroll: true});
      return true;
    }

    onInputKey(event, address) {
      if (event.key === "Enter") {
        event.preventDefault();
        this.keepEdit(address, event.currentTarget.value);
      } else if (event.key === "Escape") {
        event.preventDefault();
        this.cancelEdit();
      }
    }

    onInputBlur(event, address) {
      if (this._amEditing === holeKey(address)) this.keepEdit(address, event.currentTarget.value);
    }

    // --- drawing (seams for a swap) ------------------------------------------

    /** One value: its text (or label in brackets), its confirm and its message. */
    renderHole(hole, view) {
      const errorId = `${hole.key}-error`;
      const helpId = `${hole.key}-help`;
      const described = [hole.error ? errorId : "", hole.help ? helpId : ""].filter(Boolean).join(" ");
      const tooltip = [hole.source, hole.help].filter(Boolean).join("\n");
      const control = hole.editing && hole.kind === "record"
        ? this.renderChoice(hole, view)
        : hole.editing
        ? html`<input
            class="hole-input"
            type="text"
            .value=${hole.text}
            aria-label=${hole.label}
            aria-invalid=${hole.error ? "true" : "false"}
            aria-describedby=${hole.error ? errorId : nothing}
            title=${hole.help || nothing}
            placeholder=${hole.placeholder}
            inputmode=${hole.kind === "number" || hole.kind === "money" ? "decimal" : nothing}
            size=${Math.max(hole.text.length, hole.label.length, 6)}
            @keydown=${(event) => this.onInputKey(event, hole.address)}
            @blur=${(event) => this.onInputBlur(event, hole.address)}
          />`
        : html`<button
            type="button"
            class="hole-value"
            data-a2ui-hole-value
            aria-label=${`${hole.label}: ${hole.text || hole.placeholder}`}
            aria-invalid=${hole.error ? "true" : "false"}
            aria-describedby=${described || nothing}
            title=${tooltip || nothing}
            @click=${() => this.startEdit(hole.address)}
          >${hole.text || hole.placeholder}</button>`;
      return html`<span class="hole" data-a2ui-hole=${hole.key} data-state=${hole.state}
        >${control}${pendingHole(hole) && !hole.editing
          ? html`<button type="button" class="hole-confirm" aria-label=${`${view.confirmLabel}: ${hole.label}`}
              @click=${() => this.confirm(hole.address)}>✓</button>`
          : nothing}${hole.error
          ? html`<span class="hole-error" id=${errorId}>${hole.error}</span>`
          : nothing}${hole.help && !hole.editing
          ? html`<span class="sr-only" id=${helpId}>${hole.help}</span>`
          : nothing}</span
      >`;
    }

    /**
     * A record choice being edited: a combobox searching its options, and
     * the options as a listbox (the empty words when none).
     */
    renderChoice(hole, view) {
      const options = choiceOptions(hole, this._amQuery);
      const active = Math.min(this._amActive ?? 0, options.length - 1);
      const listId = `${hole.key}-options`;
      const optionId = (index) => `${hole.key}-option-${index}`;
      return html`<span class="hole-choice"
        ><input
          class="hole-input"
          type="text"
          role="combobox"
          aria-label=${hole.label}
          aria-expanded="true"
          aria-controls=${listId}
          aria-autocomplete="list"
          aria-activedescendant=${options.length > 0 ? optionId(active) : nothing}
          aria-invalid=${hole.error ? "true" : "false"}
          placeholder=${hole.text || hole.placeholder}
          .value=${str(this._amQuery)}
          size=${Math.max(hole.text.length, hole.label.length, 12)}
          @input=${(event) => this.onChoiceInput(event, hole)}
          @keydown=${(event) => this.onChoiceKey(event, hole)}
          @blur=${() => this.onChoiceBlur(hole)}
        /><ul class="hole-options" id=${listId} role="listbox" aria-label=${hole.label}>
          ${options.length === 0
            ? html`<li data-empty role="presentation">${view.noOptionsLabel}</li>`
            : options.map(
                (option, index) => html`<li
                  id=${optionId(index)}
                  role="option"
                  data-value=${option.value}
                  aria-selected=${index === active ? "true" : "false"}
                  @mousedown=${(event) => {
                    event.preventDefault();
                    this.pick(hole.address, option);
                  }}
                >${option.label}</li>`,
              )}
        </ul></span
      >`;
    }

    renderRuns(runs, view) {
      return runs.map((run) => (run.hole ? this.renderHole(run.hole, view) : run.text));
    }

    /** A rows table: a header, a row per draft row with its remove, the total, the add. */
    renderRows(rows, view) {
      return html`<table class="rows" aria-label=${rows.label}>
          <thead>
            <tr>
              ${rows.columns.map((column) => html`<th scope="col" title=${column.help || nothing}>${column.label}</th>`)}
              <th scope="col"><span class="sr-only">${view.removeRowLabel}</span></th>
            </tr>
          </thead>
          <tbody>
            ${rows.rows.map(
              (row) => html`<tr data-row=${row.key}>
                ${row.cells.map((cell) => html`<td>${this.renderHole(cell, view)}</td>`)}
                <td>${renderActionButton({
                  label: html`<span aria-hidden="true">×</span><span class="sr-only">${view.removeRowLabel}</span>`,
                  tone: "quiet",
                  size: "sm",
                  onClick: () => this.removeRow(rows.field, row.key),
                })}</td>
              </tr>`,
            )}
          </tbody>
          ${rows.total !== null
            ? html`<tfoot>
                <tr>
                  <th scope="row" colspan=${Math.max(rows.columns.length - 1, 1)}>
                    ${rows.totalLabel}${rows.totalNote ? html`<br /><small>${rows.totalNote}</small>` : nothing}
                  </th>
                  <td data-total>${rows.total}</td>
                </tr>
              </tfoot>`
            : nothing}
        </table>
        ${rows.addable
          ? renderActionButton({label: rows.addLabel, size: "sm", onClick: () => this.addRow(rows.field)})
          : nothing}`;
    }

    renderBlock(block, view) {
      if (block.kind === "rows") return this.renderRows(block.rows, view);
      const runs = this.renderRuns(block.runs, view);
      if (block.kind === "title") return html`<h2>${runs}</h2>`;
      if (block.kind === "heading") return html`<h3>${runs}</h3>`;
      return html`<p>${runs}</p>`;
    }

    /**
     * The bar: the secondary action (3.31), the tag counting the values
     * still waiting with its jump to the first (3.31), and the submit.
     */
    renderBar(view) {
      const secondary = view.secondaryAction;
      return html`<div class="doc-actions">
        ${secondary
          ? html`<a class="am-link doc-secondary" href=${secondary.href} data-a2ui-live=${secondary.live || nothing}
              data-a2ui-carry=${view.carried ? "" : nothing}
              >${secondary.label}</a
            >`
          : nothing}
        ${view.pendingText && !view.carried
          ? html`<span class="am-badge" data-tone="warning" aria-live="polite">${view.pendingText}</span>`
          : nothing}
        ${view.firstPendingLabel && !view.carried
          ? html`<button type="button" class="am-link doc-first-pending" @click=${() => this.goToFirstPending()}>
              ${view.firstPendingLabel}
            </button>`
          : nothing}
        ${view.nextStep
          ? renderActionButton({
              label: view.nextStep.label,
              tone: "primary",
              disabled: view.submitDisabled,
              onClick: () => this.next(),
            })
          : renderActionButton({
              label: view.submitLabel,
              tone: "primary",
              busy: this.busy(),
              disabled: view.submitDisabled,
              onClick: () => this.submit(),
            })}
      </div>`;
    }

    render() {
      const props = this.controller?.props;
      if (!props) return nothing;
      const view = this.view();
      // 3.38: a later page of the flow draws the document's bar only.
      if (view.carried) {
        return html`<section aria-label=${view.label} data-carried>${this.renderBar(view)}</section>`;
      }
      if (view.error) {
        return html`<section aria-label=${view.label}><p class="doc-bar">${view.label}</p><p role="alert">${view.error}</p></section>`;
      }
      return html`<section aria-label=${view.label} data-pending=${view.pending}>
        <p class="doc-bar">${view.label}</p>
        <div class="pages">
          ${view.pages.map((page) => html`<article class="page">${page.map((block) => this.renderBlock(block, view))}</article>`)}
        </div>
        ${view.hint ? html`<p class="hint">${view.hint}</p>` : nothing}
        ${this.renderBar(view)}
      </section>`;
    }
  }

  customElements.define(tag, AshAdminEditableDocument);
}
