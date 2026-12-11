/**
 * The files a person chose in a form's upload fields (admin catalog 3.34,
 * `AshA2ui.Upload`), held in the browser until the form is submitted.
 *
 * The store is keyed by surface and field (`uploadKey`), and lives on
 * `globalThis`, so it outlives the surface that drew the field: a flow
 * whose pages are different LiveViews, reached by live navigation, finds
 * the files again when the person comes back. A full page load starts it
 * empty.
 *
 * The field's element (`fileUpload`) adds and removes files and mirrors the
 * store into the field's value (`describe`); the hook hands the files to
 * the LiveView's upload inputs when the form is submitted, and forgets
 * them once the submit succeeds. Each file is checked when it is chosen,
 * on its own (`checkFile`), with the rules LiveView applies again when it
 * arrives.
 */

const STORE_KEY = "__ASH_A2UI_UPLOADS__";

function store() {
  if (!globalThis[STORE_KEY]) {
    globalThis[STORE_KEY] = {files: new Map(), listeners: new Set(), next: 0};
  }
  return globalThis[STORE_KEY];
}

function notify(key) {
  for (const listener of [...store().listeners]) listener(key);
}

/** The store key of a surface's upload field. */
export function uploadKey(surfaceId, field) {
  return `${surfaceId}/${field}`;
}

/** The chosen files of a field, as `[{id, file}]`, in the order chosen. */
export function chosenFiles(key) {
  return [...(store().files.get(key) || [])];
}

/** Adds files to a field (or, `replace`, makes them its only files). Returns their entries. */
export function addFiles(key, files, {replace = false} = {}) {
  const added = [...files].map((file) => ({id: `f${++store().next}`, file}));
  const kept = replace ? [] : chosenFiles(key);
  store().files.set(key, [...kept, ...added]);
  notify(key);
  return added;
}

/** Removes one file from a field. */
export function removeFile(key, id) {
  const kept = chosenFiles(key).filter((entry) => entry.id !== id);
  if (kept.length === 0) store().files.delete(key);
  else store().files.set(key, kept);
  notify(key);
}

/** Forgets every file of the fields whose keys `match`. */
export function forgetFiles(match) {
  for (const key of [...store().files.keys()]) {
    if (match(key)) {
      store().files.delete(key);
      notify(key);
    }
  }
}

/** The fields of a surface holding files: `[[field, [{id, file}]]]`. */
export function surfaceFiles(surfaceId) {
  const prefix = `${surfaceId}/`;
  return [...store().files.entries()]
    .filter(([key, entries]) => key.startsWith(prefix) && entries.length > 0)
    .map(([key, entries]) => [key.slice(prefix.length), [...entries]]);
}

/** Calls `listener(key)` whenever a field's files change. Returns the unsubscribe. */
export function watchFiles(listener) {
  store().listeners.add(listener);
  return () => store().listeners.delete(listener);
}

/** The field value describing its files: `[{id, name, type, size}]`. */
export function describe(entries) {
  return entries.map(({id, file}) => ({
    id,
    name: String(file?.name ?? ""),
    type: String(file?.type ?? ""),
    size: Number(file?.size ?? 0),
  }));
}

/** A file's extension, lower case with its dot (`".pdf"`), or "". */
export function extension(name) {
  const match = /\.[^./\\]+$/.exec(String(name ?? ""));
  return match ? match[0].toLowerCase() : "";
}

/**
 * Whether a field that takes `accept` (extensions and MIME types, `[]` for
 * any) takes `file`: its extension is listed, its type is, or its type
 * falls under a listed `image/*`, `audio/*` or `video/*`.
 */
export function accepts(accept, file) {
  if (!Array.isArray(accept) || accept.length === 0) return true;
  const ext = extension(file?.name);
  const type = String(file?.type ?? "").toLowerCase();
  return accept.some((entry) => {
    const rule = String(entry).toLowerCase();
    if (rule.startsWith(".")) return rule === ext;
    if (rule.endsWith("/*")) return type.startsWith(rule.slice(0, -1));
    return rule === type;
  });
}

/**
 * The problem with choosing `file` for a field with `spec` ({accept,
 * maxFileSize, maxFiles}) when it already holds `count` files:
 * `"notAccepted"`, `"tooLarge"`, `"tooMany"`, or null when there is none.
 */
export function checkFile(spec, file, count = 0) {
  if (!accepts(spec?.accept, file)) return "notAccepted";
  const max = Number(spec?.maxFileSize);
  if (Number.isFinite(max) && max > 0 && Number(file?.size ?? 0) > max) return "tooLarge";
  const most = Number(spec?.maxFiles);
  if (spec?.multiple && Number.isFinite(most) && most > 0 && count >= most) return "tooMany";
  return null;
}

/**
 * Sorts chosen files into those a field takes, in order, and those it
 * refuses, each with its problem. A single-file field takes the last good
 * file and replaces what it held.
 */
export function sortChosen(spec, files, held = 0) {
  const taken = [];
  const refused = [];
  for (const file of files) {
    const count = spec?.multiple ? held + taken.length : 0;
    const problem = checkFile(spec, file, count);
    if (problem) refused.push({file, problem});
    else taken.push(file);
  }
  return {taken: spec?.multiple ? taken : taken.slice(-1), refused};
}

/**
 * A size in bytes as people read it, in decimal units (`"86 KB"`, `"1.2
 * MB"`), the way `AshA2ui.Upload.size_text/1` writes the field's limit.
 */
export function sizeText(bytes) {
  const n = Number(bytes) || 0;
  if (n < 1000) return `${n} B`;
  const units = [
    ["KB", 1e3],
    ["MB", 1e6],
    ["GB", 1e9],
  ];
  for (const [unit, scale] of units) {
    const value = n / scale;
    if (value < 1000 || unit === "GB") return `${Math.round(value * 10) / 10} ${unit}`;
  }
  return `${n} B`;
}

/** The kind of file it is, as its extension in capitals (`"PDF"`), or its type. */
export function kindText(file) {
  const ext = extension(file?.name);
  if (ext) return ext.slice(1).toUpperCase();
  return String(file?.type ?? "");
}

/** The cell icon name (catalog 3.27's file icons) for a file. */
export function fileIcon(file) {
  const ext = extension(file?.name);
  const type = String(file?.type ?? "");
  if (ext === ".pdf" || type === "application/pdf") return "file_pdf";
  if ([".doc", ".docx", ".odt", ".rtf", ".txt"].includes(ext) || type.startsWith("text/")) return "file_doc";
  if (type.startsWith("image/")) return "file_image";
  return "file";
}
