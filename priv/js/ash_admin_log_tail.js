/**
 * The admin catalog's `logTail` element (catalog 3.54): a `:log_tail`
 * component, the newest lines of a log and the ones written while the page
 * is open.
 *
 * The whole state is bound at `log` (`/log_tail/<name>`, see
 * `AshA2ui.LogTail`) and holds at most `limit` lines: an append replaces it,
 * and nothing is kept here beside it. A log that could not be read, that has
 * no lines, or that nothing is selected for says so in `notices`; a state this
 * file cannot read is said to be one. None of them is drawn as an empty box.
 *
 * FOLLOWING. While the end of the log is in view it stays in view. A reader who
 * scrolls up keeps their place, also when older lines go from the top, and a
 * button says how many lines came since and leads back to the end.
 *
 * SAYING IT. The lines are a `log` that is not live for assistive technology:
 * a busy log would never stop talking. A status beside it says how many lines
 * were added, at most once in `SAY_MS`.
 */

const DEFAULT_STRINGS = {
  unavailable: "This log could not be read.",
  newest: "Show the newest line",
  added: "New lines: %{count}",
};

const STATUSES = ["ok", "none", "empty", "failed"];

/** How often a screen reader is told of new lines, at most. */
export const SAY_MS = 10_000;

/** How near its end a log counts as scrolled to it, in pixels. */
const NEAR = 8;

const text = (value) => (typeof value === "string" ? value : "");
const list = (entries) =>
  Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object") : [];

/** The bound state with only what can be drawn left in it, or null. */
export function readLog(value, limit = Infinity) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  if (!STATUSES.includes(value.status)) return null;
  const lines = list(value.lines).filter((line) => typeof line.text === "string");
  return {
    status: value.status,
    live: value.live === true,
    readout: text(value.readout).trim(),
    notices: list(value.notices).map((notice) => text(notice.text).trim()).filter(Boolean),
    lines: lines.slice(-limit).map((line) => ({
      at: text(line.at),
      level: text(line.level),
      levelText: text(line.levelText),
      source: text(line.source),
      text: line.text,
    })),
  };
}

const same = (a, b) =>
  a.text === b.text && a.at === b.at && a.source === b.source && a.level === b.level && a.levelText === b.levelText;

/**
 * How the lines went from `before` to `after`: how many are gone from the
 * start and how many came at the end. Lines that have nothing in common are
 * all gone, and all new.
 */
export function alignLines(before, after) {
  for (let dropped = 0; dropped < before.length; dropped++) {
    const kept = before.length - dropped;
    if (kept > after.length) continue;
    let index = 0;
    while (index < kept && same(before[dropped + index], after[index])) index++;
    if (index === kept) return {dropped, added: after.length - kept};
  }
  return {dropped: before.length, added: after.length};
}

