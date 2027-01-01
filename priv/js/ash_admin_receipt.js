/**
 * The admin catalog's `receiptDrawer` element (catalog 3.53): a `:receipt`
 * component, where one value came from, step by step; and the button that
 * opens it from beside the value (`createReceiptButton`).
 *
 * The whole state is bound at `receipt` (`/receipt/<name>`, see
 * `AshA2ui.Receipt`), all of it in words. The server decides what is known.
 * This file does not draw more than it says: a step whose mark it does not
 * know, or which has a gap, is drawn as unknown, and a state it cannot read
 * is said to be one.
 *
 * `presentation` says where it is. A `pane` sits in a column of the page's
 * layout and is always there. Where that column is behind a tab, the element
 * asks the split view to show it (`REVEAL_EVENT`). A `drawer` opens over the
 * page while a value is chosen. Either way closing it sends `closeAction` and
 * gives the focus back to the button that opened it.
 *
 * HOW A MARK IS DRAWN is in this file only, in `markStyles` and `renderMark`:
 * a solid line for admitted, a dashed line for proposed, hatching for unknown,
 * a double line for conflicting (3.71), and always the word. Hatching means unknown and nothing else, and words
 * never lie on it: they are on a solid chip.
 */

import {valueClaims} from "./ash_admin_claims.js";

/** Asks the split view around the element to show, or leave, its column. */
export const REVEAL_EVENT = "a2ui:reveal-column";

const DEFAULT_STRINGS = {
  steps: "Steps",
  unavailable: "This receipt could not be read.",
  unknown: "Unknown",
};

const KNOWN = ["admitted", "proposed", "conflicting"];
const STATUSES = ["none", "complete", "incomplete", "failed"];

const text = (value) => (typeof value === "string" ? value.trim() : "");
const list = (entries) =>
  Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object") : [];

/** The bound state with only what can be drawn left in it, or null. */
export function readReceipt(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  if (!STATUSES.includes(value.status)) return null;
  return {
    status: value.status,
    address: typeof value.address === "string" ? value.address : "",
    subject: text(value.subject),
    cut: text(value.cut),
    notices: list(value.notices).map((notice) => text(notice.text)).filter(Boolean),
    steps: list(value.steps).map((step) => ({
      title: text(step.title),
      mark: KNOWN.includes(step.mark) && text(step.gap) === "" ? step.mark : "unknown",
      rows: list(step.rows)
        .map((row) => ({
          kind: row.kind,
          label: text(row.label),
          text: text(row.text),
          state: row.state,
          at: text(row.at),
          ...(row.kind === "claim" ? {value: text(row.value), when: text(row.when)} : {}),
          ...(row.kind === "fact" && text(row.href) !== "" ? {href: text(row.href)} : {}),
        }))
        .filter((row) => row.text !== ""),
    })),
  };
}

/** The address a value's receipt button opens, or "" for no button. */
export function receiptAddress(entry, address) {
  if (!entry || typeof entry !== "object" || typeof entry.action !== "string") return "";
  return text(address) === "" ? "" : address;
}

/**
 * The button beside a value that has a receipt: a small outline of one, with
 * its name for a screen reader and as a tooltip. It is never disabled while
 * the receipt is read: it has the focus, and gets it back.
 */
export function createReceiptButton({html, renderActionButton}) {
  return (entry, onClick) => {
    const name = text(entry.label);
    return renderActionButton({
      tone: "quiet",
      size: "sm",
      label: html`<span class="am-receipt" title=${name}
        ><svg
          viewBox="0 0 20 20"
          width="16"
          height="16"
          fill="none"
          stroke="currentColor"
          stroke-width="1.5"
          stroke-linecap="round"
          stroke-linejoin="round"
          style="display: block"
          aria-hidden="true"
        >
          <path d="M4.5 2.5h11v15l-2.75-1.75L10 17.5l-2.75-1.75L4.5 17.5zM7.5 6.5h5M7.5 10h5"></path></svg
        ><span class="sr-only">${name}</span></span
      >`,
      onClick: (event) => {
        event?.stopPropagation?.();
        onClick();
      },
    });
  };
}

// What has the focus, through the shadow roots it is in.
function focused() {
  let active = document.activeElement;
  while (active?.shadowRoot?.activeElement) active = active.shadowRoot.activeElement;
  return active && active !== document.body ? active : null;
}

