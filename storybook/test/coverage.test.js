// Every component the admin catalog offers has a story file, so a new component arrives with one.

import {readdirSync, readFileSync} from "node:fs";
import {expect, test} from "vitest";

const here = (path) => new URL(path, import.meta.url);
const catalog = JSON.parse(readFileSync(here("../../priv/a2ui/admin_v1/catalog.json"), "utf8"));
const files = readdirSync(here("../stories/components/")).filter((name) => name.endsWith(".stories.js"));
const sources = files.map((name) => readFileSync(here(`../stories/components/${name}`), "utf8"));

test.each(Object.keys(catalog.components))("%s has a story", (component) => {
  const source = sources.find((text) => text.includes(`title: "Catalog/${component}"`));
  expect(source, `add a story file for ${component} in storybook/stories/components/`).toBeTruthy();
  expect(source, `${component} needs a story named Narrow`).toMatch(/export const Narrow\b/);
});