export function defineLogTailElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  applyWeight,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminLogTail extends A2uiLitElement {
    static properties = {
      _atEnd: {state: true},
      _unseen: {state: true},
      _said: {state: true},
    };

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
          container-type: inline-size;
        }
        .log {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-s);
          min-width: 0;
        }
        .head {
          display: flex;
          flex-wrap: wrap;
          align-items: baseline;
          justify-content: space-between;
          gap: var(--am-space-2xs) var(--am-space-m);
        }
        .title {
          margin: 0;
          min-width: 0;
          font-size: var(--am-font-size-l);
          font-weight: var(--am-font-weight-semibold);
          line-height: var(--am-line-height-tight);
          overflow-wrap: anywhere;
        }
        .readout {
          margin: 0;
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
        }
        .notices {
          margin: 0;
          padding: 0;
          list-style: none;
          font-size: var(--am-font-size-s);
          overflow-wrap: anywhere;
        }
        .log[data-status="failed"] .notices {
          padding: var(--am-space-s) var(--am-space-m);
          border-radius: var(--am-radius-s);
          background: var(--am-error-subtle);
        }
        .lines {
          max-height: var(--ash-admin-log-height, 24rem);
          overflow: auto;
          /* The place is kept below: not every browser does it, and one that
           * does must not do it twice. */
          overflow-anchor: none;
          border: var(--am-border-width) solid var(--am-border-strong);
          border-radius: var(--am-radius-s);
          background: var(--am-surface);
          font-family: var(--am-font-mono);
          font-size: var(--am-font-size-s);
          line-height: 1.5;
        }
        .lines:focus-visible {
          outline: 2px solid var(--am-primary);
          outline-offset: 2px;
        }
        ol {
          margin: 0;
          padding: var(--am-space-2xs) 0;
          list-style: none;
        }
        .line {
          display: grid;
          grid-template-columns: 10.5em 6em minmax(0, 1fr);
          gap: 0 var(--am-space-s);
          padding: 0 var(--am-space-s);
          border-inline-start: 3px solid transparent;
        }
        .line[data-level="warning"] {
          border-inline-start-color: var(--am-warning);
        }
        .line:is([data-level="error"], [data-level="critical"], [data-level="alert"], [data-level="emergency"]) {
          border-inline-start-color: var(--am-error);
          background: var(--am-error-subtle);
        }
        .at,
        .source {
          color: var(--am-text-muted);
        }
        .level {
          font-weight: var(--am-font-weight-medium);
          overflow-wrap: anywhere;
        }
        /* A line keeps its own breaks. What it does to the direction of text
         * ends with it. */
        .text {
          min-width: 0;
          white-space: pre-wrap;
          overflow-wrap: anywhere;
          unicode-bidi: isolate;
        }
        .foot {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: var(--am-space-2xs) var(--am-space-s);
          min-height: 2rem;
          font-size: var(--am-font-size-s);
        }
        @container (max-width: 34rem) {
          :host .line {
            grid-template-columns: auto minmax(0, 1fr);
            padding-block: var(--am-space-2xs);
          }
          :host .text {
            grid-column: 1 / -1;
          }
        }
      `,
    ];

    constructor() {
      super();
      this._atEnd = true;
      this._unseen = 0;
      this._said = "";
      this._added = 0;
      this._drawn = [];
    }

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    words() {
      const said = Object.entries(this.props?.strings ?? {}).filter(([, words]) => text(words).trim() !== "");
      return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
    }

    connectedCallback() {
      super.connectedCallback();
      // A log behind a tab has no height: it finds its end when it is shown.
      if (typeof ResizeObserver === "function") {
        this._resized ??= new ResizeObserver(() => this._atEnd && this.toEnd());
        this.updateComplete.then(() => this.observe());
      }
    }

    disconnectedCallback() {
      this._resized?.disconnect();
      this._observed = null;
      clearTimeout(this._saying);
      this._saying = undefined;
      super.disconnectedCallback();
    }

    observe() {
      const box = this.box();
      if (!box || box === this._observed || !this._resized) return;
      this._resized.disconnect();
      this._resized.observe(box);
      this._observed = box;
    }

    box() {
      return this.renderRoot?.querySelector?.(".lines") ?? null;
    }

    rows() {
      return this.renderRoot.querySelectorAll(".line");
    }

    isAtEnd(box) {
      return box.scrollHeight - box.scrollTop - box.clientHeight <= NEAR;
    }

    toEnd() {
      const box = this.box();
      if (box) box.scrollTop = box.scrollHeight;
    }

    // Where the reader is, measured just before the lines change: the scroll
    // event of a reader who has just moved may not have come yet.
    willUpdate(changed) {
      super.willUpdate?.(changed);
      const props = this.props;
      if (!props) return;
      if (this._opened === undefined) {
        this._opened = true;
        this._atEnd = props.follow !== false;
      }
      this._state = readLog(props.log, Number.isInteger(props.limit) ? props.limit : undefined);
      const lines = this._state?.lines ?? [];
      const box = this.box();
      this._place = null;
      if (!box) return;
      const {dropped, added} = alignLines(this._drawn, lines);
      if (this._drawn.length > 0 && added > 0) this.say(added);
      if (this._atEnd && !this.isAtEnd(box)) this._atEnd = false;
      if (this._atEnd) return;
      if (this._drawn.length > 0) this._unseen += added;
      const first = [...this.rows()].findIndex((row) => row.offsetTop + row.offsetHeight > box.scrollTop);
      if (first >= 0) {
        this._place = {index: Math.max(first - dropped, 0), by: box.scrollTop - this.rows()[first].offsetTop};
      }
    }

    updated(changed) {
      super.updated(changed);
      if (!this.props) return;
      applyWeight(this, this.props);
      this._drawn = this._state?.lines ?? [];
      this.observe();
      if (this._atEnd) {
        this.toEnd();
      } else if (this._place) {
        const row = this.rows()[this._place.index];
        if (row) this.box().scrollTop = row.offsetTop + this._place.by;
      }
      this._place = null;
    }

    // How many lines came, in one sentence for all of them.
    say(added) {
      this._added += added;
      this._saying ??= setTimeout(() => {
        this._saying = undefined;
        this._said = this.counted(this._added);
        this._added = 0;
      }, SAY_MS);
    }

    counted(count) {
      return this.words().added.replace("%{count}", String(count));
    }

    onScroll(event) {
      this._atEnd = this.isAtEnd(event.currentTarget);
      if (this._atEnd) this._unseen = 0;
    }

    newest() {
      this._atEnd = true;
      this._unseen = 0;
      this.toEnd();
      this.box()?.focus({preventScroll: true});
    }

    // --- drawing ----------------------------------------------------------

    render() {
      const props = this.props;
      if (!props) return nothing;
      const state = this._state;
      const words = this.words();
      const notices = state ? state.notices : [words.unavailable];
      const title = `${this.context?.componentModel?.id ?? "log"}_title`;
      return html`<section class="log" data-status=${state?.status ?? "failed"} aria-labelledby=${title}>
        <div class="head">
          <h2 class="title" id=${title}>${props.label}</h2>
          ${state?.readout ? html`<p class="readout">${state.readout}</p>` : nothing}
        </div>
        <div role="status">
          ${notices.length > 0
            ? html`<ul class="notices">
                ${notices.map((notice) => html`<li>${notice}</li>`)}
              </ul>`
            : nothing}
        </div>
        ${state && state.lines.length > 0 ? this.renderLines(state, words, title) : nothing}
        <span class="sr-only" role="status" data-said>${this._said}</span>
      </section>`;
    }

    renderLines(state, words, title) {
      return html`<div
          class="lines"
          role="log"
          aria-live="off"
          aria-labelledby=${title}
          tabindex="0"
          @scroll=${this.onScroll}
        >
          <ol>
            ${state.lines.map((line) => this.renderLine(line))}
          </ol>
        </div>
        <div class="foot">
          ${this._atEnd
            ? nothing
            : html`${renderActionButton({label: words.newest, size: "sm", onClick: () => this.newest()})}
              ${this._unseen > 0 ? html`<span class="unseen">${this.counted(this._unseen)}</span>` : nothing}`}
        </div>`;
    }

    renderLine(line) {
      const date = new Date(line.at || NaN);
      const at = Number.isNaN(date.getTime())
        ? line.at
        : html`<time datetime=${line.at} title=${FULL.format(date)}>${SHORT.format(date)}</time>`;
      // No white space around the text: the line's own is drawn.
      return html`<li class="line" data-level=${line.level || nothing}>
        <span class="at">${at}</span>
        <span class="level">${line.levelText}</span>
        <span class="text">${line.source ? html`<span class="source">${line.source}</span> ` : nothing}${line.text}</span>
      </li>`;
    }
  }

  customElements.define(tag, AshAdminLogTail);
}

// A moment in the reader's own time.
const SHORT = new Intl.DateTimeFormat(undefined, {
  month: "short",
  day: "numeric",
  hour: "2-digit",
  minute: "2-digit",
  second: "2-digit",
  hour12: false,
});
const FULL = new Intl.DateTimeFormat(undefined, {dateStyle: "medium", timeStyle: "long"});
