/**
 * A button whose act cannot be done now, and why (3.74, `AshA2ui.Refusal`).
 *
 * An entry with a `refusal` (`{path, label, unknown}`) names the key of its record that holds what speaks against the
 * act: a list of words, which the server read from the rule that refuses it. Only an empty list lets the button run the
 * act (`readRefusal`). With anything else the button stays where it is and in the tab order, is `aria-disabled` and
 * described by the words, and shows them while it has the keyboard's focus or the pointer is on it. A press says them
 * and sends nothing.
 *
 * The words are in a popover, so that neither a table's frame nor a pinned bar cuts them, which is a child of the
 * element that shows it, so that the pointer can go to it.
 */

/** The name of the element round a button that has a refusal. */
export const REFUSAL_TAG = "ash-admin-refusal";

const isText = (each) => typeof each === "string" && each.trim() !== "";

/**
 * What speaks against the act of an entry on `record`, as `{label, reasons}`, or null when nothing does: the entry has
 * no `refusal`, or its list is there and is empty. A list that is missing or is not one of texts is the reason that
 * nothing is known of it.
 */
export function readRefusal(refusal, record) {
  if (refusal === undefined || refusal === null) return null;
  const said = record && typeof record === "object" ? record[refusal.path] : undefined;
  if (Array.isArray(said) && said.length === 0) return null;
  const read = Array.isArray(said) && said.every(isText);
  const label = isText(refusal.label) ? refusal.label : "Not available now:";
  const unknown = isText(refusal.unknown) ? refusal.unknown : "Whether this can be done now is not known.";
  return {label, reasons: read ? said : [unknown]};
}

/**
 * Says `words` to who cannot see them. The region is one for the document, since a menu, which a button can be in, may
 * hold nothing but its items; in an open dialog it is the dialog's, as nothing outside of one is read.
 */
function say(words, from) {
  let around = from;
  while (around && !(around instanceof HTMLDialogElement && around.open)) around = around.parentNode ?? around.host;
  const place = around ?? document.body;
  let live = place.querySelector(":scope > [data-am-said]");
  if (!live) {
    live = document.createElement("div");
    live.dataset.amSaid = "";
    live.ariaLive = "polite";
    live.style.cssText = "position:fixed;width:1px;height:1px;margin:-1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap";
    place.append(live);
  }
  live.textContent = "";
  // After it is empty and there: a region whose text stays the same is not read again, nor one that comes with its text.
  setTimeout(() => {
    live.textContent = words;
  }, 100);
}

/** The room between the words and the edge of the window. */
const EDGE = 8;
/** The room between the button and the words, for the line round what has the focus. */
const GAP = 6;
/** How long the pointer may be on its way over it, in ms. */
const CROSSING = 200;

function defineRefusalElement() {
  if (customElements.get(REFUSAL_TAG)) return;

  // It draws nothing itself: its children are its user's, in that one's root, where the button can name its words.
  class AshAdminRefusal extends HTMLElement {
    constructor() {
      super();
      this._over = false;
      this._focused = false;
      this._pressed = false;
      this._place = () => this.place();
      this._outside = (event) => {
        if (!event.composedPath().includes(this)) this.forget();
      };
      // Its user draws the words, and takes them away when nothing speaks against the act any more.
      this._drawn = new MutationObserver(() => this.sync());
    }

    connectedCallback() {
      this.addEventListener("pointerenter", this);
      this.addEventListener("pointerleave", this);
      this.addEventListener("focusin", this);
      this.addEventListener("focusout", this);
      this.addEventListener("keydown", this);
      this._drawn.observe(this, {childList: true});
    }

    disconnectedCallback() {
      this._drawn.disconnect();
      this.forget();
    }

    get words() {
      return this.querySelector(":scope > [popover]");
    }

    handleEvent(event) {
      if (event.type === "keydown") {
        if (event.key !== "Escape" || !this.shown) return;
        // The first one is for the words, and not for the menu or the dialog that the button is in.
        event.stopPropagation();
        event.preventDefault();
        this.forget();
        return;
      }
      if (event.type === "pointerenter" || event.type === "pointerleave") clearTimeout(this._leaving);
      if (event.type === "pointerenter") this._over = event.pointerType !== "touch";
      if (event.type === "pointerleave") {
        this._leaving = setTimeout(() => {
          this._over = false;
          this.sync();
        }, CROSSING);
      }
      if (event.type === "focusin") this._focused = event.target.matches(":focus-visible");
      if (event.type === "focusout") this._focused = this._pressed = false;
      this.sync();
    }

    /** A press on the button: its words are shown until something else is done, and said. */
    press() {
      this._pressed = true;
      this.sync();
      const words = [...(this.words?.children ?? [])].map((each) => each.textContent.trim());
      if (words.length > 0) say(words.join(" "), this);
    }

    forget() {
      clearTimeout(this._leaving);
      this._over = this._focused = this._pressed = false;
      this.sync();
    }

    get shown() {
      return this.words?.matches(":popover-open") === true;
    }

    sync() {
      const words = this.words;
      const show = words !== null && this.isConnected && (this._over || this._focused || this._pressed);
      if (show && !this.shown) words.showPopover();
      if (!show && this.shown) words.hidePopover();
      const listen = show ? "addEventListener" : "removeEventListener";
      document[listen]("pointerdown", this._outside, true);
      window[listen]("scroll", this._place, true);
      window[listen]("resize", this._place);
      if (show) this.place();
    }

    /** Under the button, or over it where there is more room, and inside the window from side to side. */
    place() {
      const words = this.words;
      const button = this.querySelector("[data-am-button]") ?? this.firstElementChild;
      if (!words || !button || !this.shown) return;
      const box = button.getBoundingClientRect();
      const {clientWidth: width, clientHeight: height} = document.documentElement;
      const below = height - box.bottom;
      const over = words.offsetHeight + GAP + EDGE > below && box.top > below;
      const start = getComputedStyle(this).direction === "rtl" ? box.right - words.offsetWidth : box.left;
      words.style.left = `${Math.max(EDGE, Math.min(start, width - words.offsetWidth - EDGE))}px`;
      words.style.top = `${over ? Math.max(EDGE, box.top - GAP - words.offsetHeight) : box.bottom + GAP}px`;
    }
  }

  customElements.define(REFUSAL_TAG, AshAdminRefusal);
}

