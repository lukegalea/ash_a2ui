/**
 * AshA2uiTour: plays a tour of one surface with Driver.js (MIT).
 *
 * The tour is plain data the host builds (title, steps, each step's anchor).
 * An anchor is where the step points, in the vocabulary of
 * `AshA2ui.Manifest`:
 *
 *     {"selector": "[data-a2ui-action='archive']" | null,
 *      "shadow": false,
 *      "row": null | {"selector": "[data-a2ui-row-id]", "visible_only": true}}
 *
 * `selector` is a CSS selector, `shadow` says whether the elements it names
 * sit inside shadow roots (the manifest's `locators` entry for the attribute
 * the selector uses). With `shadow: false` only the document is searched, so
 * a locator that has moved into a shadow root is found missing, not guessed
 * at. With `shadow: true` every open shadow root below the document is
 * searched. Driver.js looks a string selector up with `document.querySelector`,
 * which never enters a shadow root, so this module resolves each anchor to
 * an element itself and hands Driver.js the element.
 *
 * A `row` anchor points at a control on a table row: `row.selector` names the
 * row frames, `selector` the control inside one (null: the row itself). The
 * first visible row (every row when `visible_only` is false) that holds the
 * control is used, so the step works on whichever record the reader has.
 *
 * Every anchor is resolved before the first step is shown. An anchor that
 * resolves to nothing, or to more than one element, stops the tour: nothing
 * is highlighted, a message is shown, and it carries
 * `data-a2ui-tour-error="missing" | "ambiguous"` (`"invalid"` when the data
 * itself is malformed) and `data-a2ui-tour-step="<step name>"`. A step is
 * never skipped. The two soft cases are a step with no anchor and a row anchor
 * on a table with no visible rows: those steps show their words without a
 * highlight, the second with a note that there is no row to point at.
 *
 * Driver.js options pass through: `playTour(tour, options)` calls
 * `driver({...defaults, ...options, steps})`. The defaults are the words
 * (buttons, progress) in the tour's locale (en, fr) and `showProgress`.
 *
 * Wiring (see documentation/topics/tours.md): load the hook lazily from `hooks.js`
 * (`AshA2uiTour`, event "a2ui:tour") and push the event from the LiveView that
 * handles the `helpArticle` `showMe` action:
 *
 *     push_event(socket, "a2ui:tour", %{tour: tour, options: %{}})
 *
 * The host owns the `driver.js` npm dependency and its stylesheet
 * (`driver.js/dist/driver.css`), the way it owns `lit` and `mermaid`.
 */

import {driver} from "driver.js";

const WORDS = {
  en: {
    next: "Next",
    back: "Back",
    done: "Done",
    close: "Close",
    progress: "{{current}} of {{total}}",
    missing: (title) => `The tour stopped: there is nothing on this page for "${title}".`,
    ambiguous: (title) => `The tour stopped: more than one thing on this page matches "${title}".`,
    invalid: () => "This tour cannot be shown.",
    noRow: () => "There is no row to point at yet.",
    continues: (title) => `The journey continues: ${title}`,
  },
  fr: {
    next: "Suivant",
    back: "Précédent",
    done: "Terminé",
    close: "Fermer",
    progress: "{{current}} sur {{total}}",
    missing: (title) => `La visite s'est arrêtée : rien sur cette page ne correspond à « ${title} ».`,
    ambiguous: (title) =>
      `La visite s'est arrêtée : plusieurs éléments de cette page correspondent à « ${title} ».`,
    invalid: () => "Cette visite ne peut pas être affichée.",
    noRow: () => "Il n'y a pas encore de ligne à montrer.",
    continues: (title) => `La suite du parcours : ${title}`,
  },
};

function wordsFor(locale) {
  const language = String(locale || document.documentElement.lang || "en").toLowerCase().split(/[-_]/)[0];
  return WORDS[language] || WORDS.en;
}

// --- anchors ------------------------------------------------------------------

/** Every match of `selector` below `root`, crossing open shadow roots when `deep`. */
function queryAll(root, selector, deep, out = []) {
  out.push(...root.querySelectorAll(selector));
  if (deep) {
    for (const node of root.querySelectorAll("*")) {
      if (node.shadowRoot) queryAll(node.shadowRoot, selector, true, out);
    }
  }
  return out;
}

function visible(element) {
  return typeof element.checkVisibility === "function" ? element.checkVisibility() : !element.hidden;
}

const isSelector = (value) => typeof value === "string" && value.trim() !== "";
const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

function validAnchor(anchor) {
  if (!isObject(anchor) || typeof anchor.shadow !== "boolean") return false;
  if (anchor.row === null || anchor.row === undefined) return isSelector(anchor.selector);
  return (
    isObject(anchor.row) &&
    isSelector(anchor.row.selector) &&
    typeof anchor.row.visible_only === "boolean" &&
    (anchor.selector === null || isSelector(anchor.selector))
  );
}

function matches(root, selector, deep) {
  try {
    return queryAll(root, selector, deep);
  } catch (_error) {
    return null; // a selector the browser cannot parse
  }
}

/**
 * Resolves an anchor to one element. Returns `{element}` (an element, or
 * `null` for a step with no anchor), `{noRow: true}` (a row anchor, no visible
 * row), or `{error: "missing" | "ambiguous" | "invalid"}`.
 */
