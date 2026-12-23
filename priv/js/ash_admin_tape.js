/**
 * The admin catalog's `timeScrubber` element (catalog 3.52): a `:tape`
 * component's timeline. The reader moves along a window of time, or picks a
 * moment marked on it, and the page shows what it was then. The element
 * sends the `"tape"` action; the address (`?as_of=`) is the server's.
 *
 * The whole state is bound at `tape` (`/tape/<name>`, see `AshA2ui.Tape`).
 * A track is drawn only for a window with time in it. Everything else the
 * tape has to say is in `notices`, in words: nothing here is ever an empty
 * track.
 *
 * Moving is two steps, because every move rebuilds the page. Dragging shows
 * the moment under the handle and letting go sends it. With the keyboard the
 * handle moves and says the moment; Enter or the button sends it, Escape
 * puts the handle back. The state is held still meanwhile, so a window that
 * runs up to now does not move under the reader's hand. What is sent is the
 * instant that was shown, not a position.
 *
 * The right-hand end is the present only when `liveEnd` says so.
 */

import {BADGE_TONES} from "./ash_admin_tokens.js";

/** The steps between the two ends (`AshA2ui.Tape.steps/0`). */
export const TAPE_STEPS = 1000;

/** How many moments are listed before the reader asks for all of them. */
const LISTED = 12;

/** How long after a move a rebuilt page gives the focus back. */
const RETURN_MS = 15_000;

const DEFAULT_STRINGS = {
  live: "Live: now",
  asOf: "As of %{instant}",
  now: "Now",
  returnToNow: "Return to now",
  move: "Move through time",
  moments: "Moments",
  before: "before this window",
  after: "after this window",
  show: "Show this moment",
  preview: "Not shown yet: %{instant}",
  cancel: "Cancel",
  showAll: "Show all moments",
  unavailable: "This timeline could not be read.",
};

const ms = (value) => (typeof value === "string" && value !== "" ? Date.parse(value) : NaN);

const clamp = (value) => Math.min(Math.max(value, 0), TAPE_STEPS);

/** The position of an instant in the window, as `AshA2ui.Tape.position/3`. */
export function positionOf(at, {from, to}) {
  return clamp(Math.round(((ms(at) - ms(from)) * TAPE_STEPS) / Math.max(ms(to) - ms(from), 1)));
}

/**
 * The instant at a position, as `AshA2ui.Tape.instant/5`: `""` is now. An
 * instant that was given (an end, a moment within one step) is returned as
 * it was written, with its microseconds.
 */
export function instantAt(position, {from, to, liveEnd, marks = []}) {
  if (position >= TAPE_STEPS) return liveEnd ? "" : to;
  const span = ms(to) - ms(from);
  const at = ms(from) + Math.floor((span * clamp(position)) / TAPE_STEPS);
  const step = Math.max(span / TAPE_STEPS, 1);
  const near = marks
    .map((mark) => ({at: mark.at, distance: Math.abs(ms(mark.at) - at)}))
    .filter(({distance}) => distance <= step)
    .sort((a, b) => a.distance - b.distance)[0];
  if (near) return near.at;
  return position <= 0 ? from : new Date(at).toISOString();
}

/** The bound state with only what can be drawn left in it, or null. */
export function readTape(value) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const list = (entries) => (Array.isArray(entries) ? entries.filter((entry) => entry && typeof entry === "object") : []);
  const text = (entry) => (typeof entry === "string" ? entry.trim() : "");
  const {from, to} = value;
  return {
    from,
    to,
    track: value.status === "ok" && ms(from) < ms(to),
    asOf: Number.isNaN(ms(value.asOf)) ? "" : value.asOf,
    liveEnd: value.liveEnd === true,
    notices: list(value.notices).map((notice) => text(notice.text)).filter(Boolean),
    marks: list(value.marks)
      .filter((mark) => !Number.isNaN(ms(mark.at)) && text(mark.label) !== "")
      .map((mark) => ({
        at: mark.at,
        label: text(mark.label),
        description: text(mark.description),
        tone: BADGE_TONES.includes(mark.tone) ? mark.tone : "neutral",
      })),
  };
}

// Where the focus goes when the page that a move rebuilds draws its tape.
let returning = null;