/**
 * `styles` for the element that draws the buttons, and `renderRefusable(entry, draw)`, which draws one:
 *
 *   entry.refusal   as the wire has it; without one, what is drawn is `draw({})` alone
 *   entry.record    the record or row it is read from
 *   entry.id        a name of the button that no other in the same root has
 *   entry.onClick   what a press does while nothing speaks against it
 *
 * `draw(opts)` draws the button with `opts`, which are options of `renderActionButton`: `onClick`, and for an act that
 * is refused `unavailable` and `describedBy`.
 */
export function refusals({html, css, nothing}) {
  defineRefusalElement();

  const styles = css`
    ash-admin-refusal {
      display: contents;
    }
    /* It can be reached and read, so it is no lighter than its words may be. */
    .am-btn[data-unavailable] {
      color: var(--ash-admin-refused-ink, var(--am-text-muted));
      background: var(--ash-admin-refused-ground, transparent);
      border: var(--ash-admin-button-border-width, 1px) dashed var(--ash-admin-refused-edge, var(--am-border-strong));
      text-decoration-line: none;
      cursor: help;
    }
    .am-why {
      position: fixed;
      inset: auto;
      margin: 0;
      box-sizing: border-box;
      width: max-content;
      max-width: min(22rem, calc(100vw - 16px));
      max-height: calc(100vh - 16px);
      overflow: auto;
      padding: var(--am-space-s) var(--am-space-m);
      /* 3.102: a theme may draw the words as its tooltips are drawn. */
      border: var(--am-border-width) solid var(--ash-admin-refused-tip-edge, var(--am-border));
      border-radius: var(--am-radius-m);
      background: var(--ash-admin-refused-tip-ground, var(--am-surface, #fff));
      color: var(--ash-admin-refused-tip-ink, var(--am-text));
      box-shadow: var(--ash-admin-refused-tip-shadow, var(--am-shadow-2));
      font-size: var(--am-font-size-s);
      font-weight: var(--am-font-weight-regular);
      line-height: 1.45;
      text-align: start;
      white-space: normal;
      overflow-wrap: anywhere;
      cursor: auto;
    }
    .am-why > span {
      display: block;
    }
    .am-why > [data-label] {
      font-weight: var(--am-font-weight-semibold);
    }
    /* 3.102: a theme whose tooltips say the reason alone leaves out the line over it. */
    .am-why > [data-label] {
      display: var(--ash-admin-refused-tip-label, block);
    }
    .am-why > span + span {
      margin-block-start: var(--am-space-2xs);
    }
  `;

  const renderRefusable = ({refusal, record, id, onClick}, draw) => {
    if (refusal === undefined || refusal === null) return draw({onClick});
    const refused = readRefusal(refusal, record);
    const describedBy = `am-why-${encodeURIComponent(id)}`;
    const press = (event) => {
      event.stopPropagation();
      event.currentTarget.closest(REFUSAL_TAG)?.press();
    };
    // The button is the same one with and without its reasons, so that it keeps the focus when they change.
    return html`<ash-admin-refusal data-refused=${refused ? "true" : nothing}
      >${draw(refused ? {unavailable: true, describedBy, onClick: press} : {onClick})}${refused
        ? html`<span class="am-why" id=${describedBy} popover="manual" @click=${(event) => event.stopPropagation()}
              ><span data-label>${refused.label}</span>${refused.reasons.map((reason) => html`<span data-reason>${reason}</span>`)}</span
            >`
        : nothing}</ash-admin-refusal
    >`;
  };

  /**
   * 3.102: a link that leads to an act (`leads_to`), drawn with `renderRefusable`. It is one `<a>` whether or not
   * something speaks against the act, so that it keeps the focus when its reasons come or go: while it is refused it
   * has no address, stays in the tab order, is `aria-disabled` and described by the reasons, and a press (a click,
   * Enter or Space) shows them and follows nothing.
   *
   *   entry.className, entry.href, entry.title, entry.shortcut, entry.content   how the link is drawn
   */
  const renderRefusableLink = ({refusal, record, id, href, className, title, shortcut, content}) =>
    renderRefusable({refusal, record, id}, ({unavailable = false, describedBy, onClick}) => {
      const pressed = (event) => {
        if (!unavailable) return;
        if (event.type === "keydown" && event.key !== "Enter" && event.key !== " ") return;
        event.preventDefault();
        onClick(event);
      };
      return html`<a
        class=${className}
        data-am-button
        ?data-unavailable=${unavailable}
        href=${unavailable || !href ? nothing : href}
        role=${unavailable ? "link" : nothing}
        tabindex=${unavailable ? "0" : nothing}
        aria-disabled=${unavailable ? "true" : nothing}
        aria-describedby=${describedBy || nothing}
        aria-keyshortcuts=${shortcut ? shortcut.toUpperCase() : nothing}
        title=${title || nothing}
        @click=${pressed}
        @keydown=${pressed}
        >${content}</a
      >`;
    });

  return {styles, renderRefusable, renderRefusableLink};
}
