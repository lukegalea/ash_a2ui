/**
 * The acts of a page that stay in view (3.73, `pinned_acts`, `AshA2ui.PinnedActs`): a bar at the bottom of the page
 * that names the record its buttons act on.
 *
 *   record   the record, `/detail/<context>`
 *   chosen   the id of the chosen one, `/context/<context>/value`
 *   label    the key of the record that names it
 *   actions  as those of a page header: {name, label, variant, tone?, title?, visible?, href? | action?, key?, prompt?}
 *   strings  every word that the bar can say
 *
 * `barModel()` is what it draws, and `onAct(act)` runs a button. A host that draws the bar itself keeps both, and
 * keeps `this.place` (below) if its bar is pinned. An act with a `prompt` (3.91) opens the grid's prompt dialog, drawn
 * by `renderPrompt()`, and runs on its Confirm.
 *
 * It sticks to the bottom of what the page scrolls in, and stands after the page's last row, which is therefore above
 * it at the end. What it must not do is cover the control that has the focus: see `createPlace`.
 */

import {keyHolders, keyOf, press, shownKey} from "./ash_admin_keys.js";
import {scrollFrame} from "./ash_admin_page.js";

/** The part of its window that the bar may take and still be pinned. */
const SHARE = 1 / 3;
/** The room left between the bar and what it would have covered, for the line round what has the focus. */
const ROOM = 8;

/** A dialog is over the page and over the bar: what has the focus in one is not covered by it. */
const overThePage = (path) =>
  path.some((each) => each instanceof Element && (each.matches("dialog[open], [popover]") || getComputedStyle(each).position === "fixed"));

/**
 * Where the bar `host` is: `data-pinned` on it while it takes no more than a third of its window, with
 * `--am-pinned-height` on the page, for the other bars that stick to the bottom; and the focused control brought out
 * above it, and above the `others` (a selector), which stand on the bar. `start()` when the bar is in the page, `stop()` when it leaves.
 */
export function createPlace(host, others = "") {
  let page = null;
  let focused = [];
  let observer = null;

  const uncover = () => {
    const [target] = focused;
    if (!target?.isConnected || !host.hasAttribute("data-pinned") || overThePage(focused)) return;
    const over = others === "" ? [] : [...host.getRootNode().querySelectorAll(others)].filter((each) => each.offsetHeight > 0);
    if (over.some((each) => focused.includes(each))) return;
    const bar = Math.min(...[host, ...over].map((each) => each.getBoundingClientRect().top));
    const box = target.getBoundingClientRect();
    if (box.bottom + ROOM <= bar) return;
    const scroller = scrollFrame(host).at(-1);
    if (!scroller) return;
    const top = scroller === document.scrollingElement ? 0 : scroller.getBoundingClientRect().top;
    // One that is higher than the room over the bar keeps its top in view.
    const by = Math.min(box.bottom + ROOM - bar, box.top - top);
    if (by > 0) scroller.scrollBy({top: by, behavior: "instant"});
  };

  const measure = () => {
    const scroller = scrollFrame(host).at(-1);
    if (!scroller || !page) return;
    const height = host.offsetHeight;
    const pinned = height <= (scroller === document.scrollingElement ? window.innerHeight : scroller.clientHeight) * SHARE;
    host.toggleAttribute("data-pinned", pinned);
    page.style.setProperty("--am-pinned-height", pinned ? `${height}px` : "0px");
    uncover();
  };

  const onFocusIn = (event) => {
    const path = event.composedPath();
    focused = path.includes(host) ? [] : path.slice(0, path.indexOf(page));
    uncover();
  };
  const onFocusOut = () => {
    focused = [];
  };

  const stop = () => {
    if (!page) return;
    observer.disconnect();
    window.removeEventListener("resize", measure);
    page.removeEventListener("focusin", onFocusIn);
    page.removeEventListener("focusout", onFocusOut);
    page.style.removeProperty("--am-pinned-height");
    page = null;
  };

  const start = () => {
    const around = host.getRootNode()?.host ?? host.parentElement;
    if (page === around) return;
    stop();
    if (!around) return;
    page = around;
    observer = new ResizeObserver(measure);
    observer.observe(host);
    const scroller = scrollFrame(host).at(-1);
    if (scroller) observer.observe(scroller);
    window.addEventListener("resize", measure);
    page.addEventListener("focusin", onFocusIn);
    page.addEventListener("focusout", onFocusOut);
    measure();
  };

  return {start, stop};
}

/** `text` with what `%{record}` stands for, as the parts around it. */
const around = (text, name) => {
  const [before, ...after] = text.split("%{record}");
  return after.length === 0 ? {before: `${before} `, name, after: ""} : {before, name, after: after.join(name)};
};

