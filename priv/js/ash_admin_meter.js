/**
 * A value against its limit, as spent of a budget (3.67, `AshA2ui.Meter`). The value is drawn as ever,
 * and the meter under it: a bar, and words that go on from the value ("of 5,000").
 *
 * What it says is in its shape as well as in its words, and not in its colour alone:
 *
 *   within     a bar, filled as far as the value goes. 0 is an empty one
 *   over       a full bar, a line where it ends, and a part that is past it
 *   unlimited  a line that goes on, and no bar, which would be full or empty
 *   unknown    hatched. No other part of a meter is, since a hatch means that nobody knows
 *
 * Tokens: `--ash-admin-meter-ink` (the bar of a neutral one, and the words), `--ash-admin-meter-width`.
 * The other tones are the ones of a badge's icon.
 */

import {formatDisplayValue} from "./ash_admin_tokens.js";

const UNKNOWN = "Share of the limit: not known";
const TONES = ["neutral", "info", "success", "warning", "danger", "accent", "pending", "gray"];
const WORDS = {
  within: ["of {maximum}", "{value} of {maximum}"],
  over: ["over {maximum} by {over}", "{value}, over {maximum} by {over}"],
  unlimited: ["no limit", "{value}, no limit"],
};

const isText = (value) => typeof value === "string" && value.trim() !== "";
const isNumber = (value) => typeof value === "number" && Number.isFinite(value);

/** The state that the numbers come to, or null. */
function stateOf({value, maximum, state}) {
  if (!isNumber(value)) return null;
  if (state === "unlimited") return maximum === undefined || maximum === null ? "unlimited" : null;
  if (!isNumber(maximum) || maximum < 0) return null;
  return value > maximum ? "over" : "within";
}

/**
 * What to draw for what a record carries. One whose numbers do not come to its state is not known, under
 * that name and not under the one it came with.
 */
export function meterEntry(sent) {
  const entry = sent && typeof sent === "object" ? sent : {};
  const state = stateOf(entry);
  if (state === null || state !== entry.state) {
    return {state: "unknown", tone: "neutral", words: entry.state === "unknown" && isText(entry.words) ? entry.words : UNKNOWN};
  }
  const {value, maximum} = entry;
  const numbers = {value, maximum, over: isNumber(entry.over) && entry.over > 0 ? entry.over : value - maximum};
  // The number in the reader's locale, as the value beside it.
  const fill = (words) => words.replace(/\{(value|maximum|over)\}/g, (_all, name) => formatDisplayValue(numbers[name], "number"));
  const [words, text] = WORDS[state].map((own, index) => fill([entry.words, entry.text].map((said) => (isText(said) ? said : own))[index]));
  return {state, value, maximum, words, text, tone: TONES.includes(entry.tone) ? entry.tone : "neutral"};
}

/**
 * How wide the filled part is, or null: none for 0 alone, and all for the limit alone. Anything between them
 * leaves 3px at both ends, at any width of the bar.
 */
export function filled({value, maximum}) {
  if (value <= 0 || maximum === 0) return null;
  if (value >= maximum) return "100%";
  return `clamp(3px, ${(value / maximum) * 100}%, calc(100% - 3px))`;
}