export function defineReceiptElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  adminActionSpec,
  dispatchActionSpec,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  // 3.71: the claims of a step, as beside a field.
  const {styles: claimStyles, renderClaims} = valueClaims({html, css, nothing});

  const markStyles = css`
    .step {
      --line: var(--am-text-muted);
      --hatch: repeating-linear-gradient(135deg, var(--line) 0 1.5px, transparent 1.5px 6px);
      position: relative;
      padding-inline-start: 1.25rem;
    }
    .step::before {
      content: "";
      position: absolute;
      inset-block: 0;
      inset-inline-start: 0;
      width: 0;
      border-inline-start: 2px solid var(--line);
    }
    .step[data-mark="proposed"]::before {
      border-inline-start-style: dashed;
    }
    .step[data-mark="conflicting"]::before {
      border-inline-start: 6px double var(--line);
    }
    .step[data-mark="unknown"]::before {
      width: 0.625rem;
      border: 1px solid var(--line);
      background: var(--hatch);
    }
    .mark {
      display: inline-flex;
      align-self: start;
      border: 1.5px solid var(--line);
      border-radius: var(--am-radius-s);
      font-size: var(--am-font-size-xs);
      font-weight: var(--am-font-weight-medium);
    }
    .mark span {
      padding: 0 var(--am-space-xs);
      border-radius: inherit;
      background: var(--am-surface);
      color: var(--am-text);
    }
    .mark[data-mark="proposed"] {
      border-style: dashed;
    }
    .mark[data-mark="conflicting"] {
      border: 4.5px double var(--line);
    }
    .mark[data-mark="unknown"] {
      padding: 0 0.5rem;
      background: var(--hatch);
    }
    .mark[data-mark="unknown"] span {
      border-radius: 0;
    }
    /* Twice the class: a renderer that scopes these rules by the element's
     * name leaves the ones in a media query as they are. */
    @media (forced-colors: active) {
      .step.step {
        --line: CanvasText;
      }
    }
  `;

  const renderMark = (mark, words) => html`<span class="mark" data-mark=${mark}><span>${words}</span></span>`;

  class AshAdminReceiptDrawer extends A2uiLitElement {
    static properties = {
      _dismissed: {state: true},
    };

    static styles = [
      ...styles,
      markStyles,
      claimStyles,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        .receipt {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-m);
          min-width: 0;
          overflow-wrap: anywhere;
        }
        .head {
          display: flex;
          align-items: start;
          justify-content: space-between;
          gap: var(--am-space-s);
        }
        .title {
          margin: 0;
          min-width: 0;
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
        }
        .subject {
          margin: var(--am-space-2xs) 0 0;
          color: var(--am-text-muted);
        }
        .notices {
          margin: 0;
          padding: 0;
          list-style: none;
        }
        .receipt[data-status="incomplete"] .notices,
        .receipt[data-status="failed"] .notices {
          padding: var(--am-space-s) var(--am-space-m);
          border-radius: var(--am-radius-s);
          background: var(--am-warning-subtle);
        }
        .receipt[data-status="failed"] .notices {
          background: var(--am-error-subtle);
        }
        .steps {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-l);
          margin: 0;
          padding: 0;
          list-style: none;
        }
        .step {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-2xs);
          min-width: 0;
        }
        .relation,
        dt {
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
        }
        .what {
          font-weight: var(--am-font-weight-semibold);
        }
        .value[data-state]:not([data-state="value"]) {
          color: var(--am-text-muted);
          font-style: italic;
        }
        dl {
          display: grid;
          grid-template-columns: minmax(5rem, auto) minmax(0, 1fr);
          gap: var(--am-space-2xs) var(--am-space-s);
          margin: 0;
          font-size: var(--am-font-size-s);
        }
        dd {
          margin: 0;
        }
        .cut {
          margin: 0;
          padding-top: var(--am-space-m);
          border-top: var(--am-border-width) solid var(--am-border-strong);
        }
        dialog {
          position: fixed;
          inset: 0 0 0 auto;
          width: min(30rem, 100vw);
          max-width: none;
          height: 100dvh;
          max-height: none;
          margin: 0;
          padding: var(--am-space-l);
          border: 0;
          border-inline-start: var(--am-border-width) solid var(--am-border-strong);
          background: var(--am-surface);
          color: var(--am-text);
          overflow-y: auto;
        }
        dialog::backdrop {
          background: rgb(0 0 0 / 0.4);
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    words() {
      const said = Object.entries(this.props?.strings ?? {}).filter(([, words]) => text(words) !== "");
      return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
    }

    titleId() {
      return `${this.context?.componentModel?.id ?? "receipt"}_title`;
    }

    pane() {
      return this.props?.presentation === "pane";
    }

    // A drawer that was closed stays closed until the receipt is read again.
    open(state) {
      return state?.status !== "none" && this._dismissed !== this.props?.receipt;
    }

    updated() {
      super.updated();
      if (!this.props) return;
      applyWeight(this, this.props);
      if (this.pane()) this.followPane();
      else this.followDrawer();
    }

    followDrawer() {
      const dialog = this.renderRoot.querySelector("dialog");
      if (dialog && !dialog.open) {
        this._opener = focused();
        dialog.showModal();
      } else if (!dialog && this._opener) {
        this.giveBack();
      }
    }

    // A pane behind a tab comes forward when a value is chosen, and goes back
    // when none is. One that a page is opened with stays where it is.
    followPane() {
      const address = readReceipt(this.props.receipt)?.address ?? "";
      const was = this._address;
      this._address = address;
      if (was === undefined || was === address) return;
      if (address !== "") {
        if (was === "") this._opener = focused();
        this.reveal(true);
      } else if (!this.reveal(false) && this._closing) {
        this.giveBack();
      }
      if (address === "") this._closing = false;
    }

    // Whether a split view has moved to or from this element's column. It
    // then has the focus to place.
    reveal(shown) {
      const detail = {shown, focus: shown ? null : this._opener};
      return !this.dispatchEvent(
        new CustomEvent(REVEAL_EVENT, {bubbles: true, composed: true, cancelable: true, detail}),
      );
    }

    giveBack() {
      const opener = this._opener;
      this._opener = null;
      if (opener?.isConnected) opener.focus();
    }

    close() {
      const spec = adminActionSpec(this.props?.closeAction);
      this._closing = true;
      if (!this.pane()) this._dismissed = this.props?.receipt;
      if (spec && this.context?.componentModel) dispatchActionSpec(this.context, spec);
    }

    // --- drawing ----------------------------------------------------------

    render() {
      const props = this.props;
      if (!props) return nothing;
      const state = readReceipt(props.receipt);
      if (this.pane()) {
        return html`<section class="receipt" data-status=${state?.status ?? "failed"} aria-labelledby=${this.titleId()}>
          ${this.renderBody(state, props)}
        </section>`;
      }
      if (!this.open(state)) return nothing;
      return html`<dialog
        aria-labelledby=${this.titleId()}
        @cancel=${(event) => {
          event.preventDefault();
          this.close();
        }}
        @click=${(event) => event.target === event.currentTarget && this.outside(event) && this.close()}
      >
        <div class="receipt" data-status=${state?.status ?? "failed"}>${this.renderBody(state, props)}</div>
      </dialog>`;
    }

    // The dialog's own padding is part of the dialog.
    outside(event) {
      const {left, right, top, bottom} = event.currentTarget.getBoundingClientRect();
      return event.clientX < left || event.clientX > right || event.clientY < top || event.clientY > bottom;
    }

    renderBody(state, props) {
      const words = this.words();
      const notices = state ? state.notices : [words.unavailable];
      return html`<div class="head">
          <div role="status">
            <h2 class="title" id=${this.titleId()}>${props.label}</h2>
            ${state?.subject ? html`<p class="subject">${state.subject}</p>` : nothing}
          </div>
          ${state?.status === "none"
            ? nothing
            : renderActionButton({label: text(props.closeAction?.label) || "Close", size: "sm", onClick: () => this.close()})}
        </div>
        ${notices.length > 0
          ? html`<ul class="notices">
              ${notices.map((notice) => html`<li>${notice}</li>`)}
            </ul>`
          : nothing}
        ${state && state.steps.length > 0
          ? html`<ol class="steps" aria-label=${words.steps}>
              ${state.steps.map((step) => this.renderStep(step, words))}
            </ol>`
          : nothing}
        ${state?.cut ? html`<p class="cut">${state.cut}</p>` : nothing}`;
    }

    renderStep(step, words) {
      const of = (kind) => step.rows.find((row) => row.kind === kind);
      const value = of("value");
      const gap = of("gap");
      const facts = step.rows.filter((row) => row.kind === "fact");
      const claims = step.rows.filter((row) => row.kind === "claim");
      const mark = step.mark === "unknown" ? words.unknown : of("mark")?.text || words.unknown;
      return html`<li class="step" data-mark=${step.mark}>
        ${of("relation") ? html`<span class="relation">${of("relation").text}</span>` : nothing}
        <span class="what">${step.title || words.unknown}</span>
        ${value ? html`<span class="value" data-state=${value.state || "none"}>${value.text}</span>` : nothing}
        ${claims.length > 0
          ? renderClaims({
              items: claims.filter((row) => row.value).map((row) => ({value: null, text: row.value, source: row.label, at: row.at, when: row.when})),
              notices: claims.filter((row) => !row.value).map((row) => row.text),
              name: value?.text,
            })
          : nothing}
        ${renderMark(step.mark, mark)} ${gap ? html`<span class="gap">${gap.text}</span>` : nothing}
        ${facts.length > 0
          ? html`<dl>
              ${facts.map((fact) => html`<dt>${fact.label}</dt><dd>${this.renderFact(fact)}</dd>`)}
            </dl>`
          : nothing}
      </li>`;
    }

    // A moment is read in the reader's own time, with the zone. A fact the
    // source links (3.108) is its words as a live link to that page.
    renderFact(fact) {
      const date = new Date(fact.at || NaN);
      if (Number.isNaN(date.getTime())) {
        if (fact.href) return html`<a class="am-link" href=${fact.href} data-a2ui-live="navigate">${fact.text}</a>`;
        return fact.text;
      }
      const said = new Intl.DateTimeFormat(undefined, {dateStyle: "medium", timeStyle: "long"}).format(date);
      return html`<time datetime=${fact.at}>${said}</time>`;
    }
  }

  customElements.define(tag, AshAdminReceiptDrawer);
}