export function definePinnedActsElement({A2uiLitElement, A2uiController, apis, tag, bars, lit, styles, str, acts}) {
  if (customElements.get(tag)) return;
  const {html, css, nothing} = lit;
  const {isDanger, renderActionButton, renderRefusable, buttonLinkClass, renderKey, send, settled, prompt} = acts;

  class AshAdminPinnedActs extends A2uiLitElement {
    static styles = [
      styles.shared,
      styles.buttons,
      styles.refusals,
      styles.prompt,
      css`
        :host {
          display: block;
          z-index: 30;
          margin-block-start: var(--am-space-l);
        }
        @media not print {
          :host([data-pinned]) {
            position: sticky;
            inset-block-end: 0;
          }
        }
        .bar {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: var(--am-space-s) var(--am-space-l);
          padding: var(--am-space-s) var(--am-space-m);
          border-block-start: var(--ash-admin-pinned-edge, var(--am-border-width)) solid var(--ash-admin-pinned-edge-color, var(--am-border));
          background: var(--ash-admin-pinned-ground, var(--am-surface, #fff));
          color: var(--ash-admin-pinned-ink, var(--am-text));
        }
        .on {
          flex: 1 1 12rem;
          margin: 0;
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .on bdi {
          font-weight: var(--am-font-weight-semibold);
        }
        .acts {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: var(--am-space-s);
          min-width: 0;
        }
        /* A long label wraps inside the bar instead of leaving it. */
        .bar .am-btn {
          max-width: 100%;
          white-space: normal;
          overflow-wrap: anywhere;
        }
      `,
    ];

    createController() {
      return new A2uiController(this, apis.pinnedActs);
    }

    constructor() {
      super();
      this.place = createPlace(this, bars);
      this._amBusyAction = null;
    }

    connectedCallback() {
      super.connectedCallback();
      keyHolders.add(this);
    }

    updated(changed) {
      super.updated?.(changed);
      this.place.start();
      prompt.focus(this);
    }

    get surface() {
      return this.context?.dataContext?.surface;
    }

    disconnectedCallback() {
      super.disconnectedCallback();
      keyHolders.remove(this);
      this.place.stop();
      settled(this);
    }

    /**
     * What the bar says and offers: `words`, as {before, name, after} where it names the record and as {before} where
     * it does not, its `state` (`chosen`, `unnamed`, `none` or `unread`), and `actions`. Without a record that was read
     * for what is chosen there are no actions, so that none is run on another one.
     */
    barModel() {
      const props = this.controller?.props;
      if (!props) return null;
      const words = props.strings || {};
      const say = (state, text, actions = []) => ({state, label: str(words.name), words: text, actions});

      const chosen = str(props.chosen);
      if (chosen === "") return say("none", {before: str(words.none)});
      const record = props.record && typeof props.record === "object" ? props.record : null;
      if (!record || str(record.id) !== chosen) return say("unread", {before: str(words.unread)});

      // A value that the reader may not see has a word in its place, which is neither a name nor an address.
      const read = (key) => (record._masked?.[key] === undefined ? str(record[key]).trim() : "");

      const actions = (Array.isArray(props.actions) ? props.actions : [])
        .filter((act) => act && typeof act === "object")
        .map((act) => ({
          name: str(act.name),
          label: str(act.label),
          variant: act.variant || "secondary",
          danger: isDanger(act),
          title: act.title || null,
          href: act.href ? read(act.href) || null : null,
          entry: act.action || null,
          refusal: act.refusal,
          effects: act.effects,
          prompt: act.prompt,
          record,
          key: keyOf(act),
          offered: act.visible ? record[act.visible] === true : true,
          busy: this._amBusyAction === act.name,
        }))
        .filter((act) => act.offered && (act.entry || act.href));
      const name = read(props.label);
      if (name === "") return say("unnamed", {before: str(words.unnamed)}, actions);
      return say("chosen", around(str(actions.length > 0 ? words.on : words.idle), name), actions);
    }

    onAct(act) {
      if (this._amBusyAction || !this.context?.componentModel) return;
      send(this, act);
    }

    /** 3.78: what presses the act whose key is `letter`, or null. */
    pressFor(letter) {
      const act = (this.barModel()?.actions ?? []).find((each) => each.key === letter);
      return act ? () => press(this.renderRoot.querySelector(`[data-a2ui-key="${letter}"] :is(button, a)`)) : null;
    }

    onActionSettled() {
      this._amBusyAction = null;
      prompt.settle(this);
    }

    /** 3.91: the open prompt of an act, or nothing. */
    renderPrompt() {
      return prompt.render(this);
    }

    renderAct(act) {
      const primary = act.variant === "primary";
      const shortcut = shownKey(act) ?? undefined;
      const body = act.entry
        ? renderRefusable({refusal: act.refusal, record: act.record, id: act.name, onClick: () => this.onAct(act)}, (opts) =>
            renderActionButton({
              label: act.label,
              tone: primary ? "primary" : act.variant === "quiet" ? "quiet" : "default",
              destructive: act.danger,
              busy: act.busy,
              shortcut,
              showShortcut: true,
              ...opts,
            }),
          )
        : renderRefusable({refusal: act.refusal, record: act.record, id: act.name}, (opts) =>
            // 3.102: a link that leads to an action is refused as a button that runs it.
            opts.unavailable
              ? renderActionButton({
                  label: act.label,
                  tone: primary ? "primary" : act.variant === "quiet" ? "quiet" : "default",
                  destructive: act.danger,
                  shortcut,
                  showShortcut: true,
                  ...opts,
                })
              : html`<a class=${buttonLinkClass(primary, act.danger)} href=${act.href} aria-keyshortcuts=${shortcut?.toUpperCase() ?? nothing}>${act.label}${shortcut ? renderKey(shortcut) : nothing}</a>`,
          );
      return html`<span data-a2ui-action=${act.name} data-a2ui-key=${act.key ?? nothing} title=${act.title || nothing}>${body}</span>`;
    }

    render() {
      const model = this.barModel();
      if (!model) return nothing;
      const {before, name, after} = model.words;
      return html`<section class="bar" aria-label=${model.label || nothing} data-a2ui-pinned-acts data-state=${model.state}>
          <p class="on" aria-live="polite">${before}${name ? html`<bdi data-a2ui-acts-on>${name}</bdi>` : nothing}${after || nothing}</p>
          ${model.actions.length > 0 ? html`<div class="acts">${model.actions.map((act) => this.renderAct(act))}</div>` : nothing}
        </section>
        ${this.renderPrompt()}`;
    }
  }

  customElements.define(tag, AshAdminPinnedActs);
}