export function resolveAnchor(anchor, root = document) {
  if (anchor === null || anchor === undefined) return {element: null};
  if (!validAnchor(anchor)) return {error: "invalid"};

  if (!anchor.row) {
    const found = matches(root, anchor.selector, anchor.shadow);
    if (found === null) return {error: "invalid"};
    if (found.length === 0) return {error: "missing"};
    return found.length === 1 ? {element: found[0]} : {error: "ambiguous"};
  }

  const frames = matches(root, anchor.row.selector, anchor.shadow);
  if (frames === null) return {error: "invalid"};
  const rows = anchor.row.visible_only ? frames.filter(visible) : frames;
  if (rows.length === 0) return {noRow: true};

  for (const row of rows) {
    if (anchor.selector === null) return {element: row};
    const found = matches(row, anchor.selector, anchor.shadow);
    if (found === null) return {error: "invalid"};
    if (found.length === 1) return {element: found[0]};
    if (found.length > 1) return {error: "ambiguous"};
  }
  return {error: "missing"};
}

// --- the tour -----------------------------------------------------------------

let active = null;
let highlighted = [];

function clear() {
  // Driver.js reports a destroy to `onDestroyed` only once its first
  // transition has ended, so a tour replaced sooner is released here.
  if (active) active.destroy();
  for (const element of highlighted) release(element);
  active = null;
  highlighted = [];
  for (const node of document.querySelectorAll("[data-a2ui-tour-error]")) node.remove();
}

function release(element) {
  element.classList.remove("driver-active-element", "driver-no-interaction");
  for (const name of ["aria-haspopup", "aria-expanded", "aria-controls"]) element.removeAttribute(name);
}

function escapeHtml(text) {
  return String(text).replace(/[&<>"']/g, (c) => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"})[c]);
}

function paragraph(text, kind) {
  const attributes = kind ? ` class="ash-a2ui-tour-note" data-kind="${escapeHtml(kind)}"` : "";
  return `<p${attributes}>${escapeHtml(text)}</p>`;
}

function description(step, extra) {
  const body = (Array.isArray(step.body) ? step.body : [])
    .filter((line) => isObject(line) && typeof line.text === "string")
    .map((line) => paragraph(line.text, line.type === "note" ? line.kind || "info" : null));
  return [...body, ...extra.map((text) => paragraph(text))].join("");
}

function showError(reason, step, words) {
  const title = (step && (step.title || step.name)) || "";
  const node = document.createElement("div");
  node.className = "ash-a2ui-tour-error";
  node.setAttribute("role", "alert");
  node.setAttribute("data-a2ui-tour-error", reason);
  if (step && typeof step.name === "string") node.setAttribute("data-a2ui-tour-step", step.name);
  node.style.cssText =
    "position:fixed;left:50%;bottom:24px;transform:translateX(-50%);max-width:min(32rem,calc(100vw - 32px));" +
    "z-index:2147483647;padding:12px 16px;border-radius:8px;background:#1f2937;color:#fff;" +
    "font:14px/1.4 system-ui,sans-serif;box-shadow:0 8px 24px rgba(0,0,0,.35);display:flex;gap:12px;align-items:center";
  const message = document.createElement("span");
  message.textContent = words[reason](title);
  const close = document.createElement("button");
  close.type = "button";
  close.textContent = words.close;
  close.style.cssText = "background:none;border:1px solid currentColor;color:inherit;border-radius:4px;padding:2px 8px;cursor:pointer";
  close.addEventListener("click", () => node.remove());
  node.append(message, close);
  document.body.appendChild(node);
}

function validTour(tour) {
  return (
    isObject(tour) &&
    Array.isArray(tour.steps) &&
    tour.steps.length > 0 &&
    tour.steps.every((step) => isObject(step) && isSelector(step.name))
  );
}

/**
 * Plays `tour` on the current page. Returns the Driver.js instance, or `null`
 * when the tour stopped (the message is on the page). `options` are Driver.js
 * options, passed through over the defaults.
 */
export function playTour(tour, options = {}) {
  clear();
  const words = wordsFor(isObject(tour) ? tour.locale : null);

  if (!validTour(tour)) {
    showError("invalid", null, words);
    return null;
  }

  const resolved = [];
  for (const step of tour.steps) {
    const found = resolveAnchor(step.anchor);
    if (found.error) {
      showError(found.error, step, words);
      return null;
    }
    resolved.push(found);
  }

  const last = tour.steps.length - 1;
  const steps = tour.steps.map((step, index) => {
    const extra = [];
    if (resolved[index].noRow) extra.push(words.noRow());
    if (index === last && isObject(tour.continues) && typeof tour.continues.title === "string") {
      extra.push(words.continues(tour.continues.title));
    }
    const popover = {description: description(step, extra)};
    if (typeof step.title === "string") popover.title = escapeHtml(step.title);
    return resolved[index].element ? {element: resolved[index].element, popover} : {popover};
  });

  // Driver.js tidies the highlighted element's class with
  // `document.querySelectorAll`, which never reaches a shadow root, so the
  // elements this tour highlighted are tidied here when it ends.
  highlighted = resolved.map((found) => found.element).filter(Boolean);
  const chained = options.onDestroyed;

  active = driver({
    showProgress: true,
    nextBtnText: words.next,
    prevBtnText: words.back,
    doneBtnText: words.done,
    progressText: words.progress,
    ...options,
    onDestroyed: (...args) => {
      for (const element of highlighted) release(element);
      if (typeof chained === "function") chained(...args);
    },
    steps,
  });
  active.drive();
  return active;
}

/** The LiveView hook: plays the tour a host pushes with "a2ui:tour". */
export const AshA2uiTour = {
  mounted() {
    this.handleEvent("a2ui:tour", ({tour, options}) => playTour(tour, options || {}));
  },
  destroyed() {
    clear();
  },
};
