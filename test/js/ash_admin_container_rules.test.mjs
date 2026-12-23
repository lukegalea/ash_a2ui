// In the light DOM the renderer puts the element's name before the selectors of a component's plain and @media rules,
// and not before those in @container. Such a rule then loses to the plain one it means to change, and reaches into
// other components. So each selector in a @container names the element itself, as `:host` or by its tag.

import test from "node:test";
import assert from "node:assert/strict";
import {readdirSync, readFileSync} from "node:fs";

const FOLDER = new URL("../../priv/js/", import.meta.url);

/** The selectors of every rule in the `@container` blocks of `source`. */
const inContainers = (source) => {
  const found = [];
  for (const {index} of source.matchAll(/@container[^{]*\{/g)) {
    let at = source.indexOf("{", index) + 1;
    for (let depth = 1, from = at; depth > 0; at += 1) {
      if (source[at] === "{") {
        if (depth === 1) found.push(source.slice(from, at).replace(/\/\*[\s\S]*?\*\//g, "").trim());
        depth += 1;
      } else if (source[at] === "}") {
        depth -= 1;
        from = at + 1;
      }
    }
  }
  return found;
};

/** One selector of a list each, and not the commas inside `:is()`. */
const each = (list) => list.split(/,(?![^(]*\))/).map((selector) => selector.trim());

test("every rule in a @container names its element", () => {
  const files = readdirSync(FOLDER).filter((name) => name.endsWith(".js"));
  const rules = files.flatMap((name) => inContainers(readFileSync(new URL(name, FOLDER), "utf8")).flatMap((list) => each(list).map((rule) => [name, rule])));
  assert.ok(rules.length > 20, "it finds the rules");
  for (const [name, rule] of rules) assert.match(rule, /^(:host\b|ash-admin-[a-z-]+)/, `${name}: ${rule}`);
});