export function defineTapeElement({
  A2uiLitElement,
  A2uiController,
  api,
  tag,
  lit,
  styles,
  renderActionButton,
  dispatchActionSpec,
  applyWeight,
  catalogId,
}) {
  if (!api || customElements.get(tag)) return;
  const {html, css, nothing} = lit;

  class AshAdminTimeScrubber extends A2uiLitElement {
    static properties = {
      _draft: {state: true},
      _all: {state: true},
    };

    static styles = [
      ...styles,
      css`
        :host {
          display: block;
          min-width: 0;
        }
        .tape {
          display: flex;
          flex-direction: column;
          gap: var(--am-space-s);
        }
        .row {
          display: flex;
          flex-wrap: wrap;
          align-items: center;
          gap: var(--am-space-2xs) var(--am-space-s);
        }
        .title {
          margin: 0;
          min-width: 0;
          font-weight: var(--am-font-weight-semibold);
          overflow-wrap: anywhere;
        }
        .shown {
          border-radius: min(var(--am-badge-radius), var(--am-radius-l));
          white-space: normal;
          overflow-wrap: anywhere;
        }
        label {
          font-size: var(--am-font-size-s);
          font-weight: var(--am-font-weight-medium);
        }
        .track {
          position: relative;
        }
        /* The handle is drawn here: the marks under it have to know how wide it is. */
        input {
          --handle: 1rem;
          appearance: none;
          display: block;
          width: 100%;
          height: 2.75rem;
          margin: 0;
          background: linear-gradient(var(--am-text-muted), var(--am-text-muted)) center / 100% 2px no-repeat;
          border-radius: var(--am-radius-s);
          cursor: ew-resize;
        }
        input::-webkit-slider-thumb {
          appearance: none;
          width: var(--handle);
          height: 1.75rem;
          border: 2px solid var(--am-surface);
          border-radius: var(--am-radius-s);
          background: var(--am-primary);
          box-shadow: 0 0 0 1px var(--am-primary);
        }
        input::-moz-range-thumb {
          box-sizing: border-box;
          width: var(--handle);
          height: 1.75rem;
          border: 2px solid var(--am-surface);
          border-radius: var(--am-radius-s);
          background: var(--am-primary);
          box-shadow: 0 0 0 1px var(--am-primary);
        }
        .marks {
          position: relative;
          height: 0.75rem;
          margin: -0.5rem 0.5rem 0;
        }
        .diamond {
          flex: none;
          width: 0.5rem;
          height: 0.5rem;
          transform: rotate(45deg);
          background: var(--tone, var(--am-text-muted));
        }
        .marks .diamond {
          position: absolute;
          margin-left: -0.25rem;
        }
        .ends {
          display: flex;
          justify-content: space-between;
          gap: var(--am-space-m);
          color: var(--am-text-muted);
          font-size: var(--am-font-size-s);
        }
        .ends span:last-child {
          text-align: end;
        }
        .draft {
          font-size: var(--am-font-size-s);
          overflow-wrap: anywhere;
        }
        .notices {
          margin: 0;
          padding: 0;
          list-style: none;
          font-size: var(--am-font-size-s);
        }
        .moments {
          display: flex;
          flex-wrap: wrap;
          gap: var(--am-space-2xs) var(--am-space-xs);
          margin: 0;
          padding: 0;
          list-style: none;
        }
        .moments li {
          min-width: 0;
          max-width: 100%;
        }
        .moments .am-btn {
          max-width: 100%;
          align-items: start;
          justify-content: start;
          text-align: start;
          white-space: normal;
          overflow-wrap: anywhere;
        }
        .moments .diamond {
          margin-top: 0.5em;
        }
        .moments [aria-current] .am-btn {
          border-color: var(--am-primary);
          box-shadow: inset 0 0 0 1px var(--am-primary);
        }
        .moment {
          min-width: 0;
        }
        .when {
          color: var(--am-text-muted);
          font-weight: var(--am-font-weight-regular, 400);
        }
        [data-tone="info"] {
          --tone: var(--am-primary);
        }
        [data-tone="accent"] {
          --tone: var(--am-accent, var(--am-primary));
        }
        [data-tone="success"] {
          --tone: var(--am-success);
        }
        [data-tone="warning"] {
          --tone: var(--am-warning);
        }
        [data-tone="danger"] {
          --tone: var(--am-error);
        }
        [data-tone="pending"] {
          --tone: var(--am-pending);
        }
        [data-tone="gray"] {
          --tone: var(--am-gray);
        }
        @media (forced-colors: active) {
          input::-webkit-slider-thumb {
            background: Highlight;
          }
          .diamond {
            background: CanvasText;
            forced-color-adjust: none;
          }
        }
      `,
    ];

    createController() {
      return new A2uiController(this, api);
    }

    get props() {
      return this.controller?.props;
    }

    // What is drawn: held still while the reader is choosing.
    state() {
      return this._draft?.state ?? readTape(this.props?.tape);
    }

    words() {
      const sent = this.props?.strings ?? {};
      const said = Object.entries(sent).filter(([, text]) => typeof text === "string" && text.trim() !== "");
      return {...DEFAULT_STRINGS, ...Object.fromEntries(said)};
    }

    updated() {
      super.updated();
      if (this.props) applyWeight(this, this.props);
      // The page shows another moment: what was being chosen is settled.
      const asOf = readTape(this.props?.tape)?.asOf;
      if (this._draft && asOf !== this._draft.state.asOf) this._draft = null;
      this.takeFocus();
    }

    key() {
      const context = this.context;
      return `${context?.dataContext?.surface?.id}/${context?.componentModel?.id}`;
    }

    // A move rebuilds the page, and the control that had the focus is gone
    // with it. The new one takes it, unless the reader went elsewhere.
    takeFocus() {
      if (!returning || returning.from === this || returning.key !== this.key()) return;
      const {control, until} = returning;
      const held = document.activeElement && document.activeElement !== document.body;
      if (Date.now() > until || held) {
        returning = null;
        return;
      }
      const moment = [...this.renderRoot.querySelectorAll("li[data-at]")].find((item) => item.dataset.at === control);
      const target = moment?.querySelector("button") ?? this.renderRoot.querySelector("input");
      if (!target) return;
      returning = null;
      target.focus();
    }

    // --- moving -----------------------------------------------------------

    // The moment in words: in the reader's own time, with the zone. Seconds
    // only where a step is shorter than a minute.
    say(at, state) {
      const date = new Date(ms(at));
      if (Number.isNaN(date.getTime())) return String(at);
      const seconds = state.track && (ms(state.to) - ms(state.from)) / TAPE_STEPS < 60_000;
      return new Intl.DateTimeFormat(undefined, {
        year: "numeric",
        month: "short",
        day: "numeric",
        hour: "numeric",
        minute: "2-digit",
        ...(seconds ? {second: "2-digit"} : {}),
        timeZoneName: "short",
      }).format(date);
    }

    // The moment, with the name of the mark that is there.
    name(at, state) {
      if (at === "") return this.words().now;
      const mark = state.marks.find((entry) => entry.at === at);
      return mark ? `${this.say(at, state)}, ${mark.label}` : this.say(at, state);
    }

    place(at, state, words) {
      if (!state.track) return "";
      if (ms(at) < ms(state.from)) return words.before;
      return ms(at) > ms(state.to) ? words.after : "";
    }

    // Where the moment the page shows is, and whether it is in the window.
    shown(state) {
      if (state.asOf === "" && state.liveEnd) return {position: TAPE_STEPS, within: true};
      const at = state.asOf || new Date().toISOString();
      return {position: positionOf(at, state), within: ms(at) >= ms(state.from) && ms(at) <= ms(state.to)};
    }

    move(position) {
      const state = this.state();
      const shown = this.shown(state);
      this._draft =
        shown.within && position === shown.position ? null : {position, at: instantAt(position, state), state};
    }

    send(at, control) {
      const event = this.props?.moveAction;
      this._pointer = false;
      if (at === this.state().asOf) {
        this._draft = null;
        return;
      }
      if (!event || typeof event.name !== "string" || !this.context?.componentModel) return;
      returning = {key: this.key(), from: this, control, until: Date.now() + RETURN_MS};
      dispatchActionSpec(this.context, {
        name: event.name,
        context: {...event.context, ...(at === "" ? {now: true} : {at})},
        catalogId,
      });
    }

    onKeydown(event) {
      this._pointer = false;
      if (event.key === "Enter" && this._draft) {
        event.preventDefault();
        this.send(this._draft.at);
      } else if (event.key === "Escape" && this._draft) {
        event.stopPropagation();
        this._draft = null;
      } else if (event.key === "Home" || event.key === "End") {
        // An input already at its end says nothing when the key is pressed,
        // and the moment shown may be beyond that end.
        this.move(event.key === "Home" ? 0 : TAPE_STEPS);
      }
    }

    // --- drawing ----------------------------------------------------------

    render() {
      const props = this.props;
      if (!props) return nothing;
      const words = this.words();
      const state = this.state();
      if (!state) {
        return html`<section class="tape" role="group" aria-label=${props.label ?? nothing}>
          ${this.renderTitle(props)}
          <p class="notices">${words.unavailable}</p>
        </section>`;
      }

      const notices = state.track || state.notices.length > 0 ? state.notices : [words.unavailable];
      const live = state.asOf === "";
      const shown = live ? words.live : words.asOf.replace("%{instant}", () => this.name(state.asOf, state));
      return html`<section class="tape" role="group" aria-label=${props.label ?? nothing}>
        <div class="row">
          ${this.renderTitle(props)}
          <span class="am-badge shown" role="status" data-tone=${live ? "success" : "warning"}>${shown}</span>
          ${live
            ? nothing
            : renderActionButton({label: words.returnToNow, size: "sm", onClick: () => this.send("")})}
        </div>
        ${state.track ? this.renderTrack(state, shown, words) : nothing}
        ${notices.length > 0
          ? html`<ul class="notices">
              ${notices.map((notice) => html`<li>${notice}</li>`)}
            </ul>`
          : nothing}
        ${this.renderMoments(state, words)}
      </section>`;
    }

    renderTitle(props) {
      return props.label ? html`<p class="title">${props.label}</p>` : nothing;
    }

    renderTrack(state, shown, words) {
      const draft = this._draft;
      const position = draft ? draft.position : this.shown(state).position;
      const chosen = draft && this.name(draft.at, state);
      const within = state.marks.filter((mark) => this.place(mark.at, state, words) === "");
      return html`<div>
          <label for="position">${words.move}</label>
          <div class="track">
            <input
              id="position"
              type="range"
              min="0"
              max=${TAPE_STEPS}
              step="1"
              .value=${String(position)}
              aria-valuetext=${chosen ?? shown}
              @keydown=${this.onKeydown}
              @pointerdown=${() => (this._pointer = true)}
              @pointerup=${() => setTimeout(() => (this._pointer = false))}
              @pointercancel=${() => (this._pointer = false)}
              @input=${(event) => this.move(Number(event.target.value))}
              @change=${() => this._pointer && this._draft && this.send(this._draft.at)}
            />
            <div class="marks" aria-hidden="true">
              ${within.map(
                (mark) =>
                  html`<span class="diamond" data-tone=${mark.tone} style=${`left:${positionOf(mark.at, state) / 10}%`}></span>`,
              )}
            </div>
          </div>
          <div class="ends">
            <span>${this.say(state.from, state)}</span>
            <span>${state.liveEnd ? words.now : this.say(state.to, state)}</span>
          </div>
        </div>
        ${draft
          ? html`<div class="row">
              <span class="draft">${words.preview.replace("%{instant}", () => chosen)}</span>
              ${renderActionButton({label: words.show, tone: "primary", size: "sm", onClick: () => this.send(draft.at)})}
              ${renderActionButton({label: words.cancel, tone: "quiet", size: "sm", onClick: () => this.cancel()})}
            </div>`
          : nothing}`;
    }

    cancel() {
      this._draft = null;
      this.renderRoot.querySelector("input")?.focus();
    }

    renderMoments(state, words) {
      const {marks} = state;
      if (marks.length === 0) return nothing;
      const listed = this._all ? marks : marks.slice(0, LISTED);
      return html`<ul class="moments" aria-label=${words.moments}>
          ${listed.map((mark) => this.renderMoment(mark, state, words))}
        </ul>
        ${listed.length < marks.length
          ? html`<div class="row">
              ${renderActionButton({
                label: `${words.showAll} (${marks.length})`,
                tone: "quiet",
                size: "sm",
                onClick: () => (this._all = true),
              })}
            </div>`
          : nothing}`;
    }

    renderMoment(mark, state, words) {
      const beyond = this.place(mark.at, state, words);
      const label = html`<span class="diamond" aria-hidden="true" data-tone=${mark.tone}></span>
        <span class="moment">
          ${mark.label}
          <span class="when"
            >· ${this.say(mark.at, state)}${beyond ? `, ${beyond}` : ""}${mark.description ? html`. ${mark.description}` : nothing}</span
          >
        </span>`;
      return html`<li data-at=${mark.at} aria-current=${mark.at === state.asOf ? "true" : nothing}>
        ${renderActionButton({label, size: "sm", onClick: () => this.send(mark.at, mark.at)})}
      </li>`;
    }
  }

  customElements.define(tag, AshAdminTimeScrubber);
}
