/**
 * Asking before the person leaves the page with unsaved edits: the
 * `leaveGuard` of an editableDocument (admin catalog 3.31) and of a saveBar
 * (3.93). One machine for both.
 *
 * An element that guards its edits calls `watchLeaving(host)` once it is
 * connected and the function it returns once it is not. The host says
 * whether leaving now would drop edits (`dirty()`), whether it is already
 * asking (`asking()`), and opens its leave dialog (`ask(to)`); `keeps(link)`,
 * optional, answers a link that does not leave its edits. A click on a link
 * out of the page (`leavingLink`) is stopped on the window in the capture
 * phase, before LiveView's link handler and the AshA2ui hook's live links;
 * LiveView's `phx:before-navigate` (back and forward, LiveView 1.2.8 and
 * later) is cancelled; and `beforeunload` asks with the browser's own
 * prompt, whose words no page can set. The dialog's discard choice goes on
 * with `followLeave(to)`: the link clicked again, back or forward again, or
 * the address. The dialog's words are `leaveConfirm(props)`, for the
 * catalog's confirm dialog, which `syncConfirmDialog` mounts.
 */

const obj = (value) => (value && typeof value === "object" && !Array.isArray(value) ? value : {});

const str = (value) => (value === null || value === undefined ? "" : String(value));

/**
 * The leave guard's words for the confirm dialog: `{title, body,
 * confirmLabel, cancelLabel, destructive}` (confirm discards and leaves,
 * cancel keeps editing), or null when `props` declare none.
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
 * The link a click would follow off the page, or null: the first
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
 * Listens on the window for the person leaving the page while `host` holds
 * edits (see the module's doc), and returns the function that stops
 * listening. `ask(to)` gets where the person was going: `{link}`, or
 * `{href, pop, direction}` from LiveView's navigation.
 */
export function watchLeaving(host) {
  if (typeof globalThis.addEventListener !== "function") return () => {};
  const listeners = [
    [
      "click",
      (event) => {
        if (host.asking() || !host.dirty()) return;
        const link = leavingLink(event, globalThis.location);
        if (!link || host.keeps?.(link)) return;
        event.preventDefault();
        event.stopImmediatePropagation();
        host.ask({link});
      },
      true,
    ],
    [
      "phx:before-navigate",
      (event) => {
        if (!host.dirty()) return;
        event.preventDefault();
        if (host.asking()) return;
        const detail = obj(event.detail);
        host.ask({href: str(detail.href), pop: detail.pop === true, direction: str(detail.direction)});
      },
      false,
    ],
    [
      "beforeunload",
      (event) => {
        if (!host.dirty()) return;
        event.preventDefault();
        event.returnValue = "";
      },
      false,
    ],
  ];
  for (const [type, listener, capture] of listeners) globalThis.addEventListener(type, listener, capture);
  return () => {
    for (const [type, listener, capture] of listeners) globalThis.removeEventListener(type, listener, capture);
  };
}

/** Goes where the person was going when the leave dialog asked (`ask(to)`'s `to`). */
export function followLeave(to) {
  const where = obj(to);
  if (where.link) where.link.click();
  else if (where.pop) where.direction === "backward" ? globalThis.history?.back() : globalThis.history?.forward();
  else if (where.href) globalThis.location?.assign(where.href);
}

/**
 * Mounts the catalog's confirm dialog (`tag`) in `host`'s render root with
 * `texts` (`{title, body, confirmLabel, cancelLabel, blocking?,
 * destructive?}`), or removes it when `texts` is null. Its focus trap,
 * focus restore and Escape come with it. Its confirm and cancel call the
 * host's `onDialogConfirm` and `onDialogCancel`. Returns whether a dialog
 * is up.
 */
export function syncConfirmDialog(host, tag, texts) {
  let dialog = host._amDialogEl;

  if (!texts) {
    if (dialog) {
      dialog.open = false;
      dialog.remove();
    }
    return false;
  }

  if (!tag || !customElements.get(tag)) return false;
  if (!dialog) {
    dialog = document.createElement(tag);
    dialog.addEventListener("confirm", () => host.onDialogConfirm());
    dialog.addEventListener("cancel", () => host.onDialogCancel());
    host._amDialogEl = dialog;
  }
  dialog.title = texts.title;
  dialog.body = texts.body;
  dialog.confirmLabel = texts.confirmLabel;
  dialog.cancelLabel = texts.cancelLabel;
  dialog.destructive = Boolean(texts.destructive);
  dialog.blocking = Boolean(texts.blocking);
  if (!dialog.parentNode) host.renderRoot.appendChild(dialog);
  // Open last: the dialog focuses its heading once mounted.
  if (!dialog.open) dialog.open = true;
  return true;
}
