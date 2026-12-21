/**
 * The mark of a value (catalog 3.62, `AshA2ui.Mark`): whether what is shown is a fact, a
 * suggestion or not known. fieldDisplay and dataGrid draw it round the value. Where evidence
 * decided the mark (3.63, `AshA2ui.Evidence`), its state has the sign and the words.
 *
 * Each mark has an outline or a pattern of its own, in one ink, so they differ without
 * colour, in forced colours and on paper. A theme sets the ink, the ground, the width of the
 * line, the size of the sign, how the words are set and how wide the box is, and no more: a
 * mark's shape is what it means.
 *
 * Beside its mark a value may have how far it was tested and how far its sources disagree (3.64,
 * `AshA2ui.Gauge`): five ticks, and a bar split in the middle, whose two arms grow. They are no marks, and have
 * a line of their own under the value.
 *
 * A value that is a yes or a no has a sign of its own (3.68): a tick or a cross, in the place of
 * the word. It says what the value is, and a mark how it is known, so the two go together. Outside a
 * matrix (3.76, `AshA2ui.Sign`) the word is beside it, or the value that tells of the yes or the no,
 * or the host's own word for the mark, where that says which of the two it is.
 *
 * The mark of a row's title may be beside it (3.81): the sign in its outline, with its word as its name and tooltip.
 *
 * Hatching means unknown and nothing else. Two lines (3.70) mean that the sources disagree: something is known, and
 * it is not settled. A mark is flat and square, and has no hover and
 * no pointer, so that it is never taken for a button.
 *
 * Tokens: `--ash-admin-mark-ink`, `--ash-admin-mark-ground`, `--ash-admin-mark-width`, and for
 * each state of evidence `--ash-admin-evidence-<state>-ink` and `-ground` (observed has no
 * ground). A state's colours are those of every mark until a theme sets them. Assurance and
 * disagreement: `--ash-admin-assurance-ink` and `--ash-admin-disagreement-ink`. 3.66:
 * `--ash-admin-mark-transform`, `-tracking`, `-glyph-size` and `-span` (`auto`, as wide as the
 * value, or `100%`, as wide as its place), and for the words of the two measures
 * `--ash-admin-gauge-transform` and `-tracking`, which are the mark's until a theme sets them. 3.69:
 * `--ash-admin-mark-padding-block`, `-padding-inline` and `-gap`, `--ash-admin-gauge-height` and `-weight`,
 * `--ash-admin-assurance-width` and `--ash-admin-disagreement-width`. 3.76: `--ash-admin-mark-no-ink` and
 * `--ash-admin-mark-no-ground`, the mark's until a theme sets them, for a mark round a value that is a no. 3.80:
 * `--ash-admin-mark-<mark>-ink` and `-ground`, for one mark, where its evidence has no colour of its own.
 */

/** Every mark and its English word, for a payload that brings none. */
const WORDS = {
  proposed: "Proposed",
  observed: "Observed",
  admitted: "Admitted",
  authorized: "Authorized",
  unknown: "Unknown",
  conflicting: "Conflicting",
  stale: "Stale",
};

/** Every state of evidence, the mark it decides and its English words. */
const EVIDENCE = {
  observed: {mark: "observed", label: "Observed"},
  inferred: {mark: "proposed", label: "Inferred"},
  submitted: {mark: "proposed", label: "Submitted"},
  accepted: {mark: "admitted", label: "Accepted as evidence"},
  established: {mark: "admitted", label: "Established fact"},
  unverified: {mark: "unknown", label: "Not verified"},
  conflicting: {mark: "conflicting", label: "Conflicting"},
  stale: {mark: "stale", label: "Stale"},
};

const isText = (value) => typeof value === "string" && value !== "";

/**
 * The mark to draw for what a record carries (`{mark, label, evidence?}`): anything that is not
 * one of the marks is unknown, under that name and not under the one it came with. So is evidence
 * that is not a state, or that decides another mark than the one it came with. `sign` is the yes or the
 * no that its words say (3.76). null, for nothing to draw, only where the record says that it has none (3.77).
 */
