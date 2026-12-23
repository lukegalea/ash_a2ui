// The states of a control that only a pointer or a keyboard can give it, held still so a story can draw and measure
// them, and the contrast a reader gets.

const PSEUDO = {hover: [":hover"], active: [":hover", ":active"], focus: [":focus-visible"]};
const held = (pseudo) => `.story${pseudo.replace(":", "-")}`;
const copied = new WeakSet();

// Each rule with a pseudo-class gets a copy beside it with a class in its place. A class weighs what a pseudo-class
// does, so the cascade stays the one the component has.
function copyRules(owner) {
  if (!owner || copied.has(owner)) return;
  copied.add(owner);
  for (let index = owner.cssRules.length - 1; index >= 0; index -= 1) {
    const rule = owner.cssRules[index];
    if (rule.selectorText && /:(hover|active|focus-visible)/.test(rule.selectorText)) {
      const selector = rule.selectorText.replace(/:(hover|active|focus-visible)/g, (pseudo) => held(pseudo));
      owner.insertRule(`${selector} {${rule.style.cssText}}`, index + 1);
    } else if (rule.cssRules?.length) {
      copyRules(rule);
    }
  }
}

/** Holds `element` in `state`: "rest", "hover", "active", "focus" or "disabled". */
export function hold(element, state) {
  // Colours are measured at once, not on their way.
  element.style.transitionDuration = "0s";
  if (state === "disabled") {
    if (element.matches("a")) element.setAttribute("aria-disabled", "true");
    else element.disabled = true;
  }
  if (!PSEUDO[state]) return;
  const root = element.getRootNode();
  for (const sheet of [...(root.adoptedStyleSheets ?? []), ...(root.styleSheets ?? [])]) {
    try {
      copyRules(sheet);
    } catch {
      // A sheet of another origin, which is none of the catalog's.
    }
  }
  element.classList.add(...PSEUDO[state].map((pseudo) => held(pseudo).slice(1)));
}

const canvas = () => Object.assign(document.createElement("canvas"), {width: 1, height: 1});

// Any CSS colour over `under`, as the three channels the screen shows.
function painted(color, under) {
  const context = canvas().getContext("2d", {willReadFrequently: true});
  context.fillStyle = `rgb(${under.join(" ")})`;
  context.fillRect(0, 0, 1, 1);
  context.fillStyle = color;
  context.fillRect(0, 0, 1, 1);
  return [...context.getImageData(0, 0, 1, 1).data].slice(0, 3);
}

const parentOf = (node) => node.assignedSlot ?? node.parentElement ?? node.getRootNode()?.host ?? null;

/** The colour behind the words of `element`, through every transparent box and shadow root above it. */
export function faceOf(element) {
  const layers = [];
  for (let node = element; node; node = parentOf(node)) layers.push(getComputedStyle(node).backgroundColor);
  return layers.reverse().reduce((under, color) => painted(color, under), [255, 255, 255]);
}

const luminance = (rgb) => {
  const [r, g, b] = rgb.map((value) => {
    const channel = value / 255;
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};

const ratio = (one, other) => {
  const [light, dark] = [luminance(one), luminance(other)].sort((a, b) => b - a);
  return (light + 0.05) / (dark + 0.05);
};

/** The element whose colour the words of `element` have: a basic Button's are in a Text below it. */
function inkOf(element) {
  const walk = (node) => {
    for (const child of (node.shadowRoot ?? node).childNodes) {
      if (child.nodeType === Node.TEXT_NODE && child.data.trim() !== "") return child.parentElement ?? node;
      if (child.nodeType === Node.ELEMENT_NODE && child.nodeName !== "STYLE") {
        const found = walk(child);
        if (found) return found;
      }
    }
    return null;
  };
  return walk(element) ?? element;
}

/** The WCAG contrast of the words of `element` on what is behind them. */
export function contrastOf(element) {
  const face = faceOf(element);
  return ratio(painted(getComputedStyle(inkOf(element)).color, face), face);
}

/** The colour of the words of `element`, as the screen shows it. */
export const inkColor = (element) => painted(getComputedStyle(inkOf(element)).color, faceOf(element));

/** Whether a colour reads as red: its red channel leads both others by a clear step. */
export const isRed = ([r, g, b]) => r - Math.max(g, b) >= 40;
