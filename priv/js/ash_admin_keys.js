/**
 * The keys of acts (3.78, `key` on an `action` and on an `act` of `pinned_acts`, `AshA2ui.Keys`), and the sheet that
 * lists them.
 *
 * A key is one letter. It presses the button of its act, and so does what the button does, with its refusal, its
 * question and its preview. It works only where that button is shown and can be pressed: the one of a pinned act on the
 * whole page, the one of a row while the focus is in that row. It does nothing
 *
 *   - while the person types, or is in something that takes letters itself (a select, a menu, a tree),
 *   - with a dialog open,
 *   - with a modifier, or when it is held down,
 *   - when something nearer to the focus has used it,
 *   - when two acts of the window claim it, which can be where a page has two surfaces: none is then run,
 *   - while the person has turned the keys off, which is kept in this browser (WCAG 2.1.4).
 *
 * An element whose acts have keys is a holder: `pressFor(letter, path)` gives what presses the button, or null, and
 * `requestUpdate()` draws it again when the keys are turned on or off.
 */

const STORE = "ash_a2ui:keys";

const holders = new Set();
const sheets = new Set();
let off = null;
let made = 0;

/** Whether the person has turned the keys off. */
export function keysAreOff() {
  if (off === null) {
    try {
      off = window.localStorage.getItem(STORE) === "off";
    } catch {
      off = false;
    }
  }
  return off;
}

/** Turns the keys off or on, for every surface of this browser. Where nothing can be stored, for this page. */
export function turnKeysOff(value) {
  off = value === true;
  try {
    if (off) window.localStorage.setItem(STORE, "off");
    else window.localStorage.removeItem(STORE);
  } catch {
    // It holds until the page is left.
  }
  for (const each of [...holders, ...sheets]) each.requestUpdate();
}

const onStorage = (event) => {
  if (event.key !== STORE && event.key !== null) return;
  off = null;
  for (const each of [...holders, ...sheets]) each.requestUpdate();
};

/** The letter that was pressed, or null. Caps Lock does not matter, and a keyboard of another script is read by where its key is. */
export function letterOf(event) {
  if (event.defaultPrevented || event.repeat || event.isComposing) return null;
  if (event.ctrlKey || event.altKey || event.metaKey || event.shiftKey) return null;
  const key = typeof event.key === "string" ? event.key : "";
  if (/^[a-z]$/i.test(key)) return key.toLowerCase();
  if (/^\p{L}$/u.test(key) && !/^\p{Script=Latin}$/u.test(key)) return /^Key([A-Z])$/.exec(event.code ?? "")?.[1].toLowerCase() ?? null;
  return null;
}

/** The inputs that take no letters. */
const SILENT = ["button", "checkbox", "color", "file", "image", "radio", "range", "reset", "submit"];
const TYPED = ["application", "combobox", "listbox", "menu", "menubar", "searchbox", "spinbutton", "textbox", "tree"];

/** Whether what has the focus takes letters itself. */
export const takesLetters = (path) =>
  path.some((each) => {
    if (!each?.localName) return false;
    if (each.localName === "input") return !SILENT.includes(each.type);
    return ["select", "textarea"].includes(each.localName) || each.isContentEditable === true || TYPED.includes(each.getAttribute("role"));
  });

const DIALOGS = 'dialog[open], [role="dialog"], [role="alertdialog"], [aria-modal="true"]';
const visible = (element) => element.checkVisibility({visibilityProperty: true});

/** Whether a dialog is open anywhere in the window, through every shadow root. */
export function dialogIsOpen(root = document) {
  for (const each of root.querySelectorAll("*")) {
    if (each.matches(DIALOGS) && visible(each)) return true;
    if (each.shadowRoot && dialogIsOpen(each.shadowRoot)) return true;
  }
  return false;
}

/** Presses `button` as the pointer would, where it can be. One that is refused says why, next to itself. */
export function press(button) {
  if (!button?.isConnected || !visible(button)) return;
  for (let each = button; each; each = each.parentElement ?? each.getRootNode().host) if (each.inert) return;
  // Its words are shown while it has the focus, and Escape takes them away.
  if (button.getAttribute("aria-disabled") === "true") button.focus({focusVisible: true});
  button.click();
}

function onKeydown(event) {
  const path = event.composedPath();
  if (event.key === "?" && !event.defaultPrevented && !event.ctrlKey && !event.altKey && !event.metaKey) {
    if (keysAreOff() || takesLetters(path)) return;
    // Two surfaces have a sheet each: it is that of the one that has the focus.
    const sheet = sheets.size === 1 ? [...sheets][0] : [...sheets].find((each) => each.isNear(path));
    if (!sheet || dialogIsOpen()) return;
    event.preventDefault();
    sheet.show();
    return;
  }
  const letter = letterOf(event);
  if (letter === null || keysAreOff() || takesLetters(path)) return;
  const found = [...holders].map((each) => each.pressFor(letter, path)).filter(Boolean);
  if (found.length !== 1 || dialogIsOpen()) return;
  event.preventDefault();
  found[0]();
}

function listen() {
  const method = holders.size + sheets.size > 0 ? "addEventListener" : "removeEventListener";
  window[method]("keydown", onKeydown);
  window[method]("storage", onStorage);
}

const keeper = (all) => ({
  add(each) {
    all.add(each);
    listen();
  },
  remove(each) {
    all.delete(each);
    listen();
  },
});

/** The elements whose acts have keys, while they are in the page. */
export const keyHolders = keeper(holders);
const keySheets = keeper(sheets);