export function markEntry(value) {
  // 3.77: the record says that it has none. Nothing else is read as that.
  if (value?.mark === "none") return null;
  const unknown = {mark: "unknown", label: WORDS.unknown};
  if (!value || typeof value !== "object" || !isText(value.mark) || !Object.hasOwn(WORDS, value.mark)) return unknown;
  const {mark, label, evidence} = value;
  const sign = isText(label) && ANSWERS.includes(value.sign) ? {sign: value.sign} : {};
  if (evidence === undefined || evidence === null) return {mark, label: isText(label) ? label : WORDS[mark], ...sign};
  const state = isText(evidence) && Object.hasOwn(EVIDENCE, evidence) ? EVIDENCE[evidence] : null;
  return state?.mark === mark ? {mark, evidence, label: isText(label) ? label : state.label, ...sign} : unknown;
}

const ANSWERS = ["yes", "no"];

/**
 * What to draw for the sign of a value (3.76, `{sign, label, own}`), or null for nothing. What is neither a yes
 * nor a no, nor says that there is none, is not known, and is never drawn as a no.
 */
export function signEntry(value) {
  if (value?.sign === "none") return null;
  const own = value?.own === true;
  if (!ANSWERS.includes(value?.sign)) return {sign: "unknown", label: value?.sign === "unknown" && isText(value.label) ? value.label : "Not known", own: false};
  return {sign: value.sign, label: isText(value.label) ? value.label : {yes: "Yes", no: "No"}[value.sign], own};
}

/**
 * Whether the sign of a value is said by its mark already, so that it is not drawn again: the mark's words say the yes
 * or the no (3.76), or the mark says that the value is not known, and so would its sign. One question mark is enough.
 */
export function signSaidByMark(mark, sign) {
  return Boolean(mark?.sign) || (mark?.mark === "unknown" && sign?.sign === "unknown");
}

/** What a value can have beside its mark: its range, and its English words. */
const GAUGES = {
  assurance: {
    known: (value) => Number.isInteger(value) && value >= 0 && value <= 5,
    label: (value) => `Assurance: ${value} of 5`,
    unknown: "Assurance: not known",
  },
  disagreement: {
    known: (value) => typeof value === "number" && value >= 0 && value <= 1,
    label: (value) => `Disagreement: ${value > 0 && value < 1 ? Math.min(99, Math.max(1, Math.round(value * 100))) : value * 100}%`,
    unknown: "Disagreement: not known",
  },
};

/** The kinds of them, in the order they are drawn. */
export const GAUGE_KINDS = Object.keys(GAUGES);

/**
 * What to draw for `{value, label}`: a number out of its range is not known, under that name and
 * not under the one it came with. `value` is then null, and never 0.
 */
export function gaugeEntry(kind, sent) {
  const {known, label, unknown} = GAUGES[kind];
  const value = sent?.value;
  if (value === null && isText(sent.label)) return {value, label: sent.label};
  if (!known(value)) return {value: null, label: unknown};
  return {value, label: isText(sent.label) ? sent.label : label(value)};
}

