/**
 * What each source says of a value that they disagree about (3.71, `AshA2ui.Claims`).
 *
 * While the sources are in conflict there is no one value, so this is drawn in its place: how many claims there
 * are, inside the mark of the value, and under it each of them with its source and its time. None is first among
 * them but in their order, and none has another weight than the next.
 *
 *   none       the sources are not in conflict: the value is drawn, and nothing of this
 *   known      the claims, and under them how many are withheld or could not be read
 *   unknown    words that say that what the sources say is not known, and no value
 *
 * A place with one line, as a cell of a table, has the count and not the list.
 */

import {formatDisplayValue} from "./ash_admin_tokens.js";

const WORDS = {
  summary: "Claims: not known",
  notice: "What the sources say is not known.",
  name: "What the sources say",
};

const isText = (value) => typeof value === "string" && value.trim() !== "";
const text = (value, otherwise = "") => (isText(value) ? value : otherwise);

/** A claim to draw, or null for one that does not say whose it is or when. */
function claimOf(item) {
  if (!item || typeof item !== "object" || !isText(item.text) || !isText(item.source) || !isText(item.when)) return null;
  return {value: item.value ?? null, text: item.text, source: item.source, at: text(item.at), when: item.when};
}

/**
 * What to draw for what a record carries, or null for nothing: where there is no record yet, and where its
 * sources are not in conflict. Anything that cannot be read is not known, and never less than was sent.
 */
export function claimsEntry(sent) {
  if (sent === undefined || sent === null || sent.status === "none") return null;
  const unknown = {items: [], notices: [WORDS.notice], summary: WORDS.summary, name: text(sent.name, WORDS.name)};
  const items = Array.isArray(sent.items) ? sent.items.map(claimOf) : [null];
  const notices = Array.isArray(sent.notices) ? sent.notices.filter(isText) : [];
  if (sent.status === "unknown") {
    return notices.length > 0 && isText(sent.summary) ? {...unknown, notices, summary: sent.summary} : unknown;
  }
  if (sent.status !== "known" || items.includes(null) || !isText(sent.summary)) return unknown;
  if (items.length === 0 && notices.length === 0) return unknown;
  return {items, notices, summary: sent.summary, name: unknown.name};
}

export function valueClaims({html, css, nothing}) {
  const styles = css`
    .am-claims {
      display: flex;
      flex-direction: column;
      gap: var(--am-space-xs);
      margin-top: var(--am-space-xs);
      min-width: 0;
      overflow-wrap: anywhere;
      font-size: var(--am-font-size-s);
      font-weight: var(--am-font-weight-regular);
    }
    .am-claims ul {
      display: flex;
      flex-direction: column;
      gap: var(--am-space-xs);
      margin: 0;
      padding: 0;
      list-style: none;
    }
    /* A line of the page's own beside each, and none that a mark has: a claim is marked by nothing here. */
    .am-claim {
      padding-inline-start: var(--am-space-s);
      border-inline-start: var(--am-border-width) solid var(--am-border-strong);
    }
    .am-claim-value {
      display: block;
      color: var(--am-text);
      font-size: var(--am-font-size-m);
      font-variant-numeric: tabular-nums;
    }
    .am-claim-of,
    .am-claims p {
      margin: 0;
      color: var(--am-text-muted);
    }
  `;

  const renderClaim = (claim, renderValue) => html`<li class="am-claim">
    <span class="am-claim-value">${claim.value === null ? claim.text : renderValue(claim.value)}</span>
    <span class="am-claim-of"
      >${claim.source} · ${claim.at ? html`<time datetime=${claim.at}>${formatDisplayValue(claim.at, "datetime")}</time>` : claim.when}</span
    >
  </li>`;

  /** The claims under their count. `renderValue` draws one as the field draws its value. */
  const renderClaims = ({items, notices, name}, renderValue) => html`<div class="am-claims">
    ${items.length > 0
      ? html`<ul role="list" aria-label=${name}>
          ${items.map((claim) => renderClaim(claim, renderValue))}
        </ul>`
      : nothing}
    ${notices.map((notice) => html`<p>${notice}</p>`)}
  </div>`;

  return {styles, renderClaims};
}