/** The key of an entry that the server sent, or null. */
export const keyOf = (entry) => (typeof entry?.key === "string" && /^[a-z]$/.test(entry.key) ? entry.key : null);

/** What a button says of its key: nothing while they are off. */
export const shownKey = (entry) => (keysAreOff() ? null : keyOf(entry));

const list = (value) => (Array.isArray(value) ? value : []);

export function defineShortcutSheetElement({A2uiLitElement, A2uiController, api, tag, lit, styles, str, renderActionButton}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  /**
   * The button that opens the sheet, and the sheet: the keys of the page's acts, as the server listed them from the acts
   * that it sent, and the switch that turns them off.
   *
   *   groups   [{label, keys: [{key, label}]}]
   *   strings  {open, title, where, use, off, close}
   */
  class AshAdminShortcutSheet extends A2uiLitElement {
    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          margin-block-start: var(--am-space-l);
          text-align: end;
        }
        dialog {
          box-sizing: border-box;
          width: min(28rem, calc(100% - 2 * var(--am-space-l)));
          max-height: calc(100% - 2 * var(--am-space-l));
          padding: var(--am-space-xl);
          overflow: auto;
          border: 1px solid var(--am-border);
          border-radius: var(--am-radius-l);
          background: var(--am-surface);
          box-shadow: var(--am-shadow-3);
          color: var(--am-text);
          font-size: var(--am-font-size-m);
          text-align: start;
          overflow-wrap: anywhere;
        }
        dialog::backdrop {
          background: rgb(15 23 42 / 0.45);
        }
        h2 {
          margin: 0 0 var(--am-space-s);
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
        }
        h2:focus {
          outline: none;
        }
        h3 {
          margin: var(--am-space-l) 0 var(--am-space-2xs);
          font-size: var(--am-font-size-s);
          font-weight: var(--am-font-weight-semibold);
        }
        p {
          margin: 0;
          color: var(--am-text-muted);
        }
        ul {
          margin: 0;
          padding: 0;
          list-style: none;
        }
        li {
          display: flex;
          align-items: baseline;
          gap: var(--am-space-s);
          padding-block: var(--am-space-2xs);
        }
        li + li {
          border-block-start: 1px solid var(--am-border);
        }
        li > span {
          min-width: 0;
        }
        kbd {
          flex: none;
        }
        ul[data-off] kbd {
          text-decoration: line-through;
        }
        label {
          display: flex;
          align-items: center;
          gap: var(--am-space-s);
          min-height: 24px;
          margin-block: var(--am-space-l) var(--am-space-2xs);
        }
        input {
          flex: none;
          width: 1.125rem;
          height: 1.125rem;
          margin: 0;
          accent-color: var(--am-primary);
        }
        input:focus-visible {
          outline: 2px solid var(--am-focus);
          outline-offset: 2px;
        }
        .close {
          margin-block-start: var(--am-space-l);
          text-align: end;
        }
        @media print {
          :host {
            display: none;
          }
        }
      `,
    ];

    constructor() {
      super();
      // Two surfaces of one page have two sheets, and no two headings the same id.
      this.name = `am-keys-${(made += 1)}`;
    }

    createController() {
      return new A2uiController(this, api);
    }

    connectedCallback() {
      super.connectedCallback();
      keySheets.add(this);
    }

    disconnectedCallback() {
      super.disconnectedCallback();
      keySheets.remove(this);
    }

    /** Whether what has the focus is in the surface of this sheet. */
    isNear(path) {
      let each = this;
      while (each && each.localName !== "a2ui-surface") each = each.parentElement ?? each.getRootNode().host;
      return Boolean(each) && path.includes(each);
    }

    get dialog() {
      return this.renderRoot?.querySelector("dialog");
    }

    show() {
      if (this.dialog && !this.dialog.open) this.dialog.showModal();
    }

    /** The groups as they are drawn: an entry without a key or a label is left out. */
    get groups() {
      return list(this.controller?.props?.groups)
        .map((group) => ({
          label: str(group?.label),
          keys: list(group?.keys).filter((each) => keyOf(each) !== null && str(each.label) !== ""),
        }))
        .filter((group) => group.keys.length > 0);
    }

    render() {
      const {groups} = this;
      if (groups.length === 0) return nothing;
      const words = this.controller.props.strings || {};
      const isOff = keysAreOff();
      return html`${renderActionButton({label: str(words.open), tone: "quiet", size: "sm", shortcut: isOff ? null : "?", onClick: () => this.show()})}
        <dialog aria-labelledby=${this.name} data-a2ui-shortcuts>
          <h2 id=${this.name} tabindex="-1" autofocus>${str(words.title)}</h2>
          <p>${str(words.where)}</p>
          ${groups.map(
            ({label, keys}, at) => html`<h3 id=${`${this.name}-${at}`}>${label}</h3>
              <ul aria-labelledby=${`${this.name}-${at}`} ?data-off=${isOff}>
                ${keys.map((each) => html`<li><kbd>${each.key.toUpperCase()}</kbd><span>${each.label}</span></li>`)}
              </ul>`,
          )}
          <label><input type="checkbox" .checked=${!isOff} @change=${(event) => turnKeysOff(!event.target.checked)} />${str(words.use)}</label>
          <p role="status">${isOff ? str(words.off) : nothing}</p>
          <div class="close">${renderActionButton({label: str(words.close), onClick: () => this.dialog?.close()})}</div>
        </dialog>`;
    }
  }

  customElements.define(tag, AshAdminShortcutSheet);
}
