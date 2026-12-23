// The colours a live diagram is drawn in (priv/js/ash_a2ui_diagram_theme.js): the page's,
// unless the host gave Mermaid a theme, and Mermaid is strict whichever it is.

import test from "node:test";
import assert from "node:assert/strict";

import {diagramConfig, diagramVariables, hostTheme} from "../../priv/js/ash_a2ui_diagram_theme.js";

const light = {
  background: "rgba(255, 255, 255, 1)",
  node: "rgba(248, 250, 252, 1)",
  border: "rgba(203, 213, 225, 1)",
  text: "rgba(15, 23, 42, 1)",
  line: "rgba(71, 85, 105, 1)",
};
const dark = {...light, background: "rgba(30, 41, 59, 1)", text: "rgba(241, 245, 249, 1)", line: "rgba(203, 213, 225, 1)"};

const STRICT = {securityLevel: "strict", startOnLoad: false};

test("no colour of the palette is left for mermaid to make up", () => {
  const variables = diagramVariables(dark);
  assert.equal(variables.darkMode, true);
  assert.equal(diagramVariables(light).darkMode, false);
  assert.equal(variables.lineColor, dark.line);
  for (const name of ["primaryTextColor", "secondaryTextColor", "tertiaryTextColor", "textColor", "titleColor", "noteTextColor"])
    assert.equal(variables[name], dark.text, name);
});

test("the palette is given with mermaid's base theme, and once", () => {
  const variables = diagramVariables(light);
  const config = diagramConfig({theme: "default"}, variables, null);
  assert.deepEqual(config, {...STRICT, theme: "base", themeVariables: variables});
  assert.equal(diagramConfig(config, variables, variables), null);
  const again = diagramVariables(dark);
  assert.deepEqual(diagramConfig(config, again, variables).themeVariables, again);
});

test("a theme the host chose stays, and the diagram is strict all the same", () => {
  const variables = diagramVariables(light);
  const host = {theme: "forest", securityLevel: "loose", startOnLoad: true, themeCSS: ".x {}"};
  assert.deepEqual(diagramConfig(host, variables, null), {...host, ...STRICT});
  assert.equal(diagramConfig({...host, ...STRICT}, variables, null), null);
  // The host's own use of the base theme is not taken for ours.
  const base = {...STRICT, theme: "base", themeVariables: {...variables, lineColor: "red"}};
  assert.equal(hostTheme(base, variables), true);
  assert.equal(diagramConfig(base, variables, variables), null);
});