export function valueMarks({html, css, nothing}) {
  // Drawn, not written: most faces have no sign for these, and the one that stands in for
  // it has another size on every machine. Admitted and authorized are told by their outline.
  const GLYPHS = {
    proposed: "M3 13l.7-2.9 7-7 2.2 2.2-7 7Z",
    observed: "M2.4 8a5.6 5.6 0 1 0 11.2 0 5.6 5.6 0 1 0-11.2 0M6 8a2 2 0 1 0 4 0 2 2 0 1 0-4 0M7.2 8a.8.8 0 1 0 1.6 0 .8.8 0 1 0-1.6 0",
    inferred: "M8 2.2 13.8 8 8 13.8 2.2 8Z",
    submitted: "M5.4 4.2H14l-3.4 7.6H2Z",
    accepted: "M2.8 8.4 6.4 12 13.2 4.2",
    established: "M3 3h10v10H3Z",
    conflicting: "M2.6 5.8h10.8M2.6 10.2h10.8M10.6 2.6 5.4 13.4",
    unknown: "M5.2 5.9C5.2 4.2 6.4 3.1 8 3.1s2.8 1 2.8 2.5c0 1.9-2.7 2.1-2.7 4.3M8.1 12.6v.2",
    stale: "M2.4 8a5.6 5.6 0 1 0 11.2 0 5.6 5.6 0 1 0-11.2 0M8 4.6V8l2.6 1.6",
  };

  // The signs of a value, and of no mark.
  const SIGNS = {yes: "M2.8 8.4 6.4 12 13.2 4.2", no: "M3.8 3.8l8.4 8.4M12.2 3.8l-8.4 8.4"};

  const styles = css`
    .am-mark {
      --mark-ink: var(--answer-ink, var(--state-ink, var(--kind-ink, var(--ash-admin-mark-ink, var(--am-text-muted)))));
      --mark-ground: var(--answer-ground, var(--state-ground, var(--kind-ground, var(--ash-admin-mark-ground, var(--am-surface)))));
      --mark-width: var(--ash-admin-mark-width, 1.5px);
      --mark-edge: var(--mark-width);
      --mark-across: linear-gradient(var(--mark-ink), var(--mark-ink));
      /* Never more than a third of a side: two arms that met would close it. */
      --mark-arm: min(0.625rem, 30%);
      --mark-block: var(--ash-admin-mark-padding-block, var(--am-space-2xs));
      --mark-inline: var(--ash-admin-mark-padding-inline, var(--am-space-s));
      --mark-gap: var(--ash-admin-mark-gap, var(--am-space-2xs));
      box-sizing: border-box;
      display: inline-block;
      width: var(--ash-admin-mark-span, auto);
      max-width: 100%;
      padding: var(--mark-block) var(--mark-inline);
      border: var(--mark-width) solid var(--mark-ink);
      background-color: var(--mark-ground);
      background-repeat: no-repeat;
      background-origin: border-box;
      background-clip: border-box;
      color: var(--am-text);
      vertical-align: middle;
      overflow-wrap: anywhere;
      /* A browser leaves grounds out of a printed page unless told. */
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    .am-mark[data-mark="proposed"] {
      border-style: dashed;
    }
    .am-mark[data-mark="stale"] {
      border-style: dotted;
    }
    /* 3.70: two lines, each as thick as the one of the others, and as much paper between them. */
    .am-mark[data-mark="conflicting"] {
      --mark-edge: calc(3 * var(--mark-width));
      border: var(--mark-edge) double var(--mark-ink);
      /* The second line is in the room that the others have, so that the mark is as big as they are. */
      padding: max(1px, var(--mark-block) - 2 * var(--mark-width)) max(2px, var(--mark-inline) - 2 * var(--mark-width));
    }
    /* Corner brackets: seen, and not closed. It has no border at all, since
     * forced colours draw a transparent one, and that would be a box. */
    .am-mark[data-mark="observed"] {
      border: 0;
      padding: calc(var(--mark-block) + var(--mark-width)) calc(var(--mark-inline) + var(--mark-width));
      background-color: transparent;
      background-image: var(--mark-across), var(--mark-across), var(--mark-across), var(--mark-across),
        var(--mark-across), var(--mark-across), var(--mark-across), var(--mark-across);
      background-size:
        var(--mark-arm) var(--mark-width), var(--mark-width) var(--mark-arm),
        var(--mark-arm) var(--mark-width), var(--mark-width) var(--mark-arm),
        var(--mark-arm) var(--mark-width), var(--mark-width) var(--mark-arm),
        var(--mark-arm) var(--mark-width), var(--mark-width) var(--mark-arm);
      background-position: top left, top left, top right, top right, bottom left, bottom left, bottom right,
        bottom right;
    }
    /* The notch is a corner of solid ink. */
    .am-mark[data-mark="authorized"] {
      --mark-notch: 0.875rem;
      background-image: linear-gradient(to bottom left, var(--mark-ink) 50%, transparent calc(50% + 0.5px));
      background-size: var(--mark-notch) var(--mark-notch);
      background-position: top right;
    }
    .am-mark[data-mark="authorized"] .am-mark-name {
      padding-right: 0.625rem;
    }
    /* Hatching, with a strip of it that the words never cover. At its end a value is as far from the edge as in
     * any other mark, so that the figures of a column stay under each other. */
    .am-mark[data-mark="unknown"] {
      padding-left: 1.25rem;
      padding-right: max(0px, var(--mark-inline) - var(--am-space-xs));
      background-image: repeating-linear-gradient(135deg, var(--mark-ink) 0 1px, transparent 1px 6px);
    }
    /* As wide as its words, or the hatching of a mark that fills its place would be under it. */
    .am-mark-chip {
      display: block;
      width: fit-content;
      max-width: 100%;
    }
    .align-end .am-mark-chip {
      margin-inline-start: auto;
    }
    .am-mark[data-mark="unknown"] .am-mark-chip {
      padding: 0 var(--am-space-xs);
      background: var(--mark-ground);
    }
    .am-mark-name {
      display: inline-flex;
      vertical-align: top;
      align-items: center;
      gap: var(--mark-gap);
      color: var(--mark-ink);
      font-family: var(--am-font-label);
      font-size: max(0.75rem, 12px);
      font-weight: var(--am-font-weight-semibold);
      line-height: 1.4;
    }
    .am-mark-word {
      text-transform: var(--ash-admin-mark-transform, none);
      letter-spacing: var(--ash-admin-mark-tracking, normal);
    }
    .am-mark-glyph {
      flex: none;
      width: var(--ash-admin-mark-glyph-size, 0.875rem);
      height: var(--ash-admin-mark-glyph-size, 0.875rem);
      fill: none;
      stroke: currentColor;
      stroke-width: 1.6;
      stroke-linecap: round;
      stroke-linejoin: round;
    }
    .am-mark[data-evidence="established"] .am-mark-glyph {
      fill: currentColor;
    }
    /* 3.80: a theme may tint a mark. A state of evidence that has a colour of its own keeps that. */
    .am-mark[data-mark="proposed"] {
      --kind-ink: var(--ash-admin-mark-proposed-ink);
      --kind-ground: var(--ash-admin-mark-proposed-ground);
    }
    .am-mark[data-mark="observed"] {
      --kind-ink: var(--ash-admin-mark-observed-ink);
    }
    .am-mark[data-mark="admitted"] {
      --kind-ink: var(--ash-admin-mark-admitted-ink);
      --kind-ground: var(--ash-admin-mark-admitted-ground);
    }
    .am-mark[data-mark="authorized"] {
      --kind-ink: var(--ash-admin-mark-authorized-ink);
      --kind-ground: var(--ash-admin-mark-authorized-ground);
    }
    .am-mark[data-mark="unknown"] {
      --kind-ink: var(--ash-admin-mark-unknown-ink);
      --kind-ground: var(--ash-admin-mark-unknown-ground);
    }
    .am-mark[data-mark="conflicting"] {
      --kind-ink: var(--ash-admin-mark-conflicting-ink);
      --kind-ground: var(--ash-admin-mark-conflicting-ground);
    }
    .am-mark[data-mark="stale"] {
      --kind-ink: var(--ash-admin-mark-stale-ink);
      --kind-ground: var(--ash-admin-mark-stale-ground);
    }
    .am-mark[data-evidence="observed"] {
      --state-ink: var(--ash-admin-evidence-observed-ink);
    }
    .am-mark[data-evidence="inferred"] {
      --state-ink: var(--ash-admin-evidence-inferred-ink);
      --state-ground: var(--ash-admin-evidence-inferred-ground);
    }
    .am-mark[data-evidence="submitted"] {
      --state-ink: var(--ash-admin-evidence-submitted-ink);
      --state-ground: var(--ash-admin-evidence-submitted-ground);
    }
    .am-mark[data-evidence="accepted"] {
      --state-ink: var(--ash-admin-evidence-accepted-ink);
      --state-ground: var(--ash-admin-evidence-accepted-ground);
    }
    .am-mark[data-evidence="established"] {
      --state-ink: var(--ash-admin-evidence-established-ink);
      --state-ground: var(--ash-admin-evidence-established-ground);
    }
    .am-mark[data-evidence="unverified"] {
      --state-ink: var(--ash-admin-evidence-unverified-ink);
      --state-ground: var(--ash-admin-evidence-unverified-ground);
    }
    .am-mark[data-evidence="conflicting"] {
      --state-ink: var(--ash-admin-evidence-conflicting-ink);
      --state-ground: var(--ash-admin-evidence-conflicting-ground);
    }
    .am-mark[data-evidence="stale"] {
      --state-ink: var(--ash-admin-evidence-stale-ink);
      --state-ground: var(--ash-admin-evidence-stale-ground);
    }
    /* 3.76: a theme may set a no apart from a yes. Its outline goes on saying how it is known. */
    .am-mark[data-answer="no"] {
      --answer-ink: var(--ash-admin-mark-no-ink);
      --answer-ground: var(--ash-admin-mark-no-ground);
    }
    .am-mark-value {
      display: block;
      min-width: 0;
    }
    /* One line: the sign and the value. The word is the box's name and tooltip. */
    .am-mark[data-inline] {
      padding-block: 0;
      /* The line sits in the cell's padding, so that the row is not higher for it. */
      margin-block: calc(-1 * min(var(--mark-edge), var(--am-space-2xs)));
    }
    /* Round a badge, the two lines of one that contradicts would meet those of the next row. */
    .am-mark[data-inline]:not([data-beside])[data-mark="conflicting"]:has(.am-badge) {
      margin-block: calc(-1 * min(var(--mark-edge), var(--am-space-2xs) - 1px));
    }
    .am-mark[data-inline][data-mark="authorized"] {
      /* The line covers it on two sides. What is left is as big under any line. */
      --mark-notch: calc(0.5rem + 2 * var(--mark-width));
    }
    .am-mark[data-inline] .am-mark-name {
      padding-right: 0;
    }
    .am-mark[data-inline] .am-mark-chip {
      display: flex;
      align-items: center;
      gap: var(--mark-gap);
    }
    /* Where a row keeps to one line, a long value is cut at the edge and not drawn over it. */
    .am-mark[data-inline] .am-mark-value {
      overflow-x: clip;
      text-overflow: ellipsis;
    }
    /* 3.81: beside its value. It is read before it, and drawn after it. */
    .am-marked {
      display: inline-flex;
      flex-wrap: wrap;
      align-items: center;
      gap: var(--am-space-2xs) var(--am-space-xs);
      max-width: 100%;
      vertical-align: middle;
    }
    .am-marked-value {
      min-width: 0;
      overflow-wrap: anywhere;
    }
    .am-mark[data-beside] {
      flex: none;
      order: 1;
      width: auto;
      margin-block: 0;
      padding-block: 1px;
    }
    /* The hatching is on both sides of a sign that has no value after it. */
    .am-mark[data-beside][data-mark="unknown"] {
      padding-inline: var(--mark-inline);
    }
    .am-mark[data-beside][data-mark="authorized"] {
      padding-right: calc(var(--mark-notch) + 1px);
    }
    /* 3.68: the sign of a value, in the ink of its mark, and so never red: a no refuses nothing. */
    .am-sign {
      display: inline-flex;
      vertical-align: middle;
      color: var(--mark-ink, var(--am-text));
    }
    .am-sign[data-sign="no"] {
      color: var(--mark-ink, var(--ash-admin-mark-no-ink, var(--am-text)));
    }
    .am-sign .am-mark-glyph,
    .am-mark .am-sign .am-mark-glyph {
      fill: none;
      stroke-width: 2.2;
    }
    /* 3.76: a sign and what it is of, on one line while they fit. */
    .am-signed {
      display: inline-flex;
      align-items: baseline;
      vertical-align: top;
      gap: var(--ash-admin-mark-gap, var(--am-space-2xs));
      max-width: 100%;
      min-width: 0;
    }
    .am-signed > .am-sign {
      align-self: start;
      height: 1lh;
      align-items: center;
    }
    .am-signed > :last-child {
      min-width: 0;
      overflow-wrap: anywhere;
    }
    .am-signed > .am-sign-word {
      white-space: nowrap;
    }
    .am-mark[data-sign] .am-mark-chip {
      margin-inline: auto;
    }
    /* Its place is never wide, so it is hatched on both sides. */
    .am-mark[data-sign][data-mark="unknown"] {
      padding-inline: var(--mark-inline);
    }
    /* A sign is as high as its mark, and so is beside the notch and not under it. */
    .am-mark[data-sign][data-mark="authorized"] {
      padding-right: calc(var(--mark-notch) + 1px);
    }
    /* An edited value is a control inside its mark: it has no outline of its own there,
     * which would read as a second mark, and its words say that they can be pressed. */
    .am-mark .field-edit,
    .am-mark .field-edit:hover {
      border-color: transparent;
      text-decoration: underline 1px;
      text-underline-offset: 0.2em;
    }
    .am-mark .field-edit:hover {
      text-decoration-thickness: 2px;
    }
    .am-mark .field-edit:focus-visible {
      outline: 2px solid var(--am-focus);
      outline-offset: 2px;
    }
    /* A value and what is beside its mark: a line for each under it, and one line in a dense row. */
    .am-gauged {
      display: inline-block;
      width: var(--ash-admin-mark-span, auto);
      max-width: 100%;
      vertical-align: middle;
    }
    .am-gauge {
      --gauge-ink: var(--ash-admin-mark-ink, var(--am-text-muted));
      display: block;
      margin-top: var(--am-space-2xs);
      color: var(--gauge-ink);
      font-family: var(--am-font-label);
      font-size: max(0.75rem, 12px);
      line-height: 1.4;
      overflow-wrap: anywhere;
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    .am-gauge[data-kind="assurance"] {
      --gauge-width: var(--ash-admin-assurance-width, 3rem);
      --gauge-ink: var(--ash-admin-assurance-ink, var(--ash-admin-mark-ink, var(--am-text-muted)));
    }
    .am-gauge[data-kind="disagreement"] {
      --gauge-width: var(--ash-admin-disagreement-width, 3rem);
      --gauge-ink: var(--ash-admin-disagreement-ink, var(--ash-admin-mark-ink, var(--am-text-muted)));
    }
    /* 3.77: at the foot of a row, as wide as the row, so that one can be compared with the next. */
    .row-gauges {
      margin-top: var(--am-space-xs);
    }
    .row-gauges .am-gauged {
      display: block;
      width: auto;
    }
    .row-gauges .am-gauge[data-kind] {
      --gauge-width: 100%;
    }
    .row-gauges .am-gauge-drawing {
      margin-inline-end: 0;
    }
    .am-gauge-words {
      font-weight: var(--ash-admin-gauge-weight, inherit);
      text-transform: var(--ash-admin-gauge-transform, var(--ash-admin-mark-transform, none));
      letter-spacing: var(--ash-admin-gauge-tracking, var(--ash-admin-mark-tracking, normal));
    }
    .am-gauge-drawing {
      box-sizing: border-box;
      display: inline-flex;
      align-items: stretch;
      width: var(--gauge-width);
      max-width: 100%;
      height: var(--ash-admin-gauge-height, 0.625rem);
      margin-inline-end: var(--am-space-2xs);
      vertical-align: -0.0625rem;
    }
    .am-gauge[data-kind="assurance"] .am-gauge-drawing {
      gap: 2px;
    }
    .am-tick {
      box-sizing: border-box;
      flex: 1;
      border: 1px solid var(--gauge-ink);
    }
    .am-tick[data-on] {
      background: var(--gauge-ink);
    }
    /* The bar is split: an arm to each side of a gap, which is there when both are full, so that it is not taken
     * for one measure that is complete. */
    .am-gauge[data-kind="disagreement"] .am-gauge-drawing {
      gap: 4px;
    }
    .am-gauge .am-arm {
      box-sizing: border-box;
      display: flex;
      flex: 1;
      border: 1px solid var(--gauge-ink);
    }
    .am-gauge .am-arm:first-child {
      justify-content: flex-end;
    }
    .am-arm-reach {
      box-sizing: border-box;
      background: var(--gauge-ink);
    }
    .am-gauge[data-unknown] .am-gauge-drawing {
      border: 1px solid var(--gauge-ink);
      background: repeating-linear-gradient(135deg, var(--gauge-ink) 0 1px, transparent 1px 4px);
    }
    .am-gauged[data-inline] {
      display: inline-flex;
      align-items: center;
      gap: var(--am-space-xs);
    }
    .am-gauged[data-inline] > .am-mark {
      min-width: 0;
    }
    .am-gauged[data-inline] .am-gauge {
      flex: none;
      margin: 0;
      line-height: 1;
    }
    .am-gauged[data-inline] .am-gauge-drawing {
      width: 3rem;
      margin: 0;
    }
    /* Forced colours leave every gradient out, and three of the shapes are made of them. The
     * mark draws itself in the reader's own two colours, and what it holds is forced as ever. */
    @media (forced-colors: active) {
      :host .am-mark {
        --mark-ink: CanvasText;
        --mark-ground: Canvas;
        forced-color-adjust: none;
        color: CanvasText;
      }
      :host .am-mark-value {
        forced-color-adjust: auto;
      }
      /* With [data-kind], or a kind's own ink is the stronger rule. */
      :host .am-gauge[data-kind] {
        --gauge-ink: CanvasText;
        forced-color-adjust: none;
      }
    }
  `;

  /** The tooltip of a small mark is its words, and the value too where that is cut. */
  const tooltip = (label) => (event) => {
    const value = event.currentTarget.querySelector(".am-mark-value");
    const cut = value.scrollWidth > value.clientWidth;
    event.currentTarget.title = cut ? `${label}: ${value.textContent.trim().replace(/\s+/g, " ")}` : label;
  };

  const svg = (path) => html`<svg class="am-mark-glyph" viewBox="0 0 16 16" aria-hidden="true"><path d=${path}></path></svg>`;

  // Next to a cross the tick of accepted evidence would be read as the value, so among signs it has none. It is the one
  // solid mark without a sign there.
  const glyphOf = ({mark, evidence}, signed) => (signed && evidence === "accepted" ? undefined : (GLYPHS[evidence] ?? GLYPHS[mark]));

  /** A yes or a no as its sign. `words` are its name, and its tooltip where it has no mark, which has one of its own. */
  const renderSign = (sign, words, {marked = false} = {}) =>
    html`<span class="am-sign" data-sign=${sign} title=${marked ? nothing : words}>${svg(SIGNS[sign])}<span class="sr-only">${words}</span></span>`;

  /**
   * The small mark of a value that is a yes, a no or not known, `words`. The mark keeps its own sign beside the value's.
   * Where nothing is known it is all there is.
   */
  const renderSignedMark = (entry, sign, words) => {
    const glyph = glyphOf(entry, true);
    return html`<span class="am-mark" data-mark=${entry.mark} data-evidence=${entry.evidence ?? nothing} data-inline data-sign=${sign ?? "none"} data-answer=${sign ?? nothing} title=${`${entry.label}: ${words}`}
      ><span class="am-mark-chip"
        >${glyph ? html`<span class="am-mark-name">${svg(glyph)}</span>` : nothing}<span class="sr-only">${entry.label}: </span
        >${sign ? renderSign(sign, words, {marked: true}) : html`<span class="sr-only">${words}</span>`}</span
      ></span
    >`;
  };

  /**
   * 3.76: the sign of a value (`signEntry`) with its word, or with `content`, which tells of it. The word of one that
   * is said elsewhere, as by the words of its mark, is `said` already, and so is its sign.
   */
  const renderSigned = (entry, content, {said = false} = {}) => {
    if (!entry || (said && !entry.own)) return content;
    const {sign, label, own} = entry;
    const drawn = said ? nothing : html`<span class="am-sign" data-sign=${sign}>${svg(SIGNS[sign] ?? GLYPHS.unknown)}</span>`;
    return html`<span class="am-signed" title=${own ? nothing : label}
      >${drawn}${own ? html`<span class="am-sign-word">${label}</span>` : html`<span class="sr-only">${label}: </span><span>${content}</span>`}</span
    >`;
  };

  /** `content` with its mark round it; `inline` is the form for a dense row, `signed` the one among signs of values,
   * and `answer` the yes or the no that the value is or tells of. */
  const renderMark = (entry, content, {inline = false, signed = false, answer} = {}) => {
    const glyph = glyphOf(entry, signed || Boolean(entry.sign));
    return html`<span class="am-mark" data-mark=${entry.mark} data-evidence=${entry.evidence ?? nothing} data-answer=${ANSWERS.includes(answer) ? answer : nothing} ?data-inline=${inline} title=${inline ? entry.label : nothing}
      @pointerenter=${inline ? tooltip(entry.label) : nothing}
      ><span class="am-mark-chip"
        ><span class="am-mark-name"
          >${glyph
            ? svg(glyph)
            : nothing}${entry.sign ? html`<span class="am-sign" data-sign=${entry.sign}>${svg(SIGNS[entry.sign])}</span>` : nothing}<span class=${inline ? "sr-only" : "am-mark-word"}>${entry.label}</span></span
        ><span class="sr-only">: </span><span class="am-mark-value">${content}</span></span
      ></span
    >`;
  };

  /**
   * 3.81: `content` with its mark beside it: the sign alone, in the mark's outline. Its word is its name and its tooltip,
   * and is read before the value, as ever. A mark that is told by its outline alone has its word there, since a small
   * empty box says nothing.
   */
  const renderMarkBeside = (entry, content, {signed = false, answer} = {}) => {
    const glyph = glyphOf(entry, signed || Boolean(entry.sign));
    const drawn = [
      glyph ? svg(glyph) : nothing,
      entry.sign ? html`<span class="am-sign" data-sign=${entry.sign}>${svg(SIGNS[entry.sign])}</span>` : nothing,
    ];
    return html`<span class="am-marked"
      ><span class="am-mark" data-mark=${entry.mark} data-evidence=${entry.evidence ?? nothing} data-answer=${ANSWERS.includes(answer) ? answer : nothing} data-inline data-beside title=${entry.label}
        ><span class="am-mark-chip"
          ><span class="am-mark-name">${drawn}<span class=${glyph ? "sr-only" : "am-mark-word"}>${entry.label}</span></span></span
        ></span
      ><span class="sr-only">: </span><span class="am-marked-value">${content}</span></span
    >`;
  };

  const DRAWINGS = {
    assurance: (value) => [1, 2, 3, 4, 5].map((step) => html`<span class="am-tick" ?data-on=${step <= value}></span>`),
    disagreement: (value) =>
      [0, 1].map(() => html`<span class="am-arm"><span class="am-arm-reach" style=${`width: ${value * 100}%`}></span></span>`),
  };

  /** `content` with what is beside its mark, `[[kind, entry]]`; `inline` is the form for a dense row. */
  const renderGauged = (gauges, content, {inline = false} = {}) =>
    gauges.length === 0
      ? content
      : html`<span class="am-gauged" ?data-inline=${inline}
          >${content}${gauges.map(
            ([kind, {value, label}]) => html`<span class="sr-only">, </span
              ><span class="am-gauge" data-kind=${kind} ?data-unknown=${value === null} title=${inline ? label : nothing}
                ><span class="am-gauge-drawing" aria-hidden="true">${value === null ? nothing : DRAWINGS[kind](value)}</span
                ><span class=${inline ? "sr-only" : "am-gauge-words"}>${label}</span></span
              >`,
          )}</span
        >`;

  return {styles, renderMark, renderMarkBeside, renderSign, renderSigned, renderSignedMark, renderGauged};
}