export function valueMeter({html, css, nothing}) {
  const styles = css`
    .am-metered {
      display: inline-block;
      width: var(--ash-admin-mark-span, auto);
      max-width: 100%;
      vertical-align: middle;
    }
    .am-meter {
      --meter-ink: var(--ash-admin-meter-ink, var(--am-text-muted));
      --meter-tone: var(--meter-ink);
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: 0 var(--am-space-xs);
      margin-top: var(--am-space-2xs);
      color: var(--meter-ink);
      font-family: var(--am-font-label);
      font-size: max(0.75rem, 12px);
      line-height: 1.4;
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    /* The bars of a column are under each other, whatever the length of their words. */
    .align-end .am-meter {
      flex-direction: row-reverse;
    }
    .am-meter[data-tone="info"],
    .am-meter[data-tone="accent"] {
      --meter-tone: var(--am-primary);
    }
    .am-meter[data-tone="success"] {
      --meter-tone: var(--am-success);
    }
    .am-meter[data-tone="warning"] {
      --meter-tone: var(--am-warning);
    }
    .am-meter[data-tone="danger"] {
      --meter-tone: var(--am-error);
    }
    .am-meter[data-tone="pending"] {
      --meter-tone: var(--am-pending);
    }
    .am-meter[data-tone="gray"] {
      --meter-tone: var(--am-gray);
    }
    .am-meter-words {
      min-width: 0;
      font-weight: var(--ash-admin-gauge-weight, inherit);
      overflow-wrap: anywhere;
      font-variant-numeric: tabular-nums;
      text-transform: var(--ash-admin-gauge-transform, var(--ash-admin-mark-transform, none));
      letter-spacing: var(--ash-admin-gauge-tracking, var(--ash-admin-mark-tracking, normal));
    }
    .am-meter-drawing {
      box-sizing: border-box;
      flex: none;
      display: flex;
      align-items: center;
      width: var(--ash-admin-meter-width, 6rem);
      max-width: 100%;
      height: 0.625rem;
    }
    .am-meter-bar {
      box-sizing: border-box;
      flex: 1;
      height: 100%;
      border: 1px solid var(--meter-tone);
    }
    .am-meter-fill {
      display: block;
      height: 100%;
      background: var(--meter-tone);
    }
    /* Past its end: a line across the bar, higher than it, and what is beyond. */
    .am-meter-end {
      flex: none;
      width: 2px;
      height: calc(100% + 6px);
      margin-inline: 2px;
      background: var(--meter-tone);
    }
    .am-meter-past {
      flex: none;
      width: 22%;
      height: 100%;
      background: var(--meter-tone);
      clip-path: polygon(0 0, calc(100% - 0.375rem) 0, 100% 50%, calc(100% - 0.375rem) 100%, 0 100%);
    }
    .am-meter-on {
      flex: 1;
      height: 100%;
      background: var(--meter-tone);
      clip-path: polygon(
        0 calc(50% - 1px), calc(100% - 3px) calc(50% - 1px), calc(100% - 0.375rem) 1px, calc(100% - 0.25rem) 0, 100% 50%,
        calc(100% - 0.25rem) 100%, calc(100% - 0.375rem) calc(100% - 1px), calc(100% - 3px) calc(50% + 1px), 0 calc(50% + 1px)
      );
    }
    .am-meter-past:dir(rtl),
    .am-meter-on:dir(rtl) {
      transform: scaleX(-1);
    }
    /* These words are longer than any bar is wide. Beside it they take two lines before they go under it. */
    .am-meter[data-state="unknown"] .am-meter-words {
      flex: 1 1 7rem;
    }
    .am-meter[data-state="unknown"] .am-meter-drawing {
      border: 1px solid var(--meter-ink);
      background: repeating-linear-gradient(135deg, var(--meter-ink) 0 1px, transparent 1px 4px);
    }
    /* A dense row: one line, and the words are the name and the tooltip. */
    .am-metered[data-inline] {
      display: inline-flex;
      align-items: center;
      gap: var(--am-space-xs);
    }
    .am-metered[data-inline] .am-meter {
      flex: none;
      margin: 0;
      line-height: 1;
    }
    .am-metered[data-inline] .am-meter-drawing {
      width: min(3rem, var(--ash-admin-meter-width, 6rem));
    }
    @media (forced-colors: active) {
      :host .am-meter[data-state] {
        --meter-ink: CanvasText;
        --meter-tone: CanvasText;
        forced-color-adjust: none;
      }
    }
  `;

  const DRAWN = {
    within: (entry) => html`<span class="am-meter-bar">${filled(entry) ? html`<span class="am-meter-fill" style=${`width: ${filled(entry)}`}></span>` : nothing}</span>`,
    over: () =>
      html`<span class="am-meter-bar"><span class="am-meter-fill"></span></span><span class="am-meter-end"></span><span class="am-meter-past"></span>`,
    unlimited: () => html`<span class="am-meter-on"></span>`,
    unknown: () => nothing,
  };

  /** `content` with its meter, named `label`; `inline` is the form for a dense row. */
  const renderMeter = (entry, label, content, {inline = false} = {}) => {
    const limited = entry.state === "within" || entry.state === "over";
    const drawn = DRAWN[entry.state](entry);
    return html`<span class="am-metered" ?data-inline=${inline}
      >${content}<span class="sr-only"> </span
      ><span class="am-meter" data-state=${entry.state} data-tone=${entry.tone} title=${inline ? entry.words : nothing}
        >${limited
          ? html`<span
              class="am-meter-drawing"
              role="meter"
              aria-label=${label}
              aria-valuemin="0"
              aria-valuemax=${entry.maximum}
              aria-valuenow=${Math.min(entry.maximum, Math.max(0, entry.value))}
              aria-valuetext=${entry.text}
              >${drawn}</span
            >`
          : html`<span class="am-meter-drawing" aria-hidden="true">${drawn}</span>`}<span class=${inline ? "sr-only" : "am-meter-words"}>${entry.words}</span></span
      ></span
    >`;
  };

  return {styles, renderMeter};
}
