/**
 * A submit as the person goes through it: what its outcome means, and the
 * words of the dialogs held over it while it runs and when it fails. The
 * editableDocument (admin catalog 3.30) and the form's actionBar (3.100)
 * share them; each draws them with the catalog's confirm dialog
 * (`syncConfirmDialog` in ash_admin_leave_guard.js).
 *
 * The wire shapes are the editable document's: `submitWorking` is
 * `{title, body?}`, `submitFailed` is `{title, body?, retryLabel,
 * backLabel}`. Each element fills in its own placeholders (`fill`): the
 * document its `%{title}`, the form each `%{field}` from its values.
 */

const obj = (value) => (value && typeof value === "object" && !Array.isArray(value) ? value : {});

const str = (value) => (value === null || value === undefined ? "" : String(value));

/**
 * 3.30: what a submit's outcome (the `/ui/feedback` value) means: "done"
 * (a success), "values" (refused at the values or fields: code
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
 * 3.100: `text` with each `%{name}` replaced by `read(name)` as text (""
 * for no value); a placeholder `read` answers `undefined` for is left as
 * it is.
 */
export function fillPlaceholders(text, read) {
  return str(text).replace(/%\{(\w+)\}/g, (whole, name) => {
    const value = read(name);
    if (value === undefined) return whole;
    if (value === null) return "";
    return Array.isArray(value) ? value.map(str).join(", ") : str(value);
  });
}

/**
 * The blocking dialog's words while a submit runs, for the catalog's
 * confirm dialog, or null without a `working` declaration. `fill` fills in
 * the element's placeholders.
 */
export function workingTexts(working, fill = (text) => str(text)) {
  if (!working || typeof working !== "object") return null;
  return {
    title: fill(str(working.title)),
    body: fill(str(working.body)),
    confirmLabel: "",
    cancelLabel: "",
    blocking: true,
  };
}

/**
 * The failed dialog's words (confirm retries, cancel goes back), or null
 * without a `failed` declaration. 3.99: `message`, the failure's own words
 * when the server wrote some the person may read, replaces the body.
 */
export function failedTexts(failed, message, fill = (text) => str(text)) {
  if (!failed || typeof failed !== "object") return null;
  return {
    title: fill(str(failed.title)),
    body: str(message) || fill(str(failed.body)),
    confirmLabel: str(failed.retryLabel),
    cancelLabel: str(failed.backLabel),
  };
}
