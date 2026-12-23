/**
 * The colours Mermaid draws a live diagram in, from the colours of the page.
 *
 * Mermaid writes its colours into the SVG it draws and knows no `var()`, so the element
 * reads its tokens, hands them over here as plain colours, and has the diagram drawn
 * again when the page's theme changes.
 *
 * No imports, so the rules are unit-tested without a browser
 * (`test/js/ash_a2ui_diagram_theme.test.mjs`).
 */

/** The token each colour of a diagram is read from. */
export const DIAGRAM_COLORS = {
  background: "var(--ash-admin-diagram-background, var(--am-surface))",
  node: "var(--ash-admin-diagram-node-background, var(--am-surface-sunken))",
  border: "var(--ash-admin-diagram-node-border, var(--am-border-strong))",
  text: "var(--am-text)",
  line: "var(--ash-admin-diagram-line, var(--am-text-muted))",
};

function luminance(color) {
  const channels = /^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)/.exec(color);
  if (!channels) return 1;
  const [red, green, blue] = channels.slice(1).map((value) => Number(value) / 255);
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

/**
 * The `themeVariables` of Mermaid's `base` theme for a palette (`DIAGRAM_COLORS`' keys).
 * Mermaid makes a second and a third hue of the first when they are not given, so they are.
 */
export function diagramVariables({background, node, border, text, line}) {
  return {
    darkMode: luminance(background) < 0.4,
    background,
    primaryColor: node,
    primaryBorderColor: border,
    primaryTextColor: text,
    secondaryColor: node,
    secondaryBorderColor: border,
    secondaryTextColor: text,
    tertiaryColor: background,
    tertiaryBorderColor: border,
    tertiaryTextColor: text,
    noteBkgColor: node,
    noteBorderColor: border,
    noteTextColor: text,
    textColor: text,
    titleColor: text,
    lineColor: line,
    edgeLabelBackground: background,
  };
}

/** Whether `site`, Mermaid's configuration, has a theme that the host chose. */
export function hostTheme(site, applied) {
  if (!site?.theme || site.theme === "default") return false;
  const ours =
    applied && site.theme === "base" && Object.entries(applied).every(([name, value]) => site.themeVariables?.[name] === value);
  return !ours;
}

/**
 * What Mermaid is to be initialized with before a diagram is drawn: always strict, and in
 * `variables` unless the host chose a theme. Null when `site` is that already.
 */
export function diagramConfig(site, variables, applied) {
  const themed = variables && !hostTheme(site, applied);
  const strict = site?.securityLevel === "strict" && site?.startOnLoad === false;
  if (strict && (!themed || JSON.stringify(variables) === JSON.stringify(applied))) return null;
  return {
    ...site,
    startOnLoad: false,
    securityLevel: "strict",
    ...(themed ? {theme: "base", themeVariables: variables} : {}),
  };
}
